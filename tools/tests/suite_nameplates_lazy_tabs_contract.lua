-- Real-host cold tabs, exact settings, legacy preview routes and rebuild ownership.
local root = assert(arg[1]):gsub("\\", "/")
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function InstallLineMethods(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "deDE", clientScriptBindings = true, beforeCore = InstallLineMethods })
local env, M, world = mw.env, mw.M, mw.world
world.widgets.Methods.SetTextHeight = function(self, value) self.textHeight=value end
world.widgets.Methods.GetUnboundedStringWidth = world.widgets.Methods.GetUnboundedStringWidth
    or function(self) return self:GetStringWidth() end
world.widgets.Methods.SetPointsOffset = function(self,x,y) self.pointsOffset={x,y} end
world.widgets.Methods.ClearTextureSlice = function() end
world.widgets.Methods.CreateMaskTexture = function(self) return self:CreateTexture() end
world.widgets.Methods.AddMaskTexture = function(self, mask) self.testMask = mask end
world.widgets.Methods.RemoveMaskTexture = function(self, mask)
    assert(self.testMask == mask, "removing a mask from the wrong texture")
    self.testMask = nil
end
world.widgets.Methods.SetVertexOffset = function() end
world.widgets.Methods.SetGradient = function(self, axis) self.gradientAxis = axis end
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
            local path = root .. "/" .. addon .. "/" .. line:gsub("\\", "/")
            if path == arg[5] then path = arg[6] end
            local ok, message = world:LoadFile(path, addon, namespace)
            assert(ok, tostring(message))
        end
    end
end
env.C_CVar.GetCVar = function() return "1" end
env.C_GameRules = { IsGameRuleActive = function() return false end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.Config("nameplates").enabled = true
if arg[4]=="fallback" then M.RegisterSearchTargetResolver=nil end
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
-- The ::: color shortcut and part rows are the shell of a page without homes: Nameplates opens its homes (cold search
-- into homes: suite_nameplates_search_contract.lua, suite_nameplates_homes_contract.lua), so this checks the lazy
-- tabs with the homes turned off.
P.EditorShell.Module("nameplates").spec.homes = nil


local enforce=arg[4]~='measure'
P.InvalidateSearch()
local api=M.Search._CoreAPI
local function Ready()
    api.GetSearchRecords()
    local ready=false
    if api.WhenIndexReady then assert(api.WhenIndexReady(function() ready=true end)) else mw:RunTimers(1000); ready=true end
    for i=1,1000 do if ready then break end; mw:RunTimers(1000) end
    assert(ready,'index did not settle')
    return api.GetSearchRecords()
end
local built,widgets,panels={}, {},{}
local controlsBySection = {}
local preview, interruptLink
local outlineLinks = {}
local CreateEditor, OriginalButton = P.NameplatesEditor.Create, P.Button
local BindHandle = P.NameplatesEditor.Bind
P.NameplatesEditor.Bind = function(editor, region, ...)
    assert(region:GetObjectType() == "Button", "preview handles require Button:RegisterForClicks")
    return BindHandle(editor, region, ...)
end
local RenderStatus = P.NameplatesPreviewDecor.PaintStatus
local statusSamples = {}
local PaintHealthGradient = P.NameplatesPreviewDecor.PaintHealthGradient
local healthGradient
P.NameplatesPreviewDecor.PaintHealthGradient = function(sample, metrics)
    PaintHealthGradient(sample, metrics)
    if sample.prefix == "enemy" and not sample.static then healthGradient = sample.healthGradient end
end
P.NameplatesPreviewDecor.PaintStatus = function(editor, sample, ...)
    RenderStatus(editor, sample, ...)
    if editor == preview and sample.statusSamples then statusSamples[sample.prefix] = sample.statusSamples end
end
P.NameplatesEditor.Create = function(...)
    preview = CreateEditor(...)
    return preview
end
P.Button = function(ctx, parent, label, ...)
    local button = OriginalButton(ctx, parent, label, ...)
    if label == "Open interrupt settings" then interruptLink = button end
    -- The editor's castbar row that leads to MSUF's interrupt-ready setting (EditorSettingRows LinkRow).
    local meta = select(6, ...)
    if meta and meta.controlId == P.Meta("suite_nameplates", "nameplates", "link.general.kickReadyShowNameplates", "action").controlId then
        interruptLink = button
    end
    if label == "Frame Outline" then outlineLinks[#outlineLinks + 1] = button end
    return button
end
local GateControls = P.GateControls
P.GateControls = function(ctx, id, entries, ...)
    if id == "nameplates" then
        for _, entry in ipairs(entries) do
            if entry.widget then widgets[entry.rule.key] = widgets[entry.rule.key] or entry.widget end
        end
    end
    return GateControls(ctx, id, entries, ...)
end
local TextCards = P.NameplatesSectionsLayout.TextCards
P.NameplatesSectionsLayout.TextCards = function(ctx, parent, y, width, spec, tab, ...)
    local key = spec.key .. ":" .. tab.id
    built[key], panels[key] = (built[key] or 0) + 1, parent
    return TextCards(ctx, parent, y, width, spec, tab, ...)
end
local CastCards = P.NameplatesSectionsLayout.CastCards
P.NameplatesSectionsLayout.CastCards = function(ctx, parent, y, width, tab, sectionId, ...)
    local key = sectionId:match("^suite_nameplates_(.+)$") .. ":" .. tab.id
    built[key], panels[key] = (built[key] or 0) + 1, parent
    return CastCards(ctx, parent, y, width, tab, sectionId, ...)
end
local RuleGrid=P.RuleGrid
P.RuleGrid=function(ctx,parent,page,id,rules,...)
    if id=='nameplates' then
        for _,section in ipairs(P.NameplateSections) do
            for _,tab in ipairs(section.tabs or {}) do
                if rules==tab.rules then
                    local key=section.key..':'..tab.id
                    built[key]=(built[key] or 0)+1
                    panels[key]=parent
                end
            end
        end
    end
    local y,entries=RuleGrid(ctx,parent,page,id,rules,...)
    if id=='nameplates' then
        local _, _, _, section = ...
        local controls = section and controlsBySection[section]
        if section and not controls then controls = {}; controlsBySection[section] = controls end
        for _,entry in ipairs(entries) do
            if entry.widget then
                widgets[entry.rule.key]=entry.widget
                if controls then controls[entry.rule.key] = entry.widget end
            end
        end
    end
    return y,entries
end
local shortcuts = {}
local AttachColors = P.AttachRuleColors
P.AttachRuleColors = function(body, title, id, rules, ...)
    local colors = {}
    for _, rule in ipairs(rules) do if rule.color then colors[rule.key] = true end end
    shortcuts[body] = colors
    return AttachColors(body, title, id, rules, ...)
end
local links, statusActions, opacityActions, layoutTabs = {}, {}, {}, {}
local textColorLinks = {}
local indicatorChoices = {}
local BindDropdownAt = M.BindDropdownAt
M.BindDropdownAt = function(ctx, parent, label, x, y, values, width, get, set, ...)
    if label == P.Tr("Indicator") and values[1] and values[1].value == "raid" then
        indicatorChoices[P.NameplatesWorkspace.Kind()] = { values = values, set = set }
    end
    return BindDropdownAt(ctx, parent, label, x, y, values, width, get, set, ...)
end
local RegisterControlMetadata = M.RegisterControlMetadata
M.RegisterControlMetadata = function(widget, meta, label, ...)
    local id = meta.sectionId and meta.sectionId:match("^suite_nameplates_(%a+)$")
    if label == "Text Colors" and (id == "enemyText" or id == "friendlyText") then textColorLinks[id] = widget end
    if id and (id:match("Basics$") or id:match("Style$")) and widget.buttons and widget.values then
        layoutTabs[id] = widget
    end
    if (label == "Preview current" or label == "Show all") and meta.sectionId then
        local tab = meta.controlId:find("preview.more", 1, true) and "more" or "basic"
        statusActions[meta.sectionId .. "." .. tab .. "." .. label] = widget
    end
    return RegisterControlMetadata(widget, meta, label, ...)
end
local Button = P.Button
P.Button = function(ctx, parent, label, x, y, width, click, enabled, meta, options)
    local button = Button(ctx, parent, label, x, y, width, click, enabled, meta, options)
    if meta and meta.sectionId == "suite_nameplates_enemyText.name" then links[label] = button end
    -- The editor's link to Fonts' name shortening (nameplates.shortenNames, a LinkRow in the name part).
    if meta and type(meta.controlId) == "string" and meta.controlId == P.Meta("suite_nameplates", "nameplates", "link.nameplates.shortenNames", "action").controlId then
        links["Name format"] = button
    end
    if label == "Show in preview" and meta and meta.sectionId == "suite_nameplates_enemyOpacity" then
        opacityActions[meta.controlId:match("%.([^.]+)$")] = click
    end
    assert(not (label == "Edit in preview" and meta and meta.sectionId:match("^suite_nameplates_")),
        "Nameplates accordion still built an Edit in preview button")
    return button
end

-- A click on the part's row in the parts list (the last key names the part).
local function SelectPreview(...)
    local panel, key = preview.elementPanel, select(select("#", ...), ...)
    local rows = { panel.globalRow }
    for _, row in ipairs(panel.rows) do rows[#rows + 1] = row end
    local found
    for _, row in ipairs(rows) do
        if P.Tr(row.label) == P.Tr(key) then found = row end
    end
    assert(found, "missing preview element: " .. key)
    found:GetScript("OnClick")(found, "LeftButton")
    return preview.body._selectedHandle
end

local NOTE_SECTION = "suite_nameplate_bars_note"
-- The Bars scope builds one note and one button; every editor moved to the Nameplates page.
local function NoteButton()
    local meta = P.Meta("opt_bars", "nameplates", "action.editInNameplates", "action", NOTE_SECTION)
    local entry = M.RuntimeControlCatalog.Get(meta.controlId)
    return entry and entry.widget
end
local function AssertBarsNote(message)
    local button = assert(NoteButton(), message .. ": the note has no button")
    assert(M.activeKey == "opt_bars" and button:IsVisible(), message)
    return button
end

-- A core without the preset hook (7.0) keeps the Bars scope; a core with it (8.0) gets no Suite row on Bars.
if M.RegisterBarsScope and not M.RegisterSlantedPresetTarget then
    local scopeBar
    local BuildScopeBar = M.Widgets.ScopeOverrideBar
    M.Widgets.ScopeOverrideBar = function(ctx, ...)
        local bar = BuildScopeBar(ctx, ...)
        if ctx.key == "opt_bars" then scopeBar = bar end
        return bar
    end
    env.MSUF_DB.general.hpPowerTextSelectedKey = "player"
    local nativeScope = "player"
    local target = { pageKey = "opt_bars", sectionId = "suite_nameplate_health_textures",
        settingKey = "msufsuite.nameplates.nativeHealthBackgroundTexture" }
    local opened, focused, exact = (M.Search._RoutingAPI or api).OpenSearchTarget("opt_bars",
        "shared health background texture", nil, nil, nil, target)
    assert(opened and focused and exact, "cold exact search did not open Nameplates")
    local bars = M.cache.opt_bars
    local native = assert(P.HM.GetSectionEntry(bars.sections.bars_textures))
    local nameplates = assert(P.HM.GetSectionEntry(bars.sections[NOTE_SECTION]), "the Nameplates scope lost its note")
    for _, section in ipairs({ "suite_nameplate_health_textures", "suite_nameplate_outline", "suite_nameplate_highlights",
        "suite_nameplate_absorbs", "suite_enemyStyle", "suite_neutralStyle", "suite_friendlyStyle", "suite_friendlyNpcStyle" }) do
        assert(not bars.sections[section], "the Bars scope still builds the editing section " .. section)
    end
    AssertBarsNote("the cold texture search did not land on the note and its button")
    local last = scopeBar.values[#scopeBar.values]
    assert(last.value == "suite_nameplates", "Nameplates must be the last Bars scope")
    assert(scopeBar:GetValue() == last.value and nameplates.outer:IsVisible() and not native.outer:IsVisible(),
        "the texture link did not select the dedicated Nameplates scope")
    assert(env.MSUF_DB.general.hpPowerTextSelectedKey == nativeScope, "the link overwrote the unit-frame scope")
    assert(not bars.sections.suite_nameplate_gradients, "the separate gradient accordion is still visible")
    local slantedSection = assert(P.NameplateBarTextures.Target("enemySlantedHealth")).section
    assert(bars.sections[slantedSection], "Bars lacks the dedicated Slanted Bars accordion")
    if M.BarsSlantedProvider then
        assert(slantedSection == "bars_slanted", "Nameplates still builds a separate Slanted Bars section")
    end
    assert(Suite.HostBridge.OpenExactMenuSetting(M, "opt_bars", slantedSection, "msufsuite.nameplates.enemySlantedHealth"),
        "exact targeting did not open the Slanted Bars accordion")
    local controls = controlsBySection[slantedSection]
    if slantedSection == "bars_slanted" then
        local meta = P.Meta("opt_bars", "nameplates", "enemySlantedHealth", "setting", slantedSection)
        local entry = assert(M.RuntimeControlCatalog.Get(meta.controlId), "shared Slanted Bars lacks the Nameplate switch")
        controls = { enemySlantedHealth = entry.widget }
        controlsBySection[slantedSection] = controls
        assert(scopeBar:GetValue() == last.value, "the exact Nameplate search left the Unit Frame scope selected")
        assert(scopeBar:SetValue("shared"))
        assert(P.HM.GetSectionEntry(bars.sections[slantedSection]).outer:IsVisible(),
            "the shared Slanted Bars section was hidden in the native scope")
        assert(scopeBar:SetValue(nativeScope))
        assert(scopeBar:SetValue(last.value))
        local enabled = assert(M.RuntimeControlCatalog.Get(M.ControlMeta("opt_bars", "global", "slanted.enabled").controlId)).widget
        if not enabled:GetChecked() then enabled:Click() end
        local function SharedControl(path)
            return assert(M.RuntimeControlCatalog.Get(M.ControlMeta("opt_bars", "global", "slanted." .. path).controlId)).widget
        end
        for _, path in ipairs({ "units", "groups", "class_resources", "power", "mouseover", "castbars" }) do
            assert(SharedControl(path):IsVisible(), "Nameplates lost a control from the native Slanted Bars section")
        end
        local direction = SharedControl("direction")._msuf2ControlSchema
        local previous = env.MSUF_DB.bars.slantedBarDirection
        direction.set("LEFT_UP")
        assert(direction.get() == "LEFT_UP" and P.Get("nameplates", "enemySlantedDirection") == 5
            and env.MSUF_DB.bars.slantedBarDirection == previous, "Nameplate cut direction wrote to the Shared profile")
        direction.set("DEFAULT")
        assert(P.Get("nameplates", "enemySlantedDirection") == 1)
        P.Set("nameplates", "enemySlantedHealth", false)
        SharedControl("apply_preset"):Click()
        assert(P.Get("nameplates", "enemySlantedHealth"), "the native preset skipped nameplates")
        P.Set("nameplates", "enemySlantedHealth", false)
    end
    local slanted = assert(controls and controls.enemySlantedHealth, "Slanted Bars lacks the Nameplate switch")
    assert(slanted:IsVisible())
    local initialSlanted = P.Get("nameplates", "enemySlantedHealth")
    assert(P.Set("nameplates", "enemySlantedHealth", not initialSlanted))
    mw:RunTimers(1000)
    assert(slanted:GetChecked() ~= initialSlanted, "the Bars toggle missed the edit from Nameplates")
    slanted:Click()
    assert(P.Get("nameplates", "enemySlantedHealth") == initialSlanted, "the Bars toggle wrote to a different setting")
    for _, key in ipairs({ "healthGradientEnabled", "powerGradientDirUp", "healthGlossEnabled", "powerGlossStrength" }) do
        assert(Suite.HostBridge.OpenExactMenuSetting(M, "opt_bars", target.sectionId, "msufsuite.nameplates." .. key),
            "an old gradient target did not land on the note for " .. key)
        AssertBarsNote("the old gradient target for " .. key .. " did not show the note and its button")
    end
    local reset = assert(M.BarsScopeResetProvider("opt_bars"))
    local prior = P.Get("nameplates", "enemyNativeHealthFillTexture")
    local inherited = assert(Suite.HostBridge.SharedNameplateBars())
    local toggle = assert(P.RuleRow("opt_bars", "nameplates", P.catalog.nameplates.rules.enemyBarsOverride))
    local healthTexture = assert(P.RuleRow("opt_bars", "nameplates", P.catalog.nameplates.rules.enemyNativeHealthFillTexture))
    assert(healthTexture.get() == inherited.nativeHealthFillTexture, "the disabled override did not show the Shared texture")
    local look = P.Get("nameplates", "enemyLook")
    toggle.set(true)
    assert(toggle.get() and P.Get("nameplates", "enemyBarsOverrideSaved")
        and P.Get("nameplates", "enemyNativeHealthFillTexture") == inherited.nativeHealthFillTexture
        and P.Get("nameplates", "enemyLook") == look,
        "the first custom override did not start from Shared")
    P.Set("nameplates", "enemyNativeHealthFillTexture", "Blizzard")
    P.Set("nameplates", "enemyHealthGradientEnabled", true)
    P.Set("nameplates", "enemyPowerGradientStrength", 80)
    P.Set("nameplates", "enemyHealthGlossStrength", 75)
    P.Set("nameplates", "enemyHealthGlossEnabled", true)
    P.Set("nameplates", "enemyPowerGlossStrength", 85)
    P.Set("nameplates", "enemyPowerGlossEnabled", true)
    mw:RunTimers(1000)
    AssertBarsNote("editing the values left the Bars scope without its note and button")
    toggle.set(false)
    assert(healthTexture.get() == inherited.nativeHealthFillTexture, "turning off the override did not return to Shared")
    toggle.set(true)
    assert(healthTexture.get() == "Blizzard" and P.Get("nameplates", "enemyPowerGlossStrength") == 85,
        "turning the override back on lost the custom settings")
    P.Set("nameplates", "enemySlantedHealth", true)
    assert(M.ResetPageToDefaults("opt_bars"), "nameplate page reset failed")
    assert(not P.Get("nameplates", "enemySlantedHealth"), "the Nameplates Bars reset left Slanted on")
    assert(P.Get("nameplates", "enemyNativeHealthFillTexture") == P.catalog.nameplates.rules.enemyNativeHealthFillTexture.default
        and env.MSUF_DB.general.hpPowerTextSelectedKey == nativeScope, "page reset crossed scope ownership")
    assert(not P.Get("nameplates", "enemyHealthGradientEnabled") and P.Get("nameplates", "enemyPowerGradientStrength") == 45,
        "the Nameplates Bars reset left one gradient edited")
    assert(not P.Get("nameplates", "enemyHealthGlossEnabled") and P.Get("nameplates", "enemyPowerGlossStrength") == 50,
        "the Nameplates Bars reset left one gloss edited")
    local originalDefaults = Suite.Presets.PageDefaults
    Suite.Presets.PageDefaults = function() return { nameplates = { enemySlantedHealth = true } } end
    assert(M.ResetPageToDefaults("opt_bars") and P.Get("nameplates", "enemySlantedHealth"), "Bars ignored preset defaults")
    Suite.Presets.PageDefaults = originalDefaults
    assert(M.ResetPageToDefaults("opt_bars"))
    P.Set("nameplates", "enemyNativeHealthFillTexture", prior)
    assert(reset and scopeBar:SetValue("shared"))
    assert(Suite.HostBridge.OpenExactMenuSetting(M, "opt_bars", target.sectionId, target.settingKey),
        "the nameplate link did not work on the cached Bars page")
    assert(scopeBar:GetValue() == last.value and scopeBar:SetValue("shared"))
    assert(native.outer:IsVisible() and not nameplates.outer:IsVisible() and not M.BarsScopeResetProvider("opt_bars"),
        "Shared still contains nameplate textures")
    scopeBar.buttons[#scopeBar.buttons]:Click()
    assert(scopeBar:GetValue() == last.value and nameplates.outer:IsVisible(), "clicking the final Bars tab did not select it")
    assert(Suite.HostBridge.OpenExactMenuSetting(M, "opt_bars", "bars_outline", "bars.barOutlineTexture"),
        "native exact search failed from the Nameplates tab")
    assert(scopeBar:GetValue() == "shared" and native.outer:IsVisible() and not nameplates.outer:IsVisible(),
        "native search did not switch back to the native Bars view")
    M.Widgets.ScopeOverrideBar = BuildScopeBar
end

-- The hook host and the Castbar page: suite_nameplate_bars_hook_contract.lua.

-- The enemy name part in the editor (it was the Enemy Text accordion's Name tab).
local function OpenNameTextCard()
    assert(M.SelectPage("suite_nameplates"))
    assert(P.NameplatesWorkspace.Open("enemy"))
    assert(P.NameplatesNav.SelectPart("name", { kind = "enemy", tab = "all" }))
    mw:RunTimers(1000)
end

local records, previewOffsets = {}, {}
for _,record in ipairs(Ready()) do
    local setting=record.exactTarget and record.exactTarget.settingKey
    if setting and setting:find('^msufsuite%.nameplates%.') then records[setting]=record end
    local section = record.exactTarget and record.exactTarget.sectionId
    local offset = section and section:match("^suite_nameplates_status_offset_(.+)$")
    if offset then previewOffsets[offset] = record end
end
local cases={
    {'enemyTextMode','enemyText:hp'}, {'enemyNameSize','enemyText:name'}, {'enemyHealthTextSize','enemyText:hp'},
    {'friendlyLevelSize'}, {'friendlyRaidIconSize'}, {'enemyStatusCombatSize'},
    {'enemyPowerBorderSize'}, {'enemyPowerSource'},
    {'enemyNameFadeIn','enemyText:name'}, {'enemyPowerTextMode','enemyText:power'}, {'friendlyHealthTextMouseover','friendlyText:hp'},
    {'enemyTargetStyle'}, {'enemyRaidRelativeAnchor'}, {'friendlyStatusAFKTimerAnchor'},
    {'enemyCastManualWidth','castbar:general'}, {'enemyInterruptFeedbackEnabled','castbar:general'},
    {'enemyCastTimeSize','castbar:time'}, {'enemyCastIconZoom','castbar:icon'},
    {'enemyCastForeground','castbar:advanced'}, {'enemyCastSpellIcon','castbar:icon'},
    {'enemyCastSpellName','castbar:spell'}, {'enemyCastTimeFormat','castbar:time'},
    {'friendlyCastHeight','friendlyCast:general'}, {'friendlyCastWidthDelta','friendlyCast:general'},
    {'friendlyCastTimeEnabled','friendlyCast:time'},
    {'enemyInterruptFeedbackDuration','castbar:advanced'},
    {'enemyNpcWorldVisible','enemyBasics:enemyNpc'}, {'enemyPlayerCastVisibility','enemyBasics:enemyPlayer'},
    {'enemyHideInCombat'}, {'enemyShowWhenInjured'},
    {'enemyFadeHealth','enemyOpacity:general'}, {'enemyFadeOutOfCombatAlpha','enemyOpacity:ooc'},
    {'enemyNpcOpacity','enemyOpacity:plate'}, {'enemyNpcScale','enemyBasics:enemyNpc'},
    {'friendlyNpcFadeHealthBackground','friendlyNpcOpacity:general'},
    {'enemyIdentityIcons'}, {'friendlyClickboxWidth','friendlyBasics:clicks'},
    {'neutralRangeAlpha'}, {'neutralRangeSpell'}, {'plateFadeDistance'}, {'friendlyNpcExtraTextTitleSize'},
    {'plateStackEnemy','enemyBasics:stacking'}, {'plateStackFriendly','friendlyBasics:stacking'},
    {'look','enemyStyle:blizzard'}, {'neutralOutlineMode','neutralStyle:outline'},
    {'friendlyNpcNativeHealthFillTexture','friendlyNpcStyle:textures'},
    {'enemyRangeAuto'}, {'neutralRangeAuto'}, {'friendlyRangeAuto'}, {'friendlyNpcRangeAuto'},
    {'enemySlantedHealth'}, {'enemyTargetPatternTexture','enemyStyle:frame'},
    {'neutralTargetPatternTexture','neutralStyle:frame'}, {'friendlyFocusPatternAlpha','friendlyStyle:frame'},
    {'friendlyNpcHoverPatternTexture','friendlyNpcStyle:frame'},
    {'castIconCombinedHeight','castbar:icon'}, {'castSeamLine','castbar:advanced'},
    {'targetClassResource','classResources:plate'},
    {'friendlyNpcDebuffs'}, {'neutralHealthWidthDelta'},
    {'enemyNpcBuffs'}, {'enemyPlayerDebuffs'}, {'enemyNpcControl'}, {'auraEnemyBuffAlpha'},
}
local saved={}
for _,case in ipairs(cases) do
    local legacy = case[1]
    if not P.catalog.nameplates.rules[legacy] then
        local scope = legacy:match("^friendlyNpc") or legacy:match("^neutral") or legacy:match("^friendly") or "enemy"
        case[1] = P.NameplateBarTextures.KeyFor(scope, legacy)
    end
    assert(records['msufsuite.nameplates.'..case[1]],'missing cold record '..case[1])
    saved[case[1]]=P.Get('nameplates',case[1])
end
assert(not M.cache.suite_nameplates,'target page was prebuilt by cold search')
-- The page is the editor (Parts | Inspector | Preview): a hit selects the setting's part on a plate
-- type that has it and opens All settings; a control row shows there, a preview-edited setting (X/Y,
-- size) selects its element in the preview, a color lights the part's ::: (owner rule 1: no color rows).
local Registry = P.NameplatesRegistry
-- Checks the editor does not pass yet (framework Menu/* or a page entry point, another owner): collected
-- so the rest of the contract still runs, and asserted at its end (they stay red until fixed).
local frameworkGaps = {}
local function EditorGap(ok, why) if not ok then frameworkGaps[#frameworkGaps + 1] = why end end
local function EditorModule() return P.EditorRegistry.Modules().nameplates end
local function PartSwitch(partKey)
    local panel = P.NameplatesNav.ui.elementPanel
    if panel.model.GLOBAL and panel.model.GLOBAL.key == partKey then return panel.globalRow.switch end
    for _, row in ipairs(P.NameplatesNav.ui.elementPanel.rows) do
        if row.def.key == partKey then return row.switch end
    end
end
local function EditorWidget(key)
    local entry = M.cache.suite_nameplates
    local first
    for _, widget in ipairs(entry and entry.searchWidgets or {}) do
        local record = widget._msuf2RuntimeControlRecord
        if record and record.settingKey == "msufsuite.nameplates." .. key then
            if widget:IsVisible() then return widget end
            first = first or widget
        end
    end
    return first
end
local function Landed(key)
    local kind, partKey, tab = P.NameplatesNav.Current()
    local part = Registry.PartOf(key)
    local _, bits = Registry.Setting(key)
    return part and partKey == (part.checklistParent or part).key and (not part.checklistParent or P.NameplatesNav.ui.checklistItem == part) and tab == "all" and Registry.HasScope(bits, kind), kind, part
end
-- A color hit opens its part on a plate type that has it; the part's ::: lists the color.
local function ColorHit(key)
    local color = assert(records["msufsuite.nameplates." .. key])
    local opened = (M.Search._RoutingAPI or api).OpenSearchTarget(color.key,
        color.label, color.label, color.anchor, color.route, color.exactTarget)
    mw:RunTimers(1000)
    local landed, kind, part = Landed(key)
    local inspector = P.NameplatesNav.ui and P.NameplatesNav.ui.inspector
    local listed = false
    for _, rule in ipairs(landed and EditorModule().adapter.Colors(part, kind) or {}) do
        listed = listed or rule.key == key
    end
    return opened and landed and listed and inspector.chips.colors:IsVisible() and not EditorWidget(key), kind
end
if enforce then
    local hit, kind = ColorHit("friendlyBackdropColor")
    assert(hit and kind == "friendly", "cold search missed the Friendly ::: color shortcut")
    local record=records['msufsuite.nameplates.enemyTextMode']
    local selected,anchored,exact=(M.Search._RoutingAPI or api).OpenSearchTarget(record.key,record.label,record.label,record.anchor,record.route,record.exactTarget)
    mw:RunTimers(1000)
    assert(selected and anchored and exact,'first cold page target failed')
    assert(Landed("enemyTextMode") and EditorWidget("enemyTextMode") and EditorWidget("enemyTextMode"):IsVisible(),
        'first cold page target hidden')
end
assert(M.SelectPage('suite_nameplates'))
mw:RunTimers(1000)
assert(next(M.cache.suite_nameplates.sections or {}) == nil, "the Nameplates editor page still built accordion sections")
assert(not records["msufsuite.nameplates.targetPatternTexture"], "the retired pattern appeared in search")
local placements = {}
local conditions
for _, section in ipairs(P.NameplateSections) do
    if section.key == "enemyVisibility" then conditions = section end
    for _, tab in ipairs(section.tabs or {}) do
        for _, key in ipairs(tab.keys or {}) do placements[key] = (placements[key] or 0) + 1 end
    end
end
assert(conditions and conditions.title == "Load Conditions" and not conditions.open
    and conditions.scopes.enemy and not conditions.scopes.neutral and not conditions.scopes.friendly
    and not conditions.scopes.friendlyNpc, "Enemy load conditions need their own collapsed section")
assert(#conditions.keys == #P.Suite.NameplateExtensions.EnemyConditions, "unexpected settings in Load Conditions")
for _, condition in ipairs(P.Suite.NameplateExtensions.EnemyConditions) do
    local key = condition.key
    local rule = assert(P.catalog.nameplates.rules[key])
    assert(not placements[key] and rule.sectionTitle == conditions.title, key .. " is outside Load Conditions")
    -- In the editor the conditions are one overlay of the whole plate, on Enemy plates only.
    local record, bits = Registry.Setting(key)
    assert(record and record.editor == "overlay:visibilityRules" and Registry.HasScope(bits, "enemy")
        and not Registry.HasScope(bits, "neutral") and not Registry.HasScope(bits, "friendly")
        and not Registry.HasScope(bits, "friendlyNpc"), key .. " is outside the Enemy Load Conditions overlay")
    if P.catalog.nameplates.controlAvailable(rule) then
        local target = assert(records["msufsuite.nameplates." .. key]).exactTarget
        assert(target.sectionId == Registry.SectionId(Registry.PartOf(key)), key .. " search missed Load Conditions")
    end
end
assert(placements.plateShowAll == 1 and placements.plateEnemyMinus == 1, "native display controls disappeared")
local slantedTarget = P.NameplateBarTextures.Target("enemySlantedHealth")
if slantedTarget then
    -- The search result lands on the Nameplates editor's health part (Shape); Bars keeps its switch.
    local result = records["msufsuite.nameplates.enemySlantedHealth"]
    assert(not placements.enemySlantedHealth and result.exactTarget.pageKey == "suite_nameplates"
        and result.exactTarget.sectionId == Registry.SectionId(Registry.PartOf("enemySlantedHealth")),
        "Slanted must have its search result in the Nameplates editor")
else
    assert(placements.enemySlantedHealth == 1, "the fallback host lost the Slanted switch")
end
assert(not placements.protectImport and not placements.nativeProfileMode and not records["msufsuite.nameplates.protectImport"])
assert(not P.NameplatesWorkspace.Open("general"), "General remained in the type selector")
for _, key in ipairs({ "enemyTargetPatternTexture", "neutralTargetPatternTexture", "friendlyTargetPatternTexture",
    "friendlyNpcTargetPatternTexture" }) do
    assert(placements[key] == 1, "duplicate or missing placements for " .. key)
end
for _, key in ipairs({ "neutralOutlineMode", "friendlyNpcNativeHealthFillTexture" }) do
    local entry = assert(records["msufsuite.nameplates." .. key]).exactTarget
    local part, group = Registry.PartOf(key)
    assert(part and group and entry.sectionId == Registry.SectionId(part, group),
        "the native style setting lost its unique editor placement: " .. key)
end
-- HP text: the part's switch (the inspector header's, Menu/EditorInspector.lua) reads the saved value
-- whenever it shows, gates the mouseover row and writes its own plate type only.
do
    local config = P.S.Config("nameplates")
    local prior, previousFriendly = config.enemyHealthTextVisible, config.friendlyHealthTextVisible
    assert(P.Get("nameplates", "enemyLook") == saved.enemyLook, "cold navigation changed the Enemy look")
    assert(P.Set("nameplates", "enemyHealthTextVisible", true))
    -- Editing the preset switches it to Custom. Subsequent navigation must preserve that look.
    assert(P.Get("nameplates", "enemyLook") == 3, "editing Enemy HP text did not select Custom")
    saved.enemyLook = 3
    assert(P.NameplatesNav.Reveal("enemyHealthTextMouseover", { kind = "enemy" }))
    mw:RunTimers(1000)
    local hp, mouseover = assert(PartSwitch(Registry.PartOf("enemyHealthTextVisible").key)), assert(EditorWidget("enemyHealthTextMouseover"))
    assert(Landed("enemyHealthTextVisible") and hp:IsVisible() and hp.on == true and mouseover:IsEnabled(),
        "HP switch did not read the current value on first show")
    assert(P.Set("nameplates", "enemyHealthTextVisible", false))
    mw:RunTimers(1000)
    assert(hp.on == false, "HP switch kept its old state after the setting changed")
    assert(not mouseover:IsEnabled(), "HP mouseover kept its old availability after the switch went off")
    hp:Click()
    mw:RunTimers(1000)
    assert(hp.on == true and config.enemyHealthTextVisible == true and mouseover:IsEnabled(),
        "HP switch differs from its written state")
    assert(P.Set("nameplates", "friendlyHealthTextVisible", false))
    assert(P.NameplatesNav.Reveal("friendlyHealthTextMouseover", { kind = "friendly" }))
    mw:RunTimers(1000)
    assert(P.NameplatesWorkspace.Kind() == "friendly" and hp:IsVisible() and hp.on == false,
        "Friendly HP switch read Enemy's value")
    assert(config.enemyHealthTextVisible == true, "the Friendly switch wrote Enemy's setting")
    assert(P.NameplatesWorkspace.Open("enemy"))
    assert(P.Set("nameplates", "friendlyHealthTextVisible", previousFriendly))
    assert(P.Set("nameplates", "enemyHealthTextVisible", prior))
end
-- A hit lands exactly on the editor: its part on a plate type that has it, All settings open, the row
-- shown (built once: a second hit finds the same row). A preview-edited setting (X/Y, size; owner rule
-- 3: no slider) selects its element in the preview instead.
local hitRows = {}
local function Open(case, repeatHit)
    if not repeatHit then
        assert(M.SelectPage("home"))
        Ready()
    end
    local record=records['msufsuite.nameplates.'..case[1]]
    local selected,anchored,exact=(M.Search._RoutingAPI or api).OpenSearchTarget(record.key,record.label,record.label,record.anchor,record.route,record.exactTarget)
    mw:RunTimers(1000)
    local overlay = (Registry.Setting(case[1]).editor or ""):find("^overlay:")
    if arg[4] == "fallback" and overlay and not exact then
        -- A host without named search resolvers cannot open an editor overlay exactly.
        EditorGap(false, "fallback host: the overlay setting " .. case[1] .. " did not resolve exactly")
        return
    end
    assert(selected and anchored and exact,'cold target did not resolve exactly: '..case[1])
    local landed, _, part = Landed(case[1])
    assert(landed, 'the editor did not open the part of ' .. case[1])
    local setting = Registry.Setting(case[1])
    if Registry.PreviewEdited(setting) or setting.previewOnly then
        -- An element that is off has no sample (owner rule 7); its row says so.
        local element = P.NameplatesElements.BY_KEY[part.key]
        local handle = preview.body._selectedHandle
        local def = handle and P.NameplatesElements.ForHandle(handle)
        if element and P.NameplatesElements.On(preview, element) then
            assert(handle and handle:IsVisible() and def and def.key == part.key,
                'the preview did not select the element of ' .. case[1])
        end
        return
    end
    if Registry.SwitchOnly(setting, case[1]) then
        local item = Registry.ItemOf(case[1])
        local row
        if item then
            local all = EditorModule().allSettings.Current(P.NameplatesNav.ui)
            row = all and all.rowByKey[case[1]]
            assert(row and row.spec.checklist == item and row.frame:IsVisible(), "hidden checklist switch: " .. case[1])
        else
            local switch = PartSwitch(part.key)
            assert(switch and switch:IsVisible(), "hidden parts list switch: " .. case[1])
        end
        return
    end
    local widget = EditorWidget(case[1])
    assert(widget and widget:IsVisible(),'target is hidden: '..case[1])
    local previous = hitRows[case[1]]
    local owner = P.NameplatesNav.ui
    if repeatHit or previous and previous.owner == owner then
        assert(previous and previous.owner == owner and previous.widget == widget, "the row was rebuilt: " .. case[1])
    end
    hitRows[case[1]] = { owner = owner, widget = widget }
end
-- The editor's health part (Shape) holds the Slanted and Rounded switches themselves (the Style
-- accordion's links to Bars are gone); they write the settings the Bars sections show.
local function ShapeSwitch(key)
    assert(P.OpenNameplateSetting(key))
    mw:RunTimers(1000)
    local switch = assert(EditorWidget(key), "the health part lacks the switch " .. key)
    assert(Landed(key) and switch:IsVisible(), "the health part did not show " .. key)
    local before = P.Get("nameplates", key)
    switch:Click()
    assert(P.Get("nameplates", key) == not before and M.activeKey == "suite_nameplates", key .. " did not write its setting")
    switch:Click()
    assert(P.Get("nameplates", key) == before, key .. " did not write its setting back")
end
local function SlantedLink()
    if not slantedTarget or slantedTarget.section ~= "bars_slanted" then return end
    ShapeSwitch("enemySlantedHealth")
end
local function RoundedLink()
    if not (M.BarsRoundedProvider and M.BarsRoundedProvider()) then return end -- no Bars scope: a core with the preset hook
    local target = assert(P.NameplateBarTextures.Target("enemyRoundedHealth"), "Rounded Nameplates lacks a Bars target")
    assert(target.section == "bars_rounded")
    assert(not placements.enemyRoundedHealth, "the Nameplates menu built a second Rounded toggle")
    ShapeSwitch("enemyRoundedHealth")
    assert(Suite.HostBridge.OpenExactMenuSetting(M, "opt_bars", target.section, "msufsuite.nameplates.enemyRoundedHealth"))
    assert(M.activeKey == "opt_bars" and M.SelectedBarsExtension() == "suite_nameplates")

    local coreBars = env.MSUF_DB.bars
    local rounded, slanted = coreBars.roundedFramesEnabled, coreBars.slantedBarsEnabled
    coreBars.roundedFramesEnabled, coreBars.slantedBarsEnabled = true, false
    local body = assert(M.cache.opt_bars.sections.bars_rounded)
    local entry = assert(P.HM.GetSectionEntry(body))
    assert(entry.outer:IsVisible())
    local setting = P.Meta("opt_bars", "nameplates", "enemyRoundedHealth", "setting", target.section)
    local toggle = assert(M.RuntimeControlCatalog.Get(setting.controlId), "the shared Rounded section lacks the Nameplates toggle").widget
    assert(toggle:IsVisible())
    controlsBySection[target.section] = { enemyRoundedHealth = toggle }
    M.RequestRefresh(M.cache.opt_bars.ctx, "rounded-nameplate-test")
    mw:RunTimers(1000)
    if toggle:GetChecked() then toggle:Click() end
    assert(not P.Get("nameplates", "enemyRoundedHealth"))
    toggle:Click()
    assert(P.Get("nameplates", "enemyRoundedHealth"), "the Rounded Nameplates switch did not update the existing profile")
    assert(M.SelectBarsExtension(nil) and entry.outer:IsVisible() and toggle:IsVisible())
    assert(Suite.HostBridge.OpenExactMenuSetting(M, "opt_bars", target.section, setting.settingKey))
    assert(M.SelectedBarsExtension() == "suite_nameplates" and M.cache.opt_bars.sections.bars_rounded == body)
    assert(M.ResetPageToDefaults("opt_bars"))
    assert(not P.Get("nameplates", "enemyRoundedHealth"), "Bars Nameplates reset skipped Rounded")
    coreBars.roundedFramesEnabled, coreBars.slantedBarsEnabled = rounded, slanted
end
-- The style palette is the whole nameplate's ::: (owner rule 1: MSUF's color shortcut, no own button).
local function CheckStyleColors()
    if not P.W.OpenContextColors then return end
    assert(M.SelectPage("suite_nameplates"))
    local openColors = P.OpenRuleColors
    for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        assert(P.NameplatesNav.SelectPart("plate", { kind = scope }))
        mw:RunTimers(1000)
        local inspector = P.NameplatesNav.ui.inspector
        local button = inspector.chips.colors
        assert(P.NameplatesWorkspace.Kind() == scope and inspector.part.key == "plate" and button:IsVisible(),
            "the whole nameplate has no ::: color shortcut on " .. scope)
        local opened
        P.OpenRuleColors = function(anchor, title, id, palette)
            assert(anchor == button and title == "Colors" and id == "nameplates")
            local expected = scope .. "BackdropColor"
            for _, rule in ipairs(palette) do if rule.key == expected then opened = true end end
        end
        button:Click()
        P.OpenRuleColors = openColors
        assert(opened, "the ::: shortcut opened the wrong Nameplate palette on " .. scope)
    end
end
SlantedLink()
RoundedLink()
CheckStyleColors()
for _, scope in ipairs({ "neutral", "friendly" }) do
    assert(P.NameplatesWorkspace.Open(scope))
    Open({ "enemyHideInCombat" })
    assert(P.NameplatesWorkspace.Kind() == "enemy", "Load Conditions search did not switch from " .. scope)
end
for _, case in ipairs(cases) do
    Open(case)
    Open(case, true)
end

do
    local config = P.S.Config("nameplates")
    local look, enabled, custom = config.enemyLook, config.enemyHealthGradientEnabled, config.enemyBarsOverride
    config.enemyLook, config.enemyHealthGradientEnabled, config.enemyBarsOverride = 3, true, true
    assert(P.NameplatesWorkspace.Open("enemy"))
    preview:Paint()
    local texture = assert(healthGradient and healthGradient[2], "the common preview did not paint the health gradient")
    assert(texture:IsShown() and texture.gradientAxis == "HORIZONTAL")
    config.enemyLook, config.enemyHealthGradientEnabled = look, enabled
    preview:Paint()
    assert(not texture:IsShown(), "the common preview retained a disabled gradient")
    config.enemyBarsOverride = custom
end

do
    Open({ "neutralRangeAlpha" })
    assert(P.NameplatesWorkspace.Kind() == "neutral")
    assert(records["msufsuite.nameplates.neutralRangeAlpha"].exactTarget.sectionId
        == Registry.SectionId(Registry.PartOf("neutralRangeAlpha")))
    Open({ "neutralRangeSpell" })
    assert(EditorWidget("neutralRangeSpell"):GetObjectType() == "EditBox", "spell ID search did not open the input")
    Open({ "friendlyNpcExtraTextTitleSize" })
    local _, partKey = P.NameplatesNav.Current()
    assert(P.NameplatesWorkspace.Kind() == "friendlyNpc" and partKey == "ExtraTextTitle",
        "NPC title search must select the indicator")
    local hit, kind = ColorHit("friendlyNpcExtraTextTitleColor")
    assert(hit and kind == "friendlyNpc" and select(2, P.NameplatesNav.Current()) == "ExtraTextTitle",
        "text color did not resolve to the selected indicator")
end

-- Friendly castbars share the castbar's general settings; the preview edits the cast target and
-- the HP text of a names-only plate without touching live visibility, and builds no X/Y rows (owner
-- rule 3). An element that is off has no sample to drag (owner rule 7) until its switch is on.
do
    local _, displayScopes = Registry.Setting("enemyCastDisplay")
    for _, scope in ipairs({ "enemy", "friendly", "neutral", "friendlyNpc" }) do
        assert(Registry.HasScope(displayScopes, scope), "Castbar display provider missing for " .. scope)
        local key = scope .. "InterruptFeedbackWho"
        local _, scopes = Registry.Setting(key)
        for _, other in ipairs({ "enemy", "friendly", "neutral", "friendlyNpc" }) do
            assert(scopes and Registry.HasScope(scopes, other) == (other == scope),
                "Interrupted cast attribution has the wrong scope: " .. key .. " / " .. other)
        end
    end
    local values = { enemyCastEnabled = P.Get("nameplates", "enemyCastEnabled"), enemyCastDisplay = P.Get("nameplates", "enemyCastDisplay"),
        enemyCastSpellTarget = P.Get("nameplates", "enemyCastSpellTarget"), friendlyNamesOnly = P.Get("nameplates", "friendlyNamesOnly") }
    P.NameplatesWorkspace.Open("friendly")
    Open({ "friendlyCastSize" })
    P.SetMany("nameplates", { enemyCastEnabled = 3, enemyCastDisplay = 2, enemyCastSpellTarget = false, friendlyNamesOnly = 2 })
    mw:RunTimers(1000)
    assert(P.NameplatesNav.SelectPart("castTarget", { kind = "friendly", show = true }))
    assert(not preview.body._selectedHandle, "the preview showed the cast target that is off")
    for _, key in ipairs({ "friendlyCastTargetOffsetX", "friendlyCastTargetOffsetY", "enemyCastOffsetX", "enemyCastOffsetY" }) do
        assert(not EditorWidget(key), "Castbar still built an X/Y row: " .. key)
    end
    assert(P.Get("nameplates", "enemyCastEnabled") == 3 and not P.Get("nameplates", "enemyCastSpellTarget"),
        "Castbar preview changed shared live visibility")
    P.SetMany("nameplates", { enemyCastEnabled = 2, enemyCastSpellTarget = true, friendlyNamesOnly = values.friendlyNamesOnly })
    mw:RunTimers(1000)
    assert(P.NameplatesNav.SelectPart("castTarget", { kind = "friendly", show = true }))
    local handle = preview.body._selectedHandle
    assert(handle and handle:IsVisible() and handle.keyX == "friendlyCastTargetOffsetX" and handle.keyY == "friendlyCastTargetOffsetY",
        "Friendly cast-target preview did not select its element for X/Y editing")
    assert(P.Set("nameplates", "friendlyNamesOnly", 2))
    mw:RunTimers(1000)
    assert(P.NameplatesNav.SelectPart("healthText", { kind = "friendly", show = true }))
    local hp = preview.body._selectedHandle
    assert(hp and hp.keyX == "friendlyHealthTextOffsetX" and hp:IsVisible(), "name-only sample cannot edit health text")
    assert(P.Get("nameplates", "friendlyNamesOnly") == 2 and P.Get("nameplates", "enemyCastEnabled") == 2,
        "preview changed the friendly display mode")
    P.SetMany("nameplates", values)
end

do
    Open({ "enemyFadeOutOfCombatAlpha" })
    -- The out-of-combat sample is a state of the preview toolbar's Sample menu (owner rule 7: no
    -- "Show in preview" buttons); the general fade is the plate's default sample.
    local ooc
    for _, state in ipairs(P.NameplatesEditorTools.SAMPLE_STATES) do
        if state.key == "oocSample" then ooc = state end
    end
    assert(ooc and not ooc.read(preview), "the Sample menu lacks the out-of-combat state")
    ooc.write(preview, true)
    assert(ooc.read(preview) and preview.opacitySample == true, "the out-of-combat sample did not switch on")
    ooc.write(preview, false)
    assert(not ooc.read(preview), "the out-of-combat sample did not switch off")
    local names = { "enemyFadeHealth", "enemyFadeHealthBackground", "enemyFadeKeepText" }
    local saved = {}
    for _, key in ipairs(names) do saved[key] = P.Get("nameplates", key) end
    assert(P.NameplatesWorkspace.Open("enemy"))
    P.SetMany("nameplates", { enemyFadeHealth = 100, enemyFadeHealthBackground = 25, enemyFadeKeepText = false })
    P.PreviewNameplateOpacity(false)
    local name, hp = preview.kit.entries["enemy.Name"].region, preview.kit.entries["enemy.HealthText"].region
    assert(name:GetAlpha() == .25 and hp:GetAlpha() == .25, "background-only fade left preview text visible")
    P.Set("nameplates", "enemyFadeKeepText", true)
    preview:Paint()
    assert(name:GetAlpha() == 1 and hp:GetAlpha() == 1, "Keep Text did not restore the preview text")
    P.SetMany("nameplates", saved)
end

-- Status indicators: selecting a part (a parts-list row click) selects its element in the preview;
-- the preview shows every enabled indicator and never an off one, and selecting writes nothing.
-- (The accordion's "Preview current", "Show all" and More Options buttons are gone: owner rules 2, 7.)
do
    local function SelectShown(part)
        assert(P.NameplatesNav.SelectPart(part, { kind = "enemy", show = true }))
        mw:RunTimers(1000)
        return preview.body._selectedHandle
    end
    Open({ "enemyStatusCombatSize" })
    local key = "enemy.StatusCombat"
    assert(not P.Get("nameplates", "enemyStatusCombat"), "new combat indicator should default to off")
    assert(not SelectShown("StatusCombat"), "an off indicator appeared on the plate")
    assert(not P.Get("nameplates", "enemyStatusCombat"), "selecting wrote the live combat switch")
    P.SetMany("nameplates", { enemyStatusCombat = true, enemyStatusDND = true, enemyStatusAFK = false })
    local handle = assert(SelectShown("StatusCombat"))
    assert(handle._key == key and handle:IsVisible(), "status preview did not select the combat icon")
    local samples = assert(statusSamples.enemy)
    assert(not records["msufsuite.nameplates.enemyStatusLeaderSize"], "enemy group role leaked into search")
    assert(not records["msufsuite.nameplates.friendlyStatusBossNumberSize"], "friendly boss number leaked into search")
    Open({ "enemyStatusDNDSize" })
    assert(SelectShown("StatusDND")._key == "enemy.StatusDND", "DND text has no draggable preview handle")
    assert(SelectShown("StatusCombat")._key == key and samples.StatusDND.frame:IsShown(),
        "selecting an indicator hid the other enabled ones")
    assert(samples.StatusDND.frame:IsShown() and samples.StatusCombat.frame:IsShown(),
        "the preview did not show both enabled NPC and player indicators")
    assert(not samples.StatusAFK or not samples.StatusAFK.frame:IsShown(), "the preview displayed an off indicator")
    Open({ "enemyThresholdWidth" })
    Open({ "enemyFocusMarkerSize" })
    P.Set("nameplates", "enemyFocusMarker", true)
    assert(SelectShown("focusMarker")._key == "enemy.focusMarker", "focus preview has no editable handle")
    Open({ "enemyIdentityIcons" })
    P.Set("nameplates", "enemyIdentityIcons", 4)
    assert(SelectShown("identity")._key == "enemy.identity", "identity preview has no editable handle")
    SelectShown("name")
    -- Enabled player indicators stay on the interactive preview to be moved.
    assert(samples.StatusDND.frame:IsShown(), "leaving the status part hid an enabled indicator")
    P.SetMany("nameplates", { enemyStatusCombat = false, enemyStatusDND = false, enemyFocusMarker = false, enemyIdentityIcons = 1 })
end

do
    local cases = {
        { "enemy", "SoftTarget", "SoftTarget", "soft" },
        { "neutral", "quest", "quest", "quest" },
        { "enemy", "elite", "elite", "elite" },
        { "enemy", "identity", "identity", "identity" },
        { "enemy", "focusMarker", "focusMarker", "focus" },
        { "neutral", "Classification", "Classification", "classification" },
        { "friendly", "RaidIcon", "RaidIcon", "raid" },
        { "friendlyNpc", "Level", "Level", "level" },
        -- The target arrows part is on every plate type in the editor (its settings were Enemy's accordion).
        { "friendly", "targetRight", "target", "target" },
    }
    -- A click on a status sample (left or right) selects its part in the inspector, on the plate type
    -- that owns the setting (owner rule 2: a click selects; the accordion's status tabs are gone).
    assert(P.SetMany("nameplates", { enemyIdentityIcons = 4, friendlyTargetHideFriendly = false, friendlyTargetMarker = true }))
    for _, case in ipairs(cases) do
        local scope, element, sample, _, owner = unpack(case)
        local side = scope:match("^friendly") and "friendly" or "enemy"
        owner = owner or scope
        for _, button in ipairs({ "LeftButton", "RightButton" }) do
            assert(P.NameplatesWorkspace.Open(scope))
            preview:FocusStatusOffset(nil, element, sample)
            local handle = assert(preview.kit.entries[side .. "." .. element], element).region
            assert(handle:IsVisible(), "status fixture did not show " .. scope .. "." .. element)
            local def = assert(P.NameplatesElements.ForHandle(handle), element)
            handle:Click(button)
            local _, partKey = P.NameplatesNav.Current()
            assert(P.NameplatesWorkspace.Kind() == owner and partKey == def.key,
                button .. " did not select " .. owner .. " part " .. def.key .. " from " .. scope)
        end
    end
    assert(P.NameplatesWorkspace.Open("neutral"))
    preview:FocusStatusOffset(nil, "quest", "quest")
    assert(preview.kit.entries["enemy.quest"].region):Click("LeftButton")
    assert(P.NameplatesWorkspace.Kind() == "neutral" and select(2, P.NameplatesNav.Current()) == "questMarker",
        "clicking the Neutral sample did not open Neutral's quest settings")
    -- A names-only friendly player shows its name only (FriendlyNames.PaintPlain): its arrows show while edited.
    assert(P.NameplatesWorkspace.Open("friendly") and P.Get("nameplates", "friendlyNamesOnly") == 2)
    preview:FocusStatusOffset(nil, "targetRight", "target")
    local arrows = preview.kit.entries["friendly.targetRight"].region
    assert(arrows:IsVisible(), "editing the names-only friendly arrows hid them")
    preview:Edit("text", "Name")
    assert(not arrows:IsVisible(), "the names-only friendly preview showed target arrows the plate does not show")
    assert(P.SetMany("nameplates", { enemyIdentityIcons = 1, friendlyTargetHideFriendly = true }))
end

-- The editor page (Parts | Inspector | Preview). The old accordion checks of this block (section order
-- per plate type, the status layer chip, section resets, Style/Basics tabs, header feature switches,
-- the status "Indicator" picker and its "Preview current"/"Show all" buttons) are gone with the
-- accordion; their behaviour is checked here through the editor: parts, the inspector's switch and
-- part reset, the whole nameplate's ::: palette, search landings and the preview.
do
    local ui = assert(P.NameplatesWorkspace.ui)
    local config = P.S.Config("nameplates")
    local function SelectShown(part, kind)
        assert(P.NameplatesNav.SelectPart(part, { kind = kind, show = true }))
        mw:RunTimers(1000)
        return preview.body._selectedHandle
    end
    local function Inspector() return P.NameplatesNav.ui.inspector end
    -- Health position: a preview-edited setting; its search lands on the health part and the preview
    -- edits it on the matching plate type.
    local friendlyDisplay = P.Get("nameplates", "friendlyNamesOnly")
    P.Set("nameplates", "friendlyNamesOnly", 4)
    for _, side in ipairs({ "enemy", "friendly" }) do
        local rule = P.catalog.nameplates.rules[side .. "HealthOffsetX"]
        local section, _, exact = P.NameplateSearchTarget(rule)
        assert(section == Registry.SectionId(Registry.PartOf(rule.key)) and exact == false,
            "health position search did not move to the shared preview")
        local handle = SelectShown("health", side)
        assert(handle and handle.keyX == side .. "HealthOffsetX" and handle.keyY == side .. "HealthOffsetY"
            and P.NameplatesWorkspace.Side() == side, side .. " health position is no longer editable in the shared preview")
    end
    P.Set("nameplates", "friendlyNamesOnly", friendlyDisplay)
    -- Player-only status settings stay with Friendly players.
    Open({ "friendlyStatusLeaderSize" })
    assert(P.NameplatesWorkspace.Kind() == "friendly", "player status search did not leave Friendly NPC")
    local _, leaderPart = P.NameplatesNav.Current()
    local _, leaderBits = Registry.Setting("friendlyStatusLeaderSize")
    assert(leaderPart == Registry.PartOf("friendlyStatusLeaderSize").key and not Registry.HasScope(leaderBits, "friendlyNpc"))
    P.NameplatesWorkspace.Open("friendlyNpc")
    mw:RunTimers(1000)
    assert(select(2, P.NameplatesNav.Current()) ~= leaderPart, "NPC tab kept the previous player-only status settings")
    -- Opening the personal display preserves the real plate type for the return trip.
    local kindBefore = P.NameplatesWorkspace.Kind()
    Open({ "nameplatePersonalStyle" })
    assert(P.NameplatesWorkspace.Kind() == kindBefore and P.NameplatesWorkspace.Tab() == "personal"
        and preview.personalPage.frame:IsVisible() and not preview.canvas:IsShown(), "search did not show the personal sample")
    for _, key in ipairs({ "enemyNameplateNpcHideList", "neutralNameplateNpcDimList", "friendlyNpcNameplateTotemIcons" }) do
        assert(not records["msufsuite.nameplates." .. key], "retired NPC list appeared in search: " .. key)
    end
    for _, key in ipairs({ "enemyNameMaxWidth", "friendlyNameMaxWidth", "nameplateNpcLastWord", "nameplateFirstNameOnly" }) do
        assert(not records["msufsuite.nameplates." .. key], "retired name setting appeared in search: " .. key)
    end
    assert(not records["msufsuite.nameplates.enemyFillTexture"], "retired fill texture appeared in search")
    -- Range Check: each plate type's automatic range rule is its own.
    for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        local key = scope .. "RangeAuto"
        assert(records["msufsuite.nameplates." .. key].exactTarget.sectionId == Registry.SectionId(Registry.PartOf(key)),
            "range search did not open " .. scope)
        local _, bits = Registry.Setting(key)
        for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
            assert(Registry.HasScope(bits, kind) == (kind == scope), "range toggle leaked into " .. kind)
        end
    end
    -- The style palette is the whole nameplate's ::: on each plate type (no second color editor).
    local function Palette(scope)
        local colors = {}
        for _, rule in ipairs(EditorModule().adapter.Colors(Registry.Part("plate"), scope) or {}) do colors[rule.key] = true end
        return colors
    end
    local enemyColors, neutralColors = Palette("enemy"), Palette("neutral")
    assert(not enemyColors.enemyPowerTextColor and not enemyColors.enemyFocusReminderColor,
        "Style has a second editor for a text color")
    assert(enemyColors.enemyBorderColor and neutralColors.neutralBorderColor and not neutralColors.enemyBorderColor and enemyColors.enemyBossColor
        and enemyColors.enemyTargetColor and enemyColors.enemyCastIconBorderColor, "enemy style palette is incomplete")
    for _, scope in ipairs({ "friendly", "friendlyNpc" }) do
        local colors = Palette(scope)
        assert(colors[scope .. "BackdropColor"])
        for _, key in ipairs({ "questNeutralColor", "questHostileColor", "castHealthInterruptible", "castHealthLocked",
            "executePulseColor" }) do
            local enemyKey = Registry.Stored("enemy", key)
            assert(enemyColors[enemyKey] and not colors[enemyKey], "Enemy color leaked into " .. scope .. ": " .. key)
        end
    end
    -- Name centering and NPC titles land on their plate type's name parts.
    for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        local side = scope:match("^friendly") and "friendly" or "enemy"
        local key = scope .. "CenterName"
        local rule = assert(P.catalog.nameplates.rules[key])
        local section = P.NameplateSearchTarget(rule)
        assert(rule.default == false and section == Registry.SectionId(Registry.PartOf(key)),
            "centering search is missing from the name part")
        P.NameplatesWorkspace.Open(scope == side and (side == "enemy" and "neutral" or "friendlyNpc") or side)
        Open({ key })
        assert(P.NameplatesWorkspace.Kind() == scope, "centering search opened the wrong nameplate type")
        if scope ~= "friendly" then
            Open({ scope .. "ExtraTextTitle" })
            assert(P.NameplatesWorkspace.Kind() == scope, "NPC title search opened the wrong nameplate type")
        end
    end
    do
        local originalCenter = config.friendlyNpcCenterName
        config.friendlyNpcCenterName = true
        assert(P.NameplatesWorkspace.CopyValues("friendlyNpc", "neutral", { style = true }).neutralCenterName,
            "Copy To lost the name centering preference")
        local look, display, offset = config.enemyLook, config.friendlyNPCs, config.friendlyNameOffsetX
        config.enemyLook, config.friendlyNPCs, config.friendlyNameOffsetX = 3, 5, -42
        preview:ShowSample("friendly", "friendlyNpc")
        preview:Paint()
        local name = assert(preview.kit.entries["friendly.Name"]).region
        local point, owner, relative, x = name:GetPoint(1)
        assert(point == "BOTTOM" and owner == preview.sampleCells.friendly and relative == "CENTER" and x == 0,
            "Name only preview did not center the text independently of its horizontal offset")
        local oldTitle, oldFade, oldKeep = config.friendlyNpcExtraTextTitle, config.friendlyNpcFadeHealth, config.friendlyNpcFadeKeepText
        config.friendlyNpcExtraTextTitle, config.friendlyNpcFadeHealth, config.friendlyNpcFadeKeepText = true, 40, false
        preview:Paint()
        local title = assert(preview.kit.entries["friendlyNpc.ExtraTextTitle"]).region
        local where, textOwner, from = title:GetPoint(1)
        assert(title:IsVisible() and where == "TOP" and textOwner == name and from == "BOTTOM",
            "name-only NPC title preview is not below the name")
        assert(title:GetAlpha() == .4, "NPC title stayed opaque while the name faded")
        config.friendlyNpcFadeKeepText = true
        preview:Paint()
        assert(title:GetAlpha() == 1, "Keep Text did not restore the NPC title in the preview")
        config.friendlyNpcExtraTextTitle, config.friendlyNpcFadeHealth, config.friendlyNpcFadeKeepText = oldTitle, oldFade, oldKeep
        config.enemyLook, config.friendlyNPCs, config.friendlyNameOffsetX = look, display, offset
        config.friendlyNpcCenterName = originalCenter
        local enemyTitle, enemyPlayer = config.enemyExtraTextTitle, preview.enemyPlayer
        config.enemyExtraTextTitle = true
        assert(P.NameplatesWorkspace.Open("enemy"))
        preview:Edit("anchor", "Health")
        preview.enemyPlayer = false
        preview:Paint()
        local enemySubtitle = assert(preview.kit.entries["enemy.ExtraTextTitle"]).region
        assert(enemySubtitle:IsVisible(), "enemy NPC preview lost its title")
        preview.enemyPlayer = true
        preview:Paint()
        assert(not enemySubtitle:IsVisible(), "enemy player preview showed an NPC title")
        config.enemyExtraTextTitle, preview.enemyPlayer = enemyTitle, enemyPlayer
        local neutralDisplay = P.RuleRow("suite_nameplates", "nameplates", P.catalog.nameplates.rules.neutralPlateNameOnly)
        local nameOnly, mode = config.neutralPlateNameOnly, config.neutralNameOnlyMode
        local choices = type(neutralDisplay.values) == "function" and neutralDisplay.values() or neutralDisplay.values
        assert(#choices == 4, "Neutral Display did not expose both attackability choices")
        for _, choice in ipairs({ 3, 4, 2, 1 }) do
            assert(neutralDisplay.set(choice) and neutralDisplay.get() == choice, "Neutral Display did not save choice " .. choice)
            assert(config.neutralNameOnlyMode == math.max(1, choice - 1), "Neutral Display left an obsolete attackability condition")
        end
        config.neutralPlateNameOnly, config.neutralNameOnlyMode = nameOnly, mode
        for _, scopes in ipairs({ { "enemy", "neutral" }, { "neutral", "enemy" } }) do
            local source, target = unpack(scopes)
            local sourceKey, targetKey = source .. "PlateNameOnly", target .. "PlateNameOnly"
            local original = config[sourceKey]
            local row = P.RuleRow("suite_nameplates", "nameplates", P.catalog.nameplates.rules[sourceKey])
            assert(row.kind == "dropdown" and row.label == P.Tr("Display"), source .. " is missing the Display dropdown")
            for _, value in ipairs({ true, false }) do
                config[sourceKey] = value
                local values = P.NameplatesWorkspace.CopyValues(source, target, { style = true })
                assert(values[targetKey] == value, "Copy To lost the display mode for " .. target)
            end
            config[sourceKey] = original
        end
        -- Neutral to Enemy takes the look, the per-type settings outside the plate sections (bar geometry, health
        -- colors and shapes) and, under Auras, the aura rows and their display; the copied look does not turn to Custom.
        local before = P.Suite.CopyValue(config)
        config.neutralLook, config.enemyLook = 4, 1
        config.neutralRoundedHealth = not P.Get("nameplates", "enemyRoundedHealth")
        config.neutralAggroFillEnabled = not P.Get("nameplates", "enemyAggroFillEnabled")
        config.auraNeutralDotsAlpha, config.neutralAuraStackSize = 45, 17
        assert(P.NameplatesWorkspace.Open("neutral"))
        ui.copy:Click()
        local copyPopup = assert(ui.copyPopup.GetPopup())
        copyPopup._targetBtns.enemy:Click()
        assert(copyPopup._checks[#copyPopup._checks]:IsEnabled(), "Copy To did not offer the Auras category")
        copyPopup._runBtn:Click()
        for _, field in ipairs({ "Look", "BarGeometry", "RoundedHealth", "AggroFillEnabled", "CastSeamLine", "AuraStackSize" }) do
            assert(P.Get("nameplates", "enemy" .. field) == P.Get("nameplates", "neutral" .. field), "Copy To skipped " .. field)
        end
        assert(config.auraEnemyDotsAlpha == 45, "Copy To skipped the aura rows")
        for key in pairs(config) do config[key] = nil end
        for key, value in pairs(before) do config[key] = value end
        -- Every copied key belongs to the target type (enemy + "NpcBuffs" is no Friendly key), the type's on/off switch
        -- (Blizzard's visibility on friendly types) never goes with it, and Auras off leaves the aura rows alone.
        local all = { auras = true, style = true, text = true, cast = true, status = true, positions = true,
            dimensions = true, visibility = true, opacity = true, range = true, clicks = true }
        for _, pair in ipairs({ { "enemy", "friendly" }, { "friendlyNpc", "friendly" }, { "neutral", "friendlyNpc" } }) do
            local copied = P.NameplatesWorkspace.CopyValues(pair[1], pair[2], all)
            for key in pairs(copied) do
                assert(P.Suite.NameplateKinds.KindOf(key) == pair[2], pair[1] .. " copy wrote another type's " .. key)
            end
            assert(copied[pair[2] .. "SkinEnabled"] == nil, "Copy To turned a plate type on or off")
        end
        -- A text the target type has no control for stays behind; Neutral shows threat, so that one goes along.
        config.enemyExtraTextThreat, config.enemyExtraTextThreatUnknown = true, true
        config.enemyExtraTextForces, config.enemyExtraTextForcesUnknown = true, true
        for _, target in ipairs({ "neutral", "friendly", "friendlyNpc" }) do
            local copied = P.NameplatesWorkspace.CopyValues("enemy", target, all)
            for key in pairs(copied) do assert(not Registry.Dropped(key), "Copy To wrote " .. key .. ", which its tab does not show") end
            assert(copied[target .. "ExtraTextThreat"] == (target == "neutral" or nil), "Copy To lost Neutral's threat text")
        end
        for key in pairs(config) do config[key] = nil end
        for key, value in pairs(before) do config[key] = value end
        do
            local hostile = { enemy = true, neutral = true }
            local supports = {
                Forces = { enemy = true }, Title = { enemy = true, neutral = true, friendlyNpc = true },
                Guild = { enemy = true, friendly = true }, Threat = hostile, TankThreat = hostile,
            }
            local raid = { enemy = { "enemyNpc", "enemyPlayer" }, neutral = { "neutralNpc" },
                friendly = { "friendlyPlayer" }, friendlyNpc = { "friendlyNpc" } }
            for from in pairs(raid) do
                for to, kinds in pairs(raid) do
                    if from ~= to then
                        local copied = P.NameplatesWorkspace.CopyValues(from, to, all)
                        for group, enabled in pairs(supports) do
                            for _, field in ipairs({ "", "Anchor", "X", "Y", "Size", "Color", "Unknown", "Layer" }) do
                                if field ~= "Layer" or group == "Threat" then
                                    local key = to .. "ExtraText" .. group .. field
                                    assert((copied[key] ~= nil) == (enabled[from] and enabled[to] or false), from .. " to " .. key)
                                end
                            end
                        end
                        for _, kind in ipairs(kinds) do
                            assert((copied[kind .. "RaidVisible"] ~= nil) == (hostile[from] and hostile[to] or false),
                                from .. " to " .. kind .. " raid visibility")
                            assert(copied[kind .. "WorldVisible"] ~= nil, from .. " to " .. kind .. " open world")
                        end
                    end
                end
            end
            config.friendlyExtraTextThreatX, config.enemyExtraTextThreatX = -213, 87
            config.enemyExtraTextThreat, config.enemyExtraTextThreatColor = true, "aabbcc"
            config.enemyNpcRaidVisible, config.enemyPlayerRaidVisible = false, false
            config.friendlyExtraTextTargetX, config.enemyExtraTextTargetX = 24, 93
            assert(P.NameplatesWorkspace.Open("friendly"))
            ui.copy:Click()
            copyPopup._targetBtns.enemy:Click()
            local affecting = env.UnitAffectingCombat
            env.UnitAffectingCombat = function() return true end
            copyPopup._runBtn:Click()
            assert(config.enemyExtraTextTargetX == 93, "Copy wrote while entering combat")
            env.UnitAffectingCombat = affecting
            copyPopup._runBtn:Click()
            assert(config.enemyExtraTextTargetX == 24 and config.enemyExtraTextThreatX == 87
                and config.enemyExtraTextThreat and config.enemyExtraTextThreatColor == "aabbcc"
                and config.enemyNpcRaidVisible == false and config.enemyPlayerRaidVisible == false,
                "Copy applied inaccessible Friendly settings to Enemy")
            for key in pairs(config) do config[key] = nil end
            for key, value in pairs(before) do config[key] = value end
        end
        -- The places of the focus diamond and the class resource go with Position, not with Style.
        for _, pair in ipairs({ { "enemy", "neutral" }, { "neutral", "enemy" }, { "friendly", "friendlyNpc" }, { "friendlyNpc", "friendly" } }) do
            local style = P.NameplatesWorkspace.CopyValues(pair[1], pair[2], { style = true })
            local place = P.NameplatesWorkspace.CopyValues(pair[1], pair[2], { positions = true })
            for _, field in ipairs({ "FocusMarkerX", "FocusMarkerY", "TargetClassResourceY" }) do
                local key = pair[2] .. field
                local rule = P.catalog.nameplates.rules[key]
                assert(style[key] == nil and (place[key] ~= nil) == (rule ~= nil), "Copy To put " .. key .. " under the wrong category")
            end
            assert(style[pair[2] .. "TargetClassResourceWidth"] ~= nil, "Copy To lost the class resource's size under Style")
        end
        all.auras = nil
        assert(P.NameplatesWorkspace.CopyValues("neutral", "enemy", all).auraEnemyDotsAlpha == nil,
            "Copy To copied aura rows with Auras off")
        local saved = { friendlyNpcRangeAlpha = config.friendlyNpcRangeAlpha, friendlyNpcContextEnabled = config.friendlyNpcContextEnabled,
            neutralRangeAlpha = config.neutralRangeAlpha, neutralContextEnabled = config.neutralContextEnabled, look = config.enemyLook }
        config.friendlyNpcRangeAlpha, config.friendlyNpcContextEnabled = 63, true
        local values = P.NameplatesWorkspace.CopyValues("friendlyNpc", "neutral", { range = true })
        assert(values.neutralRangeAlpha == 63 and values.neutralContextEnabled == nil and values.enemyRangeAlpha == nil,
            "copying Friendly NPC range changed a different category or scope")
        values = P.NameplatesWorkspace.CopyValues("friendlyNpc", "neutral", { visibility = true })
        assert(values.neutralContextEnabled and values.enemyContextEnabled == nil and values.neutralRangeAlpha == nil,
            "copying Friendly NPC context changed a different category or scope")
        values = P.NameplatesWorkspace.CopyValues("friendlyNpc", "neutral", { style = true })
        assert(values.neutralPlateNameTypeColor == P.Get("nameplates", "friendlyNpcPlateNameTypeColor"),
            "copying Friendly NPC style missed the scoped name color setting")
        assert(values.neutralTargetPatternTexture == P.Get("nameplates", "friendlyNpcTargetPatternTexture"),
            "copying Friendly NPC style missed the scoped target pattern")
        for key in pairs(values) do
            local rule = P.catalog.nameplates.rules[key]
            assert(rule and (Registry.ScopeOf(key) == "neutral" or key:match("^neutral[A-Z]") or key:match("^auraNeutral[A-Z]")),
                "copying Friendly NPC style included a shared setting")
        end
        assert(P.NameplatesWorkspace.Open("friendlyNpc"))
        ui.copy:Click()
        local popup = assert(ui.copyPopup.GetPopup())
        assert(popup:IsShown())
        popup._targetBtns.neutral:Click()
        assert(popup._checks[2]:IsEnabled(), "Copy To did not offer the scoped NPC style setting")
        for index, check in ipairs(popup._checks) do
            if check:IsEnabled() then
                check:SetChecked(index == 9)
                check:Click()
            end
        end
        popup._runBtn:Click()
        assert(not popup:IsShown() and config.neutralRangeAlpha == 63 and config.neutralContextEnabled == saved.neutralContextEnabled,
            "Copy Selected did not restrict the write to the chosen destination and category")
        for key, value in pairs(saved) do config[key] = value end
    end
    local hit = ColorHit("enemyTargetColor")
    assert(hit, "color search missed the part's ::: colors")
    -- The whole nameplate's pinned list switch turns Enemy styling on or off, not Neutral's.
    assert(not records["msufsuite.nameplates.plateEnemies"] and not records["msufsuite.nameplates.enabled"],
        "a removed nameplate toggle is still searchable")
    local enemySkin, neutralSkin = P.Get("nameplates", "enemySkinEnabled"), P.Get("nameplates", "neutralSkinEnabled")
    assert(P.NameplatesNav.SelectPart("plate", { kind = "enemy" }))
    mw:RunTimers(1000)
    assert(PartSwitch("plate"):IsVisible(), "the whole nameplate has no switch")
    PartSwitch("plate"):Click()
    assert(P.Get("nameplates", "enemySkinEnabled") == not enemySkin
        and P.Get("nameplates", "neutralSkinEnabled") == neutralSkin, "the Enemy switch changed a different type")
    assert(P.Set("nameplates", "enemySkinEnabled", enemySkin))
    -- The resource bar part's switch reads the saved value whenever it shows and writes it.
    local previous = P.Get("nameplates", "enemyPowerEnabled")
    assert(P.Set("nameplates", "enemyPowerEnabled", not previous))
    assert(P.NameplatesNav.SelectPart("enemyPower", { kind = "enemy" }))
    mw:RunTimers(1000)
    assert(PartSwitch("enemyPower").on == not previous, "Resource Bar switch displayed a stale checked state")
    PartSwitch("enemyPower"):Click()
    mw:RunTimers(1000)
    assert(P.Get("nameplates", "enemyPowerEnabled") == previous and PartSwitch("enemyPower").on == previous,
        "the Resource Bar switch did not change its setting")

    local function Row(key) return assert(P.RuleRow("suite_nameplates", "nameplates", P.catalog.nameplates.rules[key])) end
    local savedAura = {}
    for _, key in ipairs({ "auraEnemyCustom1Visible", "auraEnemyBuffScale",
        "enemyNpcAuraMode", "enemyNpcBuffs", "enemyNpcDebuffs", "enemyNpcControl",
        "enemyPlayerAuraMode", "enemyPlayerBuffs", "enemyPlayerDebuffs", "enemyPlayerControl" }) do savedAura[key] = config[key] end
    assert(P.SetMany("nameplates", { auraEnemyCustom1Visible = true, enemyNpcAuraMode = 1 }))
    local debuffs, control = Row("enemyNpcDebuffs").get(), Row("enemyNpcControl").get()
    Row("enemyPlayerBuffs").set(false)
    assert(preview.enemyPlayer, "editing the enemy player did not select its sample in the common preview")
    Row("enemyNpcBuffs").set(false)
    assert(not preview.enemyPlayer, "editing the enemy NPC did not select its sample in the common preview")
    assert(config.enemyNpcAuraMode == 2 and config.enemyNpcBuffs == false
        and config.enemyNpcDebuffs == debuffs and config.enemyNpcControl == control
        and not config.auraEnemyBuffUseLayout, "Buffs switch modified another row or opted into a new layout")
    local sizeRule = P.catalog.nameplates.rules.auraEnemyBuffScale
    assert(P.RuleEnabled("nameplates", sizeRule), "native size required a replacement layout")
    Row("auraEnemyBuffScale").set(135)
    Row("auraEnemyCustom1Visible").set(false)
    assert(config.auraEnemyBuffScale == 135 and not config.auraEnemyCustom1Visible,
        "custom tracked rows changed the Buffs layout")
    assert(P.SetMany("nameplates", savedAura))

    -- Neutral's resource text: its own part, shown in the shared preview, dragged there (no slider),
    -- found by its offset search, selected by a click on Neutral only.
    local oldText = config.neutralExtraTextResource
    assert(P.Set("nameplates", "neutralExtraTextResource", true))
    local paintExtra, label
    paintExtra = P.NameplatesPreviewDecor.ExtraText
    P.NameplatesPreviewDecor.ExtraText = function(editor, sample, metrics)
        paintExtra(editor, sample, metrics)
        if editor.scope == "neutral" and sample.prefix == "enemy" then
            local text = sample.extraText and sample.extraText[8]
            label = text and text.label
        end
    end
    assert(P.NameplatesWorkspace.Open("neutral"))
    preview:Paint()
    assert(label and label:IsVisible() and label:GetText() == "70 / 100", "Neutral's extra text is missing from the shared preview")
    local handle = assert(SelectShown("ExtraTextResource", "neutral"), "selecting the part did not select resource text")
    assert(label:IsVisible() and handle.keyX == "neutralExtraTextResourceX" and handle.keyY == "neutralExtraTextResourceY")
    -- Its offset's search record (the part's section; the editor has no status_offset sections).
    local offset = assert(records["msufsuite.nameplates.neutralExtraTextResourceY"])
    assert(not previewOffsets.neutralExtraTextResourceY and offset.exactTarget.sectionId
        == Registry.SectionId(Registry.PartOf("neutralExtraTextResourceY")))
    assert(M.SelectPage("home"))
    local opened, focused, exact = (M.Search._RoutingAPI or api).OpenSearchTarget(offset.key, offset.label,
        offset.anchorFallback or offset.label, offset.anchor, offset.route, offset.exactTarget)
    mw:RunTimers(1000)
    assert(opened and focused and exact and preview.body._selectedHandle == handle, "resource text search missed its preview handle")
    local x, y = config[handle.keyX], config[handle.keyY]
    assert(preview.kit:Nudge(3, -2))
    assert(config[handle.keyX] == x + 3 and config[handle.keyY] == y - 2, "preview did not move Neutral resource text")
    assert(P.SetMany("nameplates", { [handle.keyX] = x, [handle.keyY] = y }))
    handle:Click("RightButton")
    assert(P.NameplatesWorkspace.Kind() == "neutral" and select(2, P.NameplatesNav.Current()) == "ExtraTextResource",
        "preview settings changed the selected plate type")
    assert(P.NameplatesWorkspace.Open("enemy"))
    mw:RunTimers(1000)
    assert(not label:IsVisible(), "Neutral's extra text leaked into Enemy")
    for _, key in ipairs({ "enemyRaidIconOffsetX", "enemyStatusDNDOffsetY", "neutralExtraTextResourceX", "enemySoftTargetOffsetX",
        "enemyClassificationOffsetY", "enemyFocusMarkerX", "enemyIdentityIconX" }) do
        assert(not EditorWidget(key), "the editor still built a position slider for " .. key)
        local section, _, exactSetting = P.NameplateSearchTarget(P.catalog.nameplates.rules[key])
        assert(section == Registry.SectionId(Registry.PartOf(key)) and exactSetting == false,
            "the position search of " .. key .. " does not land on its part")
    end
    P.NameplatesPreviewDecor.ExtraText = paintExtra
    assert(P.Set("nameplates", "neutralExtraTextResource", oldText))

    -- A part's Reset (inspector header) stays within that part on that plate type.
    local function ResetPart(part, kind)
        assert(P.NameplatesNav.SelectPart(part, { kind = kind }))
        mw:RunTimers(1000)
        assert(Inspector().statusReset:IsVisible(), "the " .. part .. " part offers no reset")
        local confirm, accept = P.Confirm
        P.Confirm = function(key, _, callback)
            assert(key == "editor-reset-part")
            accept = callback
        end
        Inspector().statusReset:Click()
        P.Confirm = confirm
        assert(accept, "missing reset confirmation")()
        mw:RunTimers(1000)
    end
    local oldColor, newColor = config.enemyBorderColor, "17b7cd"
    local oldPattern, oldAlpha = config.neutralTargetPatternAlpha, config.enemyTargetPatternAlpha
    assert(P.SetMany("nameplates", { enemyBorderColor = newColor, neutralTargetPatternAlpha = 73, enemyTargetPatternAlpha = 61 }))
    ResetPart("targetBorder", "neutral")
    assert(config.neutralTargetPatternAlpha ~= 73, "the Neutral target border did not reset its highlight pattern")
    assert(config.enemyBorderColor == newColor and config.enemyTargetPatternAlpha == 61,
        "the Neutral target border reset an Enemy setting")
    assert(P.SetMany("nameplates", { enemyBorderColor = oldColor, neutralTargetPatternAlpha = oldPattern, enemyTargetPatternAlpha = oldAlpha }))
    local savedOffsets = {}
    local offsets = { enemyHealthTextOffsetX = 12, enemyHealthOffsetX = 27, enemyCastIconOffsetX = 33,
        friendlyCastIconOffsetX = 41, enemyBuffsOffsetX = 51, enemyCastEnabled = 2,
        friendlyNamesOnly = 4, enemyCastSpellIcon = true,
        enemyInterruptFeedbackEnabled = true, enemyInterruptFeedbackDuration = 3 }
    for key in pairs(offsets) do savedOffsets[key] = config[key] end
    assert(P.SetMany("nameplates", offsets))
    -- Offsets belong to the preview's Reset position button, separate from the inspector's settings.
    local function ResetPosition(part, kind)
        local handle = assert(SelectShown(part, kind), "preview has no selected handle for " .. part)
        assert(handle.keyX, "the selected handle has no horizontal offset")
        preview:ResetHandle(handle)
        mw:RunTimers(1000)
    end
    ResetPosition("healthText", "enemy")
    assert(config.enemyHealthTextOffsetX ~= 12 and config.enemyHealthOffsetX == 27
        and config.enemyCastIconOffsetX == 33 and config.enemyBuffsOffsetX == 51, "HP text reset changed another part")
    ResetPosition("castIcon", "friendly")
    assert(config.friendlyCastIconOffsetX ~= 41 and config.enemyCastIconOffsetX == 33
        and config.enemyCastEnabled == 2 and config.enemyInterruptFeedbackEnabled and config.enemyInterruptFeedbackDuration == 3,
        "Friendly cast icon reset changed shared settings or the Enemy icon")
    assert(P.SetMany("nameplates", savedOffsets))

    -- Neutral's own dimensions: the preview's size field edits Neutral, not Enemy.
    local previousSize = config.neutralHealthWidthDelta
    local parentSize = config.enemyHealthWidthDelta
    assert(P.SetMany("nameplates", { neutralHealthWidthDelta = 19 }))
    assert(P.NameplatesWorkspace.Open("neutral"))
    local health = assert(SelectShown("health", "neutral"))
    assert(P.NameplatesSize.Keys(health) == "neutralHealthWidthDelta", "Neutral preview selected Enemy dimensions")
    local plus = preview.sizeBar.visibleFields[1].plus
    plus:GetScript("OnClick")(plus, "LeftButton")
    assert(config.neutralHealthWidthDelta == 20 and config.enemyHealthWidthDelta == parentSize,
        "Neutral preview edited the Enemy plate size")
    assert(P.SetMany("nameplates", { neutralHealthWidthDelta = previousSize }))
    assert(P.NameplatesWorkspace.Open("enemy"))
end

-- A click on a text handle (left or right) selects its part in the inspector (owner rule 2); its size
-- is edited in the preview (owner rule 3), so the part has no size row. (The preview layer squares
-- whose right-click opened the visibility setting are gone: pattern v2, the parts list's switch.)
do
    assert(P.NameplatesWorkspace.Open("friendly"))
    preview:ShowSample("friendly")
    preview:Edit("cast")
    for _, case in ipairs({ { "CastText", "castText", "friendlyCastSize" }, { "CastTime", "castTime", "friendlyCastTimeSize" } }) do
        local element, part, key = unpack(case)
        local handle = assert(preview.kit.entries["friendly." .. element]).region
        for _, button in ipairs({ "RightButton", "LeftButton" }) do
            assert(P.NameplatesNav.SelectPart("health", { kind = "friendly" }))
            handle:GetScript("OnClick")(handle, button)
            mw:RunTimers(1000)
            local kind, partKey = P.NameplatesNav.Current()
            assert(kind == "friendly" and partKey == part, "friendly " .. element .. " did not select its part on " .. button)
            assert(not EditorWidget(key) and Registry.PreviewEdited(Registry.Setting(key)), key .. " still has a size row")
        end
    end
end

-- Every position is moved in the preview (no X/Y control): the editor's geometry focus selects the
-- element whose X/Y it is, the arrow keys move it, and it saves both coordinates.
do
    local config = P.S.Config("nameplates")
    assert(P.NameplatesWorkspace.Open("enemy"))
    preview:ShowSample("enemy")
    for _, key in ipairs({ "enemyNameOffsetX", "enemyHealthTextOffsetY", "enemyPowerOffsetX", "enemyAuraTimeY" }) do
        local rule = assert(P.catalog.nameplates.rules[key])
        assert(not P.RuleRow("suite_nameplates", "nameplates", rule), key .. " can still build a position control")
    end
    local shown = {}
    for _, key in ipairs({ "enemyCastSpellIcon", "enemyCastSpellName", "enemyCastSpellTarget", "enemyCastTimeEnabled",
        "enemyPowerEnabled", "enemyPowerTextVisible", "enemyTargetMarker" }) do shown[key] = config[key] end
    local display, cast = config.enemyCastDisplay, config.enemyCastEnabled
    for key in pairs(shown) do config[key] = true end
    assert(P.SetMany("nameplates", { enemyCastDisplay = 2, enemyCastEnabled = 2 }))
    local function Move(x, y)
        local beforeX, beforeY = config[x], config[y]
        assert(P.NameplatesNav.Reveal(x, { kind = "enemy" }), x .. " has no part")
        mw:RunTimers(1000)
        local selected = assert(preview.body._selectedHandle, x .. " has no preview handle")
        assert(selected.keyX == x and selected.keyY == y, x .. " selected the wrong coordinates")
        assert(preview.kit:Nudge(1, 1), x .. " cannot move in the preview")
        assert(config[x] == beforeX + 1 and config[y] == beforeY + 1, x .. " did not save the position")
        assert(P.SetMany("nameplates", { [x] = beforeX, [y] = beforeY }))
        assert(not EditorWidget(x) and not EditorWidget(y), x .. " still has position controls")
    end
    for _, element in ipairs({ "Cast", "CastIcon", "CastText", "CastTime", "CastTarget", "CastShield" }) do
        local prefix = "enemy" .. element .. "Offset"
        Move(prefix .. "X", prefix .. "Y")
    end
    Move("enemyNameOffsetX", "enemyNameOffsetY")
    Move("enemyHealthTextOffsetX", "enemyHealthTextOffsetY")
    Move("enemyPowerTextOffsetX", "enemyPowerTextOffsetY")
    Move("enemyTargetOffsetX", "enemyTargetOffsetY")
    Move("enemyTargetMirrorOffsetX", "enemyTargetMirrorOffsetY")
    Move("auraEnemyCustom1TimeX", "auraEnemyCustom1TimeY")
    Move("enemyAuraTimeX", "enemyAuraTimeY")
    Move("auraEnemyCustom1StackX", "auraEnemyCustom1StackY")
    Move("enemyAuraStackX", "enemyAuraStackY")
    for key, value in pairs(shown) do config[key] = value end
    assert(P.SetMany("nameplates", { enemyCastDisplay = display, enemyCastEnabled = cast }))
end

-- A text handle's click selects its part; the size is the preview's size field (owner rule 3).
do
    preview:ShowSample("enemy")
    for _, case in ipairs({ { "Name", "name", "enemyNameSize" }, { "HealthText", "healthText", "enemyHealthTextSize" } }) do
        local element, part, key = unpack(case)
        local handle = assert(preview.kit.entries["enemy." .. element]).region
        handle:GetScript("OnClick")(handle, "LeftButton")
        mw:RunTimers(1000)
        assert(select(2, P.NameplatesNav.Current()) == part and preview.body._selectedHandle == handle,
            "text click did not select " .. part)
        assert(not EditorWidget(key) and Registry.PreviewEdited(Registry.Setting(key)), "text preview does not size " .. key)
    end
end

-- MSUF's outline gear: one per inspector (its header, left of the :::), on the part's outline focus;
-- no settings row carries a gear of its own. Search hits land on the part that shows it.
do
    local popup
    local CreatePopup = M.CreateMenuPopupPanel
    M.CreateMenuPopupPanel = function(...)
        popup = CreatePopup(...)
        return popup
    end
    local function ShownInspector()
        for _, mod in pairs(P.EditorRegistry.Modules()) do
            local ui = mod.page == M.activeKey and mod.nav and mod.nav.ui
            if ui and ui.inspector and ui.inspector:IsVisible() then return ui.inspector end
        end
    end
    -- MSUF's overview popup is built once (the first gear click) and reused.
    local overview
    local function Gear(id, what)
        local inspector = assert(ShownInspector(), "no inspector shows for " .. what)
        local slot = inspector.chips.outline
        assert(slot and slot:IsVisible() and slot.gear:IsVisible(), "missing outline gear for " .. what)
        slot.gear:Click()
        overview = overview or popup
        assert(overview:IsShown() and overview.select:GetValue() == id, "wrong outline selected for " .. what)
        slot.gear:Click()
    end
    for _, scope in ipairs({ "enemy", "friendly", "neutral", "friendlyNpc" }) do
        assert(P.NameplatesNav.SelectPart("border", { kind = scope }))
        mw:RunTimers(1000)
        local inspector = P.NameplatesNav.ui.inspector
        local id = assert(inspector.chipOutline, "the border part has no outline focus on " .. scope)
        Gear(id, scope .. " border")
        for _, widget in ipairs(M.cache.suite_nameplates.searchWidgets or {}) do
            assert(not widget._msuf2OutlineGear, "a settings row carries its own outline gear on " .. scope)
        end
    end
    local outlineRecords = {}
    for _, record in pairs(Ready()) do
        local setting = record.exactTarget and record.exactTarget.settingKey
        if setting then outlineRecords[setting] = record end
    end
    local function CheckSetting(setting, id)
        local record = assert(outlineRecords[setting], "the border setting has no search route: " .. setting)
        local routed, revealed, exact = (M.Search._RoutingAPI or api).OpenSearchTarget(record.key,
            record.label, record.label, record.anchor, record.route, record.exactTarget)
        mw:RunTimers(1000)
        assert(routed and revealed and exact, "the border setting did not open: " .. setting)
        Gear(id, setting)
    end
    for _, setting in ipairs({ "msufsuite.nameplates.enemyOutlineMode", "msufsuite.nameplates.friendlyOuterFrameSize" }) do
        local record = assert(outlineRecords[setting], "the border setting has no search route: " .. setting)
        local routed, revealed, exact = (M.Search._RoutingAPI or api).OpenSearchTarget(record.key,
            record.label, record.label, record.anchor, record.route, record.exactTarget)
        mw:RunTimers(1000)
        -- The outline row is one control for every plate type: the hit keeps the plate type shown.
        local key = setting:match("^msufsuite%.nameplates%.(.+)$")
        assert(routed and revealed and exact and M.activeKey == "suite_nameplates"
            and select(2, P.NameplatesNav.Current()) == Registry.PartOf(key).key, "the border setting did not open its part: " .. setting)
    end
    CheckSetting("msufsuite.minimap.borderSize", "suite.minimap.borderSize")
    CheckSetting("msufsuite.chat.borderSize", "suite.chat.borderSize")
    local keys = Suite.CDM.KEYS
    local rule = P.catalog.cooldownManager.rules[keys.ess.border]
    local slot = "uti"
    local row = P.RuleRow("suite_cooldownManager", "cooldownManager", rule, function() return keys[slot].border end)
    assert(row.outlineFocus() == "suite.cooldownManager." .. keys.uti.border)
    slot = "ext"
    assert(row.outlineFocus() == "suite.cooldownManager." .. keys.ext.border)
    assert(P.NameplatesWorkspace.Open("enemy"))
    M.CreateMenuPopupPanel = CreatePopup
end

do
    -- Frame outline and highlight settings land on their parts in the Nameplates editor; the Bars
    -- scope keeps no Frame Outline section of its own.
    for _, key in ipairs({ "enemyOutlineMode", "enemyHighlightFocus", "enemyHighlightPriority" }) do
        local record = assert(records["msufsuite.nameplates." .. key], key .. " has no cold search route")
        assert(M.SelectPage("home"))
        local selected, anchored, exact = (M.Search._RoutingAPI or api).OpenSearchTarget(record.key,
            record.label, record.label, record.anchor, record.route, record.exactTarget)
        mw:RunTimers(1000)
        assert(selected and anchored and exact and M.activeKey == "suite_nameplates"
            and select(2, P.NameplatesNav.Current()) == Registry.PartOf(key).key, "search did not reveal " .. key .. " in its part")
    end
    assert(not records["msufsuite.nameplates.hideHealthBarBorders"], "the replaced border switch remained searchable")
    assert(not records["msufsuite.nameplates.enemyBorderEnabled"], "the replaced border toggle remained searchable")
    local rule = P.catalog.nameplates.rules.enemyOutlineMode
    local row = P.RuleRow("opt_bars", "nameplates", rule)
    local shared = Suite.HostBridge.SharedNameplateBars()
    assert(row.get() == shared.enemyOutlineMode and P.RuleEnabled("nameplates", rule),
        "the outline dropdown must show Shared until it is edited")
    local look = P.Get("nameplates", "enemyLook")
    row.set(4)
    assert(row.get() == 4 and P.Get("nameplates", "enemyBarsOverride") and P.Get("nameplates", "enemyLook") == look,
        "Off did not override Shared or changed the selected look")
    assert(M.SelectPage("suite_nameplates"))
    preview:ShowSample("enemy")
    preview:Paint()
    assert(Suite.NameplateStyle.OutlineOff(P.NameplatesPreviewState.Bars(preview, "enemy"), "enemy"), "Off did not reach the preview")
    -- Only the legacy Bars scope owns a section cache and a reset provider.
    -- Core 8 hosts the shape presets and routes outline controls to Nameplates.
    local textures = P.NameplateBarTextures
    if M.RegisterSlantedPresetTarget then
        assert(not textures.Specs.outline.registered, "the editor left Frame Outline registered on Bars")
    else
        assert(M.SelectPage("opt_bars"))
        assert(not M.cache.opt_bars.sections.suite_nameplate_outline, "the Bars scope still builds Frame Outline")
    end
    P.RuleRow("opt_bars", "nameplates", P.catalog.nameplates.rules.enemyBarsOverride).set(false)
    local before = P.Get("nameplates", "hideHealthBarBorders")
    local Shared = Suite.HostBridge.SharedNameplateBars
    Suite.HostBridge.SharedNameplateBars = function()
        local inherited = Shared()
        inherited.hideHealthBarBorders = true
        return inherited
    end
    assert(not P.Get("nameplates", "enemyBarsOverride") and before == false)
    row.set(3)
    preview:Paint()
    assert(not Suite.NameplateStyle.OutlineOff(P.NameplatesPreviewState.Bars(preview, "enemy"), "enemy")
        and P.NameplatesPreviewState.Bars(preview, "enemy").enemyOutlineMode == 3 and Suite.NameplateStyle.OutlineOff(P.NameplatesPreviewState.Bars(preview, "friendly"), "friendly"),
        "Custom outline did not override inherited Hide all borders")
    Suite.HostBridge.SharedNameplateBars = Shared
    local override = P.RuleRow("opt_bars", "nameplates", P.catalog.nameplates.rules.enemyBarsOverride)
    override.set(false)
    assert(P.Set("nameplates", "hideHealthBarBorders", true))
    assert(P.Get("nameplates", "enemyBarsOverrideSaved") and not P.Get("nameplates", "enemyBarsOverride")
        and not Shared().hideHealthBarBorders, "fixture did not retain a dormant Suite outline override")
    row.set(3)
    preview:Paint()
    assert(not Suite.NameplateStyle.OutlineOff(P.NameplatesPreviewState.Bars(preview, "enemy"), "enemy"),
        "Custom outline reactivated a hidden saved Suite outline when leaving Shared")
    override.set(false)
    assert(P.Set("nameplates", "hideHealthBarBorders", true))
    if M.RegisterSlantedPresetTarget then
        local confirm, accept = P.Confirm
        P.Confirm = function(key, _, callback)
            assert(key == "nameplate-bars-reset")
            accept = callback
        end
        assert(textures.ConfirmReset("bars"))
        P.Confirm = confirm
        assert(accept, "the Nameplates editor lost its bar reset confirmation")()
        mw:RunTimers(1000)
    else
        local scope = assert(M.BarsScopeResetProvider("opt_bars"), "the Nameplates scope lost its reset")
        assert(scope.reset())
    end
    assert(P.Get("nameplates", "hideHealthBarBorders") == false, "the reset left the saved outline on")
    assert(P.Set("nameplates", "hideHealthBarBorders", before))
    assert(M.SelectPage("suite_nameplates"))
    local configured = P.Get("nameplates", "enemyHighlightFocus")
    P.PreviewNameplateHighlight("aggro")
    assert(preview.layerContext == "highlight" and preview.highlightSample == "aggro" and preview:LayerOn("highlightBorders")
        and P.Get("nameplates", "enemyHighlightFocus") == configured, "highlight preview changed live settings")
    -- The parts list (Menu/ElementList.lua): a row click selects the part and draws its highlight
    -- sample; a right-click lands on the part's settings (the preview squares are gone: pattern v2).
    preview:Edit("anchor")
    local function Row(key)
        for _, row in ipairs(preview.elementPanel.rows) do
            if row.def.key == key then return row end
        end
        error("missing parts list row " .. key)
    end
    local highlightSettings = { "enemyHighlightTarget", "enemyHighlightFocus", "enemyHighlightMouseover", "enemyHighlightAggro", "enemyHighlightAggroOverride" }
    local savedHighlights, enabledHighlights = {}, {}
    for _, setting in ipairs(highlightSettings) do
        savedHighlights[setting] = P.Get("nameplates", setting)
        enabledHighlights[setting] = true
    end
    assert(P.SetMany("nameplates", enabledHighlights))
    local style = P.Suite.NameplateStyle
    local paintBorder = style.PaintBorder
    local health = assert(preview.kit.entries["enemy.Health"]).region
    local shown
    style.PaintBorder = function(border, owner, size, color)
        if owner == health and size ~= 0 then shown = color end
        return paintBorder(border, owner, size, color)
    end
    for key, sample in pairs({ aggroBorder = "aggro", targetBorder = "target", focusBorder = "focus", mouseoverBorder = "mouseover" }) do
        shown = nil
        Row(key):Click("LeftButton")
        mw:RunTimers(1000)
        assert(select(2, P.NameplatesNav.Current()) == key and P.NameplatesPreviewState.Get(preview, sample),
            "parts list row did not select its highlight sample: " .. key)
        assert(shown == style.CompileHighlights(P.NameplatesPreviewState.Bars(preview, "enemy"), sample)[sample],
            "parts list row did not draw the selected highlight: " .. key)
    end
    style.PaintBorder = paintBorder
    assert(P.SetMany("nameplates", savedHighlights))
    Row("focusBorder"):Click("RightButton")
    mw:RunTimers(1000)
    assert(M.activeKey == "suite_nameplates" and select(2, P.NameplatesNav.Current()) == "focusBorder",
        "the row's right-click did not open the part's settings")
    assert(P.Get("nameplates", "enemyHighlightFocus") == configured, "the parts list wrote to the profile")
    -- An element another setting keeps off: its right-click lands on that setting and writes nothing.
    local showCast = P.Get("nameplates", "enemyCastEnabled")
    assert(P.Set("nameplates", "enemyCastEnabled", 3))
    mw:RunTimers(1000)
    Row("castIcon"):Click("RightButton")
    mw:RunTimers(1000)
    assert(P.Get("nameplates", "enemyCastEnabled") == 3, "the right-click wrote the castbar switch")
    -- A disabled child links to the owning switch without altering it.
    EditorGap(select(2, P.NameplatesNav.Current()) == Registry.PartOf("enemyCastEnabled").key,
        "disabled cast icon did not open its castbar enable setting")
    assert(P.Set("nameplates", "enemyCastEnabled", showCast))
    P.NameplatesWorkspace.Open("friendly")
    mw:RunTimers(1000)
    assert(not Row("aggroBorder"):IsShown() and Row("focusBorder"):IsShown(),
        "friendly preview offered the Enemy-only Aggro border")
    P.NameplatesWorkspace.Open("enemy")
end
-- Direct preview handles retain the legacy enemy aliases.
-- (They select the editor's parts: the whole nameplate's Look, the raid marker.)
assert(P.NameplatesWorkspace.Open('enemy'))
P.SelectNameplatesEnemyTab('appearance')
assert(select(2, P.NameplatesNav.Current()) == 'plate', 'legacy appearance did not select frame settings')
P.SelectNameplatesEnemyTab('elements')
local _, aliasPart, aliasTab = P.NameplatesNav.Current()
assert(aliasPart == 'raidIcon' and aliasTab == 'all', 'legacy elements did not select the raid marker')
for key,value in pairs(saved) do assert(P.Get('nameplates',key)==value,'navigation changed setting '..key) end
-- A rebuilt page builds its rows again (the row identity check starts over).
assert(M.SelectPage('home'))
M.InvalidatePage('suite_nameplates')
hitRows = {}
Open({'enemyBackdropEnabled'})

-- Clicking a movable sample can reveal a settings section on the same page.
-- Reflow must preserve the selected handle and the X/Y edit that owns focus.
do
    local preference = M.ShouldExpandFixedPreview and M.ShouldExpandFixedPreview()
    assert(preview.compact or preference, "Suite Nameplates ignored the compact default")
    if not preview.compact then preview.expander:Close("TEST_COMPACT") end
    assert(M.SelectPage("uf_player"))
    mw:RunTimers(1000)
    if not host:match("7%.0$") then
        assert(not M._msuf2ActiveFixedPreviewExpander, "Suite's default expansion carried over to MSUF 6.5")
    end
    assert(M.SelectPage("suite_nameplates"))
    mw:RunTimers(1000)
    assert(preview.compact or preference, "Suite Nameplates ignored the compact default on return")
    preview:ShowSample("enemy")
    preview:Edit("status")
    assert(not preview.compact, "Edit in preview did not open the shared editor")
    local arrow = assert(preview.kit.entries["enemy.target"]).region
    local bar = preview.selection
    -- Owner rule 2: no Open settings; Reset moved from the bar into the selected part's tools.
    assert(not bar.openButton:IsShown() and bar.noOpen, "Nameplates still shows Open settings")
    assert(not bar.resetButton or not bar.resetButton:IsShown(), "Nameplates shows a second position reset")
    local toolbarHeight = bar:GetHeight()
    assert(arrow:IsVisible() and bar:IsVisible(), "fixture target arrow or X/Y toolbar is hidden")
    arrow:GetScript("OnMouseDown")(arrow, "LeftButton")
    arrow:GetScript("OnMouseUp")(arrow, "LeftButton")
    arrow:GetScript("OnClick")(arrow, "LeftButton")
    mw:RunTimers(1000)
    assert(preview.selectedTools.reset:IsShown(), "the selected part's tools lack Reset")
    assert((not bar.resetButton or not bar.resetButton:IsShown()) and bar:GetHeight() == toolbarHeight,
        "selecting an element brought back the second reset or shifted the toolbar")
    assert(preview.body._selectedHandle == arrow and bar.editX:IsEnabled() and bar.editY:IsEnabled(),
        "same-page settings navigation dropped the preview selection and disabled X/Y")
    local x, y = P.Get("nameplates", arrow.keyX), P.Get("nameplates", arrow.keyY)
    bar.editX:GetScript("OnEditFocusGained")(bar.editX)
    bar.editX:SetText(tostring(x + 9))
    local headers = assert(M.cache.suite_nameplates.pageHeaders)
    for _, record in ipairs(headers) do
        if record.previewExpander then record.previewExpander:Relayout("XY_EDIT_TEST") end
    end
    assert(bar.editX:GetText() == tostring(x + 9), "same-mode layout overwrote a pending X edit")
    bar.editX:GetScript("OnEnterPressed")(bar.editX)
    assert(P.Get("nameplates", arrow.keyX) == x + 9 and P.Get("nameplates", arrow.keyY) == y,
        "X field did not update only the selected arrow X")
    bar.editY:GetScript("OnEditFocusGained")(bar.editY)
    bar.editY:SetText(tostring(y - 6))
    bar.editY:GetScript("OnEditFocusLost")(bar.editY)
    assert(P.Get("nameplates", arrow.keyX) == x + 9 and P.Get("nameplates", arrow.keyY) == y - 6,
        "Y field did not update only the selected arrow Y")
    assert(preview.body._selectedHandle == arrow, "committing the X/Y fields dropped the selection")
    assert(M.SelectPage("home"))
    assert(not preview.body._selectedHandle, "leaving the page retained its preview selection")
    assert(M.SelectPage("suite_nameplates"))
    mw:RunTimers(1000)
end

-- The preview Font field must edit the size that the shared renderer reads.
do
    local text = P.Suite.NameplateText
    local config, general = P.S.Config("nameplates"), M.EnsureDB().general
    local previous = general.fontSize
    general.fontSize = 17
    local oldLook, oldFriendlyLook, oldSize = config.enemyLook, config.friendlyLook, config.enemyCastSizeOverride
    assert(P.SetMany("nameplates", { enemyLook = 3, friendlyLook = 3, enemyCastSizeOverride = 0 }))
    local function View(kind) return P.NameplatesPreviewState.View(kind) end
    if text.Shared(View("enemy")) then
        preview:ShowSample("enemy")
        local spell = assert(preview.kit.entries["enemy.CastText"]).region
        assert(spell:IsVisible(), "fixture spell name is hidden")
        local paint, drawn = P.StylePreviewFont
        P.StylePreviewFont = function(region, font, size, ...)
            if region:GetParent() == spell then drawn = size end
            return paint(region, font, size, ...)
        end
        local legacy = config.enemyCastSize
        preview:Select(spell)
        local field = preview.sizeBar.visibleFields[1].box
        assert(field:GetText() == P.Tr("Auto") and text.FontStyle(View("enemy"), "enemyCast", text.Shared(View("enemy"))).size == 17,
            "automatic spell font size did not follow shared typography")
        field:SetFocus()
        MenuWorld.FireScript(field, "OnEditFocusGained")
        assert(tonumber(field:GetText()) == 17, "focused automatic size did not expose the drawn font size")
        field:SetText("21")
        MenuWorld.FireScript(field, "OnEditFocusLost")
        assert(drawn == 21 and field:GetText() == "21", "Font edit did not repaint the selected spell name")
        local shared = text.Shared(View("enemy"))
        assert(text.FontStyle(View("enemy"), "enemyCast", shared).size == 21 and config.enemyCastSize == legacy,
            "preview font size failed to reach runtime or overwrote the legacy setting")
        assert(text.FontStyle(View("friendly"), "friendlyCast", text.Shared(View("friendly"))).size == 17 and general.fontSize == 17,
            "enemy cast text size changed the shared or friendly size")
        field:ClearFocus()
        mw:RunTimers(1000)
        preview:Paint()
        preview.sizeBar:PaintFields()
        local reset = preview.sizeBar.visibleFields[1].resetButton
        assert(reset:IsShown(), "edited font size did not expose its reset")
        reset:Click("LeftButton")
        mw:RunTimers(1000)
        preview:Paint()
        preview.sizeBar:PaintFields()
        assert(config.enemyCastSizeOverride == 0 and drawn == 17 and field:GetText() == P.Tr("Auto"),
            ("font reset left override %s, renderer %s, and field %s"):format(tostring(config.enemyCastSizeOverride), tostring(drawn), field:GetText()))
        P.StylePreviewFont = paint
    end
    assert(P.SetMany("nameplates", { enemyLook = oldLook, friendlyLook = oldFriendlyLook, enemyCastSizeOverride = oldSize }))
    general.fontSize = previous
end

-- The parts list row of a part (pattern v2: rows, no preview layer squares).
local function PartRow(key)
    for _, row in ipairs(preview.elementPanel.rows) do
        if row.def.key == key then return row end
    end
    error("missing parts list row: " .. key)
end

do
    local config = P.S.Config("nameplates")
    local changes = { enemyLook = 4, neutralLook = 4, friendlyLook = 4, enabled = true, enemy = true, friendly = true,
        neutralSkinEnabled = true, neutralPlateNameOnly = true, neutralNameOnlyMode = 1, enemyCastEnabled = 2 }
    local previous = {}
    for key in pairs(changes) do previous[key] = config[key] end
    assert(P.SetMany("nameplates", changes))
    for _, scope in ipairs({ "enemy", "friendly", "neutral" }) do
        assert(P.NameplatesWorkspace.Open(scope))
        if scope == "neutral" then assert(P.Set("nameplates", "enemyCastEnabled", 3)) end
        preview:Edit("anchor", "Health")
        mw:RunTimers(1000)
        assert(not PartRow("castShield"):IsShown(), "the shield has a redundant parts-list row")
        preview:Edit("cast", "CastShield")
        mw:RunTimers(1000)
        local shield = preview.body._selectedHandle
        assert(M.activeKey == "suite_nameplates" and preview.scope == scope and shield and shield:IsVisible()
            and shield.keyX == scope .. "CastShieldOffsetX",
            "the shield preview did not expose its position controls in " .. scope)
        shield:GetScript("OnClick")(shield, "RightButton")
        mw:RunTimers(1000)
        assert(preview.body._selectedHandle == shield and preview.castSample == "CastShield"
            and select(2, P.NameplatesNav.Current()) == "cast",
            "the shield did not keep its position editable in the Castbar inspector for " .. scope)
    end
    assert(P.SetMany("nameplates", previous))
    assert(P.NameplatesWorkspace.Open("enemy"))
end

-- Manual cast width and time size use the same settings in the menu and preview.
do
    local config = P.S.Config("nameplates")
    local changes = { enemyLook = 4, enemy = true, enemyCastEnabled = 2, enemyCastWidthMode = 3,
        enemyCastManualWidth = 191, enemyCastTimeEnabled = true, enemyCastTimeSize = 19 }
    local previous = {}
    for key in pairs(changes) do previous[key] = config[key] end
    assert(P.SetMany("nameplates", changes))
    preview:ShowSample("enemy")
    preview:Edit("cast", "CastTime")
    local bar = assert(preview.kit.entries["enemy.Cast"]).region
    local time = assert(preview.kit.entries["enemy.CastTime"]).region
    assert(bar:GetWidth() == 191 and P.NameplatesSize.Keys(bar) == "enemyCastManualWidth")
    assert(time:IsVisible() and P.NameplatesSize.Keys(time) == "enemyCastTimeSize" and time:GetHeight() == 19)
    -- (The preview-only hide chips are gone: pattern v2, the row's switch is what the preview shows.)
    assert(P.SetMany("nameplates", previous))
end

-- The resource card switches fill modes and edits detached dimensions in the shared preview.
do
    local config = P.S.Config("nameplates")
    local changes = { enemyLook = 4, enemy = true, enemyPowerEnabled = true, enemyPowerDetached = true,
        enemyPowerDetachedWidth = 120, enemyPowerDetachedHeight = 8 }
    local previous = { enemyPowerSmooth = config.enemyPowerSmooth, enemyPowerChunked = config.enemyPowerChunked }
    for key in pairs(changes) do previous[key] = config[key] end
    assert(P.SetMany("nameplates", changes))
    local rules = P.catalog.nameplates.rules
    local chunk = P.RuleRow("suite_nameplates", "nameplates", rules.enemyPowerChunked)
    local smooth = P.RuleRow("suite_nameplates", "nameplates", rules.enemyPowerSmooth)
    chunk.set(true)
    assert(chunk.get() and not smooth.get())
    smooth.set(true)
    assert(smooth.get() and not chunk.get())
    preview:ShowSample("enemy")
    preview:Edit("power", "Power")
    local power = assert(preview.kit.entries["enemy.Power"]).region
    local width, height = P.NameplatesSize.Keys(power)
    assert(power:IsVisible() and power:GetWidth() == 120 and power:GetHeight() == 8)
    assert(width == "enemyPowerDetachedWidth" and height == "enemyPowerDetachedHeight")
    assert(P.SetMany("nameplates", previous))
end

-- Power Text is independently selectable in the shared preview.
do
    local config = P.S.Config("nameplates")
    local changes = { enemyLook = 4, enemy = true, enemyPowerEnabled = true, enemyPowerTextVisible = true,
        enemyPowerTextMode = 2, enemyPowerTextOffsetX = 9 }
    local previous = {}
    for key in pairs(changes) do previous[key] = config[key] end
    assert(P.SetMany("nameplates", changes))
    preview:ShowSample("enemy")
    preview:Edit("text", "PowerText")
    local text = assert(preview.kit.entries["enemy.PowerText"]).region
    assert(text:IsVisible() and P.NameplatesSize.Keys(text) == "enemyPowerTextSize")
    assert(preview.selection.editX:GetText() == "9", "preview focused the resource bar instead of its text")
    assert(P.SetMany("nameplates", previous))
end

-- The Suite's aura containers use the shared sample painter and existing
-- XY/size editor; Blizzard's own sample auras keep Blizzard's size setting.
-- Six-plate mode allocates on demand and keeps editing handles unique.
do
    local config = P.S.Config("nameplates")
    local Auras = P.Suite.NameplateAuraDisplay
    local dotsList = Auras.ListKey(Auras.Scope("enemy"), Auras.Container("dots"))
    local changes = { enemyLook = 4, enemy = true, auraEnemyDotsVisible = true,
        auraEnemyDotsSource = 2, [dotsList] = "589,34914", auraEnemyDotsMissing = true,
        enemyNpcAuraMode = 2, enemyNpcBuffs = true, enemyAuraPandemicHighlight = true }
    local previous = {}
    for key in pairs(changes) do previous[key] = config[key] end
    previous.auraEnemyDotsOffsetX, previous.auraEnemyDotsSize = config.auraEnemyDotsOffsetX, config.auraEnemyDotsSize
    assert(P.SetMany("nameplates", changes))
    preview:ShowSample("enemy")
    preview:Paint()
    local buffs = assert(preview.kit.entries["enemy.Buffs"]).region
    local tracked = assert(preview.kit.entries["enemy.Tracked"]).region
    assert(tracked:IsVisible(), "the Dots on target container was not painted")
    assert(P.NameplatesSize.Keys(buffs) == "auraEnemyBuffScale" and P.NameplatesSize.Keys(tracked) == "auraEnemyDotsSize",
        "aura sample size fields edit a different setting")
    assert(P.NameplatesSize.Write(preview, tracked, "auraEnemyDotsSize", 40))
    assert(config.auraEnemyDotsSize == 40 and tracked:GetHeight() == 40, "aura size editor did not repaint the container")
    preview:Select(tracked)
    local editX = preview.selection.editX
    editX:GetScript("OnEditFocusGained")(editX)
    editX:SetText("17")
    editX:GetScript("OnEnterPressed")(editX)
    assert(config.auraEnemyDotsOffsetX == 17, "container drag editor did not write its X offset")
    assert(not preview.groupPreview, "six-plate sample eagerly allocated")
    local handles = #preview.handles
    preview.zoom, preview.panX, preview.panY = 1.3, 11, -7
    -- All plate types show on the All nameplates tab (it replaced the ... menu's Compare plate types switch);
    -- the Enemy tab leads back to the one-plate editor.
    local function CompareAll()
        P.NameplatesWorkspace.Open(preview.groupPreviewEnabled and "enemy" or "all")
    end
    CompareAll()
    mw:RunTimers(1000)
    local group = assert(preview.groupPreview)
    assert(group.frame:IsVisible() and #group.samples == 7 and #preview.handles == handles,
        "comparison omitted a nameplate type or duplicated editing handles")
    preview:Select(tracked)
    assert(not preview.body._selectedHandle, "group preview selected a hidden single-plate handle")
    assert(not preview.sampleCells.enemy:IsVisible() and not preview.sampleCells.friendly:IsVisible())
    assert(group.samples[1].sample.state.target and group.samples[5].editor.scope == "neutral"
        and group.samples[6].editor.scope == "friendly" and group.samples[7].editor.friendlyElite,
        "comparison does not render every unit type")
    do
        local npc = group.samples[7]
        local mode, tint, enabled = config.friendlyNPCs, config.friendlyNpcPlateNameTypeColor, config.friendlyNpcSkinEnabled
        local resolve = P.Suite.HostBridge.NPCNameColor
        P.Suite.HostBridge.NPCNameColor = function(kind) assert(kind == "friendly") return .1, .8, .3 end
        config.friendlyNPCs, config.friendlyNpcPlateNameTypeColor, config.friendlyNpcSkinEnabled = 5, true, true
        local label, rgb = npc.sample.nameText
        local set = label.SetTextColor
        label.SetTextColor = function(self, r, g, b, a) rgb = { r, g, b } return set(self, r, g, b, a) end
        P.NameplatesPreview.Render(npc.editor, npc.sample)
        assert(rgb and rgb[1] == .1 and rgb[2] == .8 and rgb[3] == .3, "friendly NPC preview used an enemy role color")
        config.friendlyNpcPlateNameTypeColor = false
        P.NameplatesPreview.Render(npc.editor, npc.sample)
        local red, green, blue = P.RGB(npc.sample.metrics.healthColor)
        assert(rgb[1] == red and rgb[2] == green and rgb[3] == blue, "the sample name did not inherit its own bar color")
        local text = P.Suite.NameplateText
        local compile = text.Compile
        text.Compile = function(...)
            local look = compile(...)
            look.customColor, look.r, look.g, look.b = true, .73, .21, .64
            return look
        end
        P.NameplatesPreview.Render(npc.editor, npc.sample)
        text.Compile = compile
        assert(rgb[1] == .73 and rgb[2] == .21 and rgb[3] == .64, "Name only preview ignored its custom text tint")
        label.SetTextColor, P.Suite.HostBridge.NPCNameColor = set, resolve
        config.friendlyNPCs, config.friendlyNpcPlateNameTypeColor, config.friendlyNpcSkinEnabled = mode, tint, enabled
    end
    local auraState = assert(group.samples[1].sample.auraPreviewState)
    assert(#auraState.containers.dots.icons == 2,
        "group sample bypassed the shared aura container preview")
    local create, created = env.CreateFrame, 0
    env.CreateFrame = function(...) created = created + 1 return create(...) end
    for _ = 1, 25 do preview:Paint() end
    env.CreateFrame = create
    assert(created == 0, "warm group paints allocate new frames")
    CompareAll()
    assert(not group.frame:IsVisible() and preview.sampleCells.enemy:IsVisible()
        and preview.zoom == 1.3 and preview.panX == 11 and preview.panY == -7,
        "leaving group mode lost the original single-plate view")
    CompareAll()
    assert(preview.groupPreview == group and #preview.handles == handles, "group toggle rebuilt its samples")
    CompareAll()
    assert(P.SetMany("nameplates", previous))
    preview.zoom, preview.panX, preview.panY = 1, 0, 0
    preview:Paint()
end

-- 7.0's generic exact link queues navigation until the static index is ready.
-- Preview and interrupt links already know the live control and must land now.
do
    local static = M.Search.StaticIndex
    local decoded, ready = static and static.IsDecoded, api.WhenIndexReady
    local queued = {}
    local sectionFocus, focuses = P.W.FocusCollapsibleSection, 0
    P.W.FocusCollapsibleSection = function(...)
        focuses = focuses + 1
        return sectionFocus(...)
    end
    if decoded then static.IsDecoded = function() return false end end
    api.WhenIndexReady = function(callback) queued[#queued + 1] = callback return true end
    assert(P.NameplatesWorkspace.Open("enemy"))
    mw:RunTimers(1000)
    PartRow("level"):Click("RightButton")
    local _, levelPart = P.NameplatesNav.Current()
    assert(levelPart == "level" and PartSwitch("level"):IsVisible(),
        "cold preview link did not immediately open the enemy level switch")
    assert(focuses == 0, "exact preview link also focused its fallback section")
    P.W.FocusCollapsibleSection = sectionFocus
    assert(P.OpenNameplateSetting("nativeSize"), "cold preview link could not reveal the Blizzard plates section")
    assert(EditorWidget("nativeSize") and EditorWidget("nativeSize"):IsVisible(), "cold preview link left its area hidden")
    assert(P.OpenNameplateSetting("general.kickReadyShowNameplates"), "cold preview link could not reveal the enemy castbar")
    EditorGap(interruptLink and interruptLink:IsVisible(),
        "enemy castbar lost its interrupt settings link (kickReadyLink row not built)")
    if interruptLink and interruptLink:IsVisible() then
        interruptLink:GetScript("OnClick")(interruptLink, "LeftButton")
        local key, toggle = "general.kickReadyShowNameplates"
        if host:match("8%.0$") then
            assert(M.activeKey == "frame_defaults", "cold interrupt settings link was deferred")
            local editor = M.cache.frame_defaults.editorUI
            assert(editor.inspectedSetting.savedKey == key, "cold link selected the wrong Frame Defaults control")
            -- A cold editor builds its widgets at the first layout with room for its columns.
            editor.body:SetSize(1250, 760)
            editor:Layout()
            toggle = editor.unitEditorWidgets[editor.inspectedSetting.key]
        else
            assert(M.activeKey == "opt_castbar", "cold interrupt settings link was deferred")
            toggle = select(2, M.RuntimeControlCatalog.FindBySettingKey(key, "opt_castbar"))
        end
        assert(toggle and toggle:IsVisible(), "cold interrupt link did not open the nameplates toggle")
    end
    assert(M.SelectPage("home"))
    for _, callback in ipairs(queued) do callback() end
    mw:RunTimers(1000)
    assert(#queued == 0 and M.activeKey == "home", "a delayed nameplate link overrode the newer navigation")
    api.WhenIndexReady = ready
    if decoded then static.IsDecoded = decoded end
end

do
    local tails, values = 0
    local priorGrid, priorScope = P.RuleGrid, M.GlobalPage.BuildScopeOverrideSection
    P.RuleGrid = function(ctx, parent, page, ...)
        if page == "opt_fonts" then tails = tails + 1 end
        return priorGrid(ctx, parent, page, ...)
    end
    M.GlobalPage.BuildScopeOverrideSection = function(ctx, builder, opts)
        values = opts.values
        return priorScope(ctx, builder, opts)
    end
    local formatter = P.Suite.HostBridge.NameFormatter()
    if formatter and formatter.Nameplates then
        local GP, db = M.GlobalPage, M.EnsureDB()
        local config = P.S.Config("nameplates")
        local before = config.enemyNameFormattingEnabled
        local function Click(label, section)
            local entry = M.cache.opt_fonts
            if entry then P.HM.GetSectionEntry(entry.sections[section]).SetOpenImmediate(false) end
            db.general._fontScopeKey = "player"
            OpenNameTextCard()
            assert(P.OpenNameplateSetting("nameplates.shortenNames"), "could not reveal the Name format link")
            -- The name part's row that leads to Fonts (EditorSettingRows LinkRow, "Open").
            local button = links[label]
            EditorGap(button and button:IsVisible() and button:IsEnabled(), "missing Fonts shortcut for " .. label)
            if not (button and button:IsVisible()) then return end
            button:GetScript("OnClick")(button)
            mw:RunTimers(1000)
            assert(M.activeKey == "opt_fonts" and GP.CurrentFontScope() == "nameplates",
                "shortcut did not select the Nameplates scope")
            assert(P.HM.GetSectionEntry(M.cache.opt_fonts.sections[section]).open, "shortcut did not open " .. section)
        end
        Click("Name format", "fonts_name_shortening")
        -- The Suite colors left the Text Colors section: old color targets land on the Fonts note.
        local colorSection = "opt_fonts_nameplates_note"
        local openColors, openPicker = P.W.OpenContextColors, M.Widgets.OpenColorContextPicker
        local picker, opened
        M.Widgets.OpenColorContextPicker = function() opened = true end
        P.W.OpenContextColors = function(anchor, options, targets)
            picker = targets
            return openColors(anchor, options, targets)
        end
        -- Owner rule 1: a part's colors open from its ::: in the inspector header (no Text Colors link).
        local function PartColors(part, scope)
            assert(P.NameplatesNav.SelectPart(part, { kind = scope }))
            mw:RunTimers(1000)
            local chip = P.NameplatesNav.ui.inspector.chips.colors
            picker, opened = nil, false
            if chip:IsVisible() then chip:Click() end
            assert(M.activeKey == "suite_nameplates", "Text Colors left the Nameplates page")
            return opened and picker or {}
        end
        local function Pick(part, scope, setting)
            for _, target in ipairs(PartColors(part, scope)) do
                if target.settingKey == setting then return target end
            end
        end
        for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
            db.general._fontScopeKey = "player"
            OpenNameTextCard()
            assert(P.NameplatesWorkspace.Open(scope))
            local nameKey = scope .. "NameColor"
            local enabledKey, priorColor = nameKey .. "Enabled", P.Get("nameplates", nameKey)
            local priorEnabled, priorLook = P.Get("nameplates", enabledKey), config[scope .. "Look"]
            assert(not EditorWidget(nameKey), "the name part kept a color row for " .. nameKey)
            local name = Pick("name", scope, "msufsuite.nameplates." .. nameKey)
            assert(name, "the name part's ::: lacks " .. nameKey .. " on " .. scope)
            local nameState = name.captureState and name.captureState()
            assert(name.set(.2, .4, .6) and P.Get("nameplates", nameKey) == "336699",
                "custom Nameplate color did not update the Fonts settings")
            EditorGap(P.Get("nameplates", enabledKey) == true,
                "the ::: name color did not turn on its custom color mode " .. enabledKey .. " (the Text Colors target did)")
            -- The picker's cancel restores the color and its mode (the old Text Colors target's state).
            EditorGap(nameState ~= nil, "the ::: name color target has no cancel state (Menu/Controls.lua RuleColorTarget)")
            if nameState then name.restoreState(nameState) else P.SetMany("nameplates", { [nameKey] = priorColor, [enabledKey] = priorEnabled }) end
            assert(P.Get("nameplates", nameKey) == priorColor and P.Get("nameplates", enabledKey) == priorEnabled
                and config[scope .. "Look"] == priorLook, "cancel did not restore the name color and mode")
            if scope == "enemy" then
                -- MSUF's own nameplate font color (the health text part's :::) and the power text color.
                local fontLook = config.enemyLook
                assert(P.Set("nameplates", "enemyLook", 2))
                local hp = Pick("healthText", scope, "nameplates.fontColorR")
                assert(P.Set("nameplates", "enemyLook", fontLook))
                EditorGap(hp ~= nil, "the HP text part's ::: lacks MSUF's nameplate font color")
                local power = Pick("enemyPower", scope, "msufsuite.nameplates.enemyPowerTextColor")
                EditorGap(power ~= nil, "the resource bar's ::: lacks the Power Text color")
                if power then
                    local previous = P.Get("nameplates", "enemyPowerTextColor")
                    local r, g, b = power.get()
                    assert(power.set(.2, .4, .6) and P.Get("nameplates", "enemyPowerTextColor") == "336699",
                        "Power Text did not edit its Fonts color")
                    assert(power.set(r, g, b) and P.Get("nameplates", "enemyPowerTextColor") == previous)
                end
            end
        end
        P.W.OpenContextColors, M.Widgets.OpenColorContextPicker = openColors, openPicker
        assert(not widgets.enemyNameFormat and not widgets.friendlyNameFormat, "legacy disabled name rows are still built")
        assert(config.enemyNameFormattingEnabled == before, "opening Fonts changed a Suite setting")
        assert(db.nameplates == nil or not db.nameplates.fontOverride, "opening Fonts enabled an override")

        local statusColor = P.Suite.NameplateExtensions.TextKey("friendlyNpc", P.Suite.NameplateExtensions.FirstTextSource) .. "Color"
        for key, section in pairs({ enemyNameMaxChars = "fonts_name_shortening",
            friendlyNameColor = colorSection, neutralNameColor = colorSection, enemyPowerTextColor = colorSection,
            enemyPlateNameClassColor = colorSection, friendlyNameClassColor = colorSection, enemyThreatNameColor = colorSection,
            neutralPlateNameTypeColor = colorSection, focusReminderColor = colorSection, [statusColor] = colorSection,
            enemyLevelColor = colorSection, friendlyStatusAFKColor = colorSection, enemyAuraTimeColor = colorSection,
            enemyAuraStackColor = colorSection }) do
            OpenNameTextCard()
            local record = assert(records["msufsuite.nameplates." .. key], "missing Fonts search record for " .. key)
            local selected, anchored, exact = (M.Search._RoutingAPI or api).OpenSearchTarget(record.key,
                record.label, record.label, record.anchor, record.route, record.exactTarget)
            mw:RunTimers(1000)
            local colorRule = P.catalog.nameplates.rules[key].color
            assert(selected and (anchored or colorRule), "old setting did not resolve: " .. key)
            if M.activeKey == "opt_fonts" then
                -- A setting MSUF's Fonts page owns lands on its section in the Nameplates scope.
                assert(anchored and exact and GP.CurrentFontScope() == "nameplates", "wrong search destination for " .. key)
                assert(P.HM.GetSectionEntry(M.cache.opt_fonts.sections[section]).open, "search did not open " .. section)
            else
                -- A Suite text color lands on its part in the Nameplates editor; the part's ::: lists it
                -- (owner rule 1: colors once, no row), any other setting on its row.
                local landed, kind, part = Landed(key)
                local listed = false
                for _, rule in ipairs(landed and EditorModule().adapter.Colors(part, kind) or {}) do
                    listed = listed or rule.key == key
                end
                local rule = P.catalog.nameplates.rules[key]
                local shown = rule.color and listed and P.NameplatesNav.ui.inspector.chips.colors:IsVisible()
                    or not rule.color and exact and EditorWidget(key) and EditorWidget(key):IsVisible()
                assert(M.activeKey == "suite_nameplates" and landed and shown, "wrong search destination for " .. key)
            end
        end
        db.general._fontScopeKey = "nameplates"
        db.general.nameFormat, db.general.shortenNameMaxChars = "ABBREV_CUT", 8
        db.general.shortenNameClipSide, db.general.shortenNameShowDots = "RIGHT", false
        db.general.fontTextAlpha = .85
        db.nameplates = nil
        assert(M.SelectPage("opt_fonts") ~= false)
        mw:RunTimers(1000)
        local found
        for _, value in ipairs(values or {}) do if value.value == "nameplates" then found = true end end
        assert(found and GP.CurrentFontScope() == "nameplates", "Nameplates is absent from the standard Fonts selector")
        local sections = M.cache.opt_fonts.sections
        assert(tails == 0 and not sections.opt_fonts_host_nameplates and not sections.opt_fonts_nameplate_colors,
            "native Fonts should hold no Suite rows for nameplate colors")
        local note = P.HM.GetSectionEntry(assert(sections.opt_fonts_nameplates_note, "native Fonts lost its Nameplates note"))
        assert(note.outer:IsVisible() and note.open, "the Fonts note is hidden")
        local noteMeta = P.Meta("opt_fonts", "nameplates", "action.editInNameplates", "action", "opt_fonts_nameplates_note")
        local noteButton = assert(M.RuntimeControlCatalog.Get(noteMeta.controlId), "the Fonts note has no button").widget
        assert(noteButton:IsVisible(), "the Fonts note button is hidden")
        for _, scope in ipairs({ "enemy", "neutral", "friendly" }) do
            local setting = "msufsuite.nameplates." .. scope .. "NameColor"
            assert(not M.RuntimeControlCatalog.FindBySettingKey(setting, "opt_fonts"),
                "Fonts still builds the color swatch for " .. scope)
        end
        noteButton:GetScript("OnClick")(noteButton)
        assert(M.activeKey == "suite_nameplates", "the Fonts note button did not open the Nameplates page")
        local inherited = formatter.Nameplates({})
        assert(inherited.nameFormat == "ABBREV_CUT" and inherited.nameShortenMax == 8,
            "native nameplate scope does not inherit Shared")
        GP.FontScopeSetFor("nameplates", "nameFormat", "CUT", nil, nil, true)
        GP.FontScopeSetFor("nameplates", "shortenNameMaxChars", 5, nil, nil, true)
        GP.FontScopeSetFor("nameplates", "fontTextAlpha", .7, nil, nil, true)
        local custom = formatter.Nameplates({})
        assert(db.nameplates.fontOverride and custom.nameFormat == "CUT" and custom.nameShortenMax == 5,
            "standard nameplate scope writes do not reach the runtime projection")
        assert(custom.fontTextAlpha == .7 and db.general.fontTextAlpha == .85, "scope opacity changed Shared")
        config.enemyNameFormattingEnabled, config.enemyNameTextUseCustomSettings = false, true
        config.enemyNameColorEnabled, config.enemyNameColor = true, "00ff00"
        local look = P.Suite.NameplateText.Compile(config, "enemy")
        assert(look.enabled and look.max == 5 and look.customColor and look.g == 1,
            "reaction color must override only the color of the ordinary Fonts scope")
        assert(not P.Suite.NameplateText.Compile(config, "enemy", "neutral").customColor,
            "the enemy choice leaked into neutral names")
        GP.ScopeSetOverride("nameplates", "fontOverride", false)
        local shared = formatter.Nameplates({})
        assert(shared.nameFormat == "ABBREV_CUT" and shared.nameShortenMax == 8 and shared.fontTextAlpha == .85,
            "scope reset does not return nameplates to Shared")
        assert(db.nameplates.nameFormat == "CUT", "turning off override destroyed stored local values")
    else
        OpenNameTextCard()
        assert(not widgets.enemyNameFormat and not widgets.friendlyNameFormat)
        local typography = assert(links["Nameplate typography"], "missing fallback Fonts link")
        typography:Click()
        mw:RunTimers(1000)
        assert(M.activeKey == "opt_fonts" and M.cache.opt_fonts.sections.opt_fonts_host_nameplates:IsVisible())
        assert(M.cache.opt_fonts.sections.opt_fonts_nameplate_colors:IsVisible(), "fallback Fonts lost reaction colors")
    end
end

do
    local config, rules = P.S.Config("nameplates"), P.catalog.nameplates.rules
    local look = assert(P.RuleRow("suite_nameplates", "nameplates", rules.enemyLook))
    OpenNameTextCard()
    local hostBars = assert(Suite.HostBridge.SharedNameplateBars())
    local hostFill = hostBars.nativeHealthFillTexture
    for _, customBars in ipairs({ false, true }) do
        assert(P.SetMany("nameplates", { enemyLook = 3, neutralLook = 3, friendlyLook = 3, friendlyNpcLook = 3, enemyBarsOverride = customBars, neutralBarsOverride = customBars, friendlyBarsOverride = customBars, friendlyNpcBarsOverride = customBars, enemyBarsOverrideSaved = customBars, neutralBarsOverrideSaved = customBars, friendlyBarsOverrideSaved = customBars, friendlyNpcBarsOverrideSaved = customBars,
            enemyNameVisible = false, enemyHealthTextMouseover = true, enemyCastWidthMode = 3,
            enemyCastManualWidth = 282, enemyCastTimeSize = 28, enemyNameSizeOverride = 29,
            enemyNativeHealthFillTexture = "Solid", neutralNativeHealthFillTexture = "Solid", friendlyNativeHealthFillTexture = "Solid", friendlyNpcNativeHealthFillTexture = "Solid", enemyNativeFocusHealthFillTexture = "Solid", neutralNativeFocusHealthFillTexture = "Solid", friendlyNativeFocusHealthFillTexture = "Solid", friendlyNpcNativeFocusHealthFillTexture = "Solid", enemyHealthGlossEnabled = true, neutralHealthGlossEnabled = true, friendlyHealthGlossEnabled = true, friendlyNpcHealthGlossEnabled = true,
            friendlySkinEnabled = false, enemyPowerEnabled = true, auraEnemyDotsVisible = true,
            targetScaleEnabled = true, hideHealthBarBorders = true, enemyFadeOutOfCombat = true }))
        look.set(1)
        assert(look.get() == 1, "selecting Candies did not apply the preset")
        local typography = Suite.NameplateText
        preview:Paint()
        local enemyView = P.NameplatesPreviewState.View("enemy")
        assert(not typography.UsesSharedFont(enemyView) and typography.FontStyle(enemyView, "enemy").size == 13,
            ("Candies font used scope look %s and size %s (profile %s)"):format(tostring(enemyView.look), tostring(typography.FontStyle(enemyView, "enemy").size), tostring(config.enemyNameSize)))
        assert(config.enemyNameVisible and not config.enemyHealthTextMouseover and config.enemyNameSizeOverride == 0
            and config.enemyCastWidthMode == 2 and config.enemyCastManualWidth == 160 and config.enemyCastTimeSize == 0,
            "Candies retained the Custom text or castbar presentation")
        preview:Paint()
        assert(config.enemyBarsOverride and config.enemyBarsOverrideSaved and P.NameplatesPreviewState.Bars(preview, "enemy").nativeHealthFillTexture == "Solid"
            and P.NameplatesPreviewState.Bars(preview, "enemy").nativeFocusHealthFillTexture == "" and not P.NameplatesPreviewState.Bars(preview, "enemy").healthGlossEnabled
            and P.NameplatesPreviewState.Bars(preview, "enemy").enemyOutlineMode == 3 and config.targetScaleEnabled and config.hideHealthBarBorders,
            "Candies retained Shared or Custom bar styling")
        assert(config.friendlySkinEnabled == false and config.enemyPowerEnabled and config.auraEnemyDotsVisible
            and config.enemyFadeOutOfCombat, "Candies changed the selected units, resource bar, tracked auras or combat fading")
    end
    local shared = assert(P.RuleRow("opt_bars", "nameplates", rules.enemyBarsOverride))
    shared.set(false)
    preview:Paint()
    assert(P.NameplatesPreviewState.Bars(preview, "enemy").nativeHealthFillTexture == hostFill and Suite.HostBridge.SharedNameplateBars().nativeHealthFillTexture == hostFill,
        "Candies changed Shared or prevented switching back to it")
    look.set(4)
    preview:Paint()
    assert(config.enemyLook == 4 and config.enemyBarGeometry == 2 and P.NameplatesPreviewState.Bars(preview, "enemy").nativeHealthFillTexture == "",
        "switching to Mapko from Shared did not restore its own bar appearance")
end

do
    assert(P.NameplatesWorkspace.Open("enemy"))
    preview:Edit("anchor")
    assert(P.SetMany("nameplates", { enemyLook = 3, neutralLook = 3, friendlyLook = 3, friendlyNpcLook = 3, enemyBarsOverride = true, neutralBarsOverride = true, friendlyBarsOverride = true, friendlyNpcBarsOverride = true, enemySlantedHealth = true,
        enemyOutlineMode = 3, hideHealthBarBorders = false, enemySkinEnabled = true, enemy = true }))
    preview:Paint()
    local bar = assert(preview.kit.entries["enemy.Health"]).region
    local masks, rim = {}, nil
    local function Assets()
        masks, rim = {}, nil
        for _, texture in ipairs({ bar:GetRegions() }) do
            local path = texture:GetTexture()
            if type(path) == "string" then
                if path:match("SlantedHealthMask%.tga$") or path:match("slanted_bar_mask.*%.png$") then masks[texture] = 0 end
                if path:match("SlantedHealthEdge%.tga$") or path:match("slanted_bar_edge.*%.png$") then rim = texture end
            end
        end
    end
    Assets()
    assert(rim and rim:IsShown(), "Slanted did not paint a shaped preview outline")
    for _, texture in ipairs({ bar:GetRegions() }) do
        local mask = texture.testMask
        if masks[mask] then masks[mask] = masks[mask] + 1 end
    end
    local progress, back
    for mask, count in pairs(masks) do
        if mask:GetPoint(1) == "TOPRIGHT" then
            progress = count >= 2 and mask:GetWidth() == bar:GetWidth()
        else
            back = count >= 3
        end
    end
    assert(progress and back, "Slanted needs a full-width moving mask and a fixed backdrop mask")
    P.Set("nameplates", "enemyMouseoverHighlight", true)
    P.NameplatesPreviewExtras.Hover(bar, true)
    preview:Paint()
    P.NameplatesPreviewExtras.Hover(bar, false)
    local rules = P.catalog.nameplates.rules
    local outline = P.RuleRow("suite_nameplates", "nameplates", rules.enemyOutlineMode)
    local glow = P.RuleRow("suite_nameplates", "nameplates", rules.enemyGlowEnabled)
    P.SetMany("nameplates", { enemyGlowMode = 1, enemyOuterFrame = false, enemyNativeHealthBackgroundTexture = "" })
    local function CheckEffects(mode, enabled)
        preview:Paint()
        assert(P.RuleEnabled("nameplates", rules.enemyGlowEnabled) and P.RuleEnabled("nameplates", rules.enemyOutlineMode))
        assert(outline.get() == mode and glow.get() == enabled, "editing one effect changed the other setting")
        local sample = preview.samplesByPrefix.enemy
        local ring = sample.decor.single.glow
        if mode == 4 then assert(not sample.selectedBar:IsShown(), "Off left the selection edge visible") end
        assert(sample.nativeBorder:IsShown() == (mode == 2), "wrong preview Blizzard outline after toggling frame glow")
        assert(rim:IsShown() == (mode == 3), "wrong preview outline after toggling frame glow")
        assert((ring and ring.host:IsShown() or false) == enabled, "wrong preview glow after toggling frame outline")
    end
    glow.set(true)
    CheckEffects(3, true)
    outline.set(2)
    CheckEffects(2, true)
    outline.set(4)
    CheckEffects(4, true)
    glow.set(false)
    CheckEffects(4, false)
    outline.set(2)
    CheckEffects(2, false)
    outline.set(3)
    CheckEffects(3, false)
    outline.set(4)
    CheckEffects(4, false)
    assert(P.Set("nameplates", "enemySlantedHealth", false))
    preview:Paint()
    for _, texture in ipairs({ bar:GetRegions() }) do
        assert(not masks[texture.testMask], "turning Slanted off kept a preview region clipped")
    end
end

assert(#frameworkGaps == 0, 'open editor gaps: ' .. table.concat(frameworkGaps, '; '))
print('PASS real host Nameplates cold tab/exact search/legacy preview parity '..flavor)
