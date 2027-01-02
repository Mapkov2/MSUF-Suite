-- Loads MSUF_Suite and MSUF_Suite_Options against a stand-in of Menu2's public
-- surface (the functions both MSUF builds share) and checks navigation
-- placement, page registration, control coverage of every catalog setting,
-- per-bar/per-window key mapping, enable gating and the locale merge.
GetBindingAction = function() return "" end
C_CooldownViewer = { GetCooldownViewerCategorySet = function() return {} end }
AbbreviateLargeNumbers = function(value) return tostring(value) end
C_CreatureInfo = { GetClassInfo = function(id) return { className = "Class " .. id } end }
LOCALIZED_CLASS_NAMES_MALE = {}
SOUNDKIT = {}
GetProfessions = function() return nil end
local root = assert(arg[1], "repository root required")
-- The client's securecallfunction reports an error and returns nothing;
-- this stand-in lets errors raise, so a failing callback fails the test.
securecallfunction = function(callback, ...) return callback(...) end
GetTime = function() return 100 end
GetPhysicalScreenSize = function() return 1920, 1080 end
SetPortraitTexture = function(texture, unit) texture.unit = unit end
function wipe(values) for key in pairs(values) do values[key] = nil end end
-- Native posthooks preserve the original function's results.
hooksecurefunc = function(target, name, callback)
    local original = assert(target[name])
    target[name] = function(...)
        local results = { original(...) }
        callback(...)
        return unpack(results)
    end
end
local flavor = arg[2] or "Mainline"
C_PetBattles = { GetAbilityInfoByID = function() return nil end }
StaticPopup_ShowCustomGenericConfirmation = function() end
StaticPopup_Hide = function() end
assert(flavor == "Mainline" or flavor == "Forever", "the Suite supports Retail and WoW Forever only")
-- Child keys of Blizzard's templates are fields, not methods.
local TEMPLATE_CHILDREN = { EditBox = true }
local function Frame(kind)
    local f = { kind = kind, shown = true, scripts = {}, points = {}, text = "", width = 100, height = 20, enabled = true }
    return setmetatable(f, { __index = function(_, key)
        -- As in the client an unset field reads nil: the pages' lowercase state (the editor's row.eye,
        -- ui.layerButtons ...), "_" fields and template children; only the API's capitalized methods are
        -- stubs. (SUITE_OPTIONS_FIXTURE_DATA_FIELDS, set by older tests, is now the default.)
        if type(key) ~= "string" or key:find("^[%l_]") or TEMPLATE_CHILDREN[key] then
            return nil
        end
        return function() end
    end })
end
local function Widget(kind)
    local w = Frame(kind)
    function w:SetShown(v) self.shown = v and true or false end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    function w:IsShown() return self.shown end
    function w:GetParent() return rawget(self, "parent") end
    function w:IsVisible()
        local parent = rawget(self, "parent")
        return self.shown and (not parent or parent:IsVisible())
    end
    function w:SetText(t) self.text = t end
    function w:GetText() return self.text end
    function w:SetJustifyH(value) self.justifyH = value end
    function w:SetWidth(v) self.width = v end
    function w:GetWidth() return self.width end
    function w:SetHeight(v) self.height = v end
    function w:GetHeight() return self.height end
    function w:GetFrameLevel() return rawget(self, "level") or 1 end
    function w:SetFrameLevel(value) self.level = value end
    function w:CreateLine() return Widget("Line") end
    function w:SetSize(a, b) self.width, self.height = a, b end
    function w:GetSize() return self:GetWidth(), self:GetHeight() end
    function w:ClearAllPoints() self.points = {} end
    function w:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function w:GetPoint(index)
        local point = self.points[index or 1]
        if point then return unpack(point, 1, 5) end
    end
    function w:GetNumPoints() return #self.points end
    function w:StartMoving() self.moving = true end
    function w:StopMovingOrSizing() self.moving = false end
    function w:EnableKeyboard(v) self.keyboardEnabled = v and true or false end
    function w:EnableMouse(v) self.mouseEnabled = v == true end
    function w:SetPropagateKeyboardInput(v) self.propagateKeyboard = v and true or false end
    function w:GetStringHeight() return 14 end
    -- An unloaded font measures 0; the preview then estimates the width.
    function w:GetStringWidth() return 0 end
    function w:GetUnboundedStringWidth() return #(self.text or "") * 7 end
    function w:CreateMaskTexture() return Widget("MaskTexture") end
    function w:AddMaskTexture(mask) self.appliedMask = mask end
    function w:GetEffectiveScale() return 1 end
    function w:SetScript(name, fn) self.scripts[name] = fn end
    function w:GetScript(name) return self.scripts[name] end
    function w:HookScript(name, fn)
        local previous = self.scripts[name]
        self.scripts[name] = function(...)
            if previous then previous(...) end
            fn(...)
        end
    end
    function w:SetEnabled(v) self.enabled = v and true or false end
    function w:IsEnabled() return self.enabled ~= false end
    function w:SetChecked(v) self.checked = v and true or false end
    function w:GetChecked() return rawget(self, "checked") == true end
    function w:SetAlpha(v) self.alpha = v end
    function w:GetAlpha() return self.alpha end
    function w:SetActive(v) self.active = v and true or false end
    function w:SetAtlas(v) self.atlas = v end
    function w:SetTexture(v) self.texture = v end
    function w:SetFont(path, size, flags) self.font = { path, size, flags }; return true end
    function w:SetTextColor(...) self.textColor = { ... } end
    function w:RegisterEvent(event) self._events = self._events or {}; self._events[event] = true end
    function w:UnregisterAllEvents() self._events = {} end
    function w:SetUnit(unit) self._modelUnit = unit; self._modelReads = (self._modelReads or 0) + 1 end
    function w:CreateAnimationGroup() return Widget("AnimationGroup") end
    function w:CreateAnimation(kind)
        local animation = Widget(kind)
        self._animations = self._animations or {}
        self._animations[#self._animations + 1] = animation
        return animation
    end
    function w:SetOrder(value) self.order = value end
    function w:SetDuration(value) self.duration = value end
    function w:SetFromAlpha(value) self.fromAlpha = value end
    function w:SetToAlpha(value) self.toAlpha = value end
    function w:SetToFinalAlpha(value) self.toFinalAlpha = value end
    function w:Play() self.playCount = (rawget(self, "playCount") or 0) + 1; self.playing = true end
    function w:Stop() self.playing = false end
    function w:SetTexCoord(...) self.texCoords = { ... } end
    function w:SetScale(v) self.scale = v end
    function w:GetScale() return self.scale or 1 end
    function w:SetClipsChildren(v) self.clipsChildren = v end
    function w:SetCooldownFromDurationObject(v) self.durationObject = v end
    function w:SetCooldown(start, duration) self.cooldown = { start, duration } end
    function w:Clear() self.durationObject, self.cooldown = nil, nil end
    function w:SetColorTexture(...) self.color = { ... } end
    function w:CreateTexture() return Widget("Texture") end
    function w:CreateFontString()
        local font = Widget("FontString")
        font.parent = self
        self.fontStrings = rawget(self, "fontStrings") or {}
        self.fontStrings[#self.fontStrings + 1] = font
        return font
    end
    function w:SetValue(v, interpolation) self.value, self.interpolation = v, interpolation end
    function w:SetMinMaxValues(lo, hi) self.minValue, self.maxValue = lo, hi end
    function w:SetStatusBarTexture(path)
        self.statusTexture = rawget(self, "statusTexture") or Widget("Texture")
        self.statusTexture:SetTexture(path)
    end
    function w:GetStatusBarTexture() return self.statusTexture end
    function w:SetThumbTexture(path)
        self.thumbTexture = rawget(self, "thumbTexture") or Widget("Texture")
        self.thumbTexture:SetTexture(path)
    end
    function w:GetThumbTexture() return rawget(self, "thumbTexture") end
    function w:SetStatusBarColor(...) self.barColor = { ... } end
    return w
end
CreateFrame = function(kind, _, parent, template)
    local widget = Widget(kind)
    widget.parent = parent
    if kind == "ScrollFrame" then
        function widget:GetVerticalScroll() return rawget(self, "verticalScroll") or 0 end
        function widget:SetVerticalScroll(offset) self.verticalScroll = offset end
    end
    if template == "ScrollFrameTemplate" then
        widget.ScrollBar = Widget("ScrollBar")
        widget.ScrollBar.parent = widget
    end
    return widget
end
UIParent = Widget("Root")
UIParent:SetSize(1920, 1080)

-- WoW client stand-ins. The neutral ones: no class, zone, map position,
-- atlas, modifier key, keyboard focus or rotating minimap.
local neutralTooltip = setmetatable({}, { __index = function() return function() end end })
GameTooltip = neutralTooltip
-- Blizzard_EditMode loads at startup; until a step allows it, Edit Mode
-- cannot be entered.
local lockedEditMode = { CanEnterEditMode = function() return false end }
EditModeManagerFrame = lockedEditMode
UnitName = function() return "Preview Player" end
-- No macro exists yet: the Consumable macros rows offer Create macro.
GetMacroIndexByName = function() return 0 end
GetInventoryItemTexture = function() return 134400 end
-- The AFK preview follows the character sheet's slot list (catalog HUD.lua);
-- this sheet has no ranged slot.
C_PaperDollInfo = { IsRangedSlotShown = function() return false end }
GetInventoryItemLink = function() return "|Hitem:1|h[Preview item]|h" end
UnitClass = function() return nil end
UnitLevel = function() return 53 end
UnitIsPlayer = function() return false end
GetZoneText = function() return "" end
GetSubZoneText = function() return "" end
GetMinimapZoneText = function() return "" end
GetGameTime = function() return 12, 34 end
GetCVarBool = function() return false end
IsInInstance = function() return false, "none" end
C_Texture = { GetAtlasInfo = function() return nil end }
local actionPreview = { actions = {}, bindings = {}, page = 1, reads = 0, forms = {}, pet = {} }
GetActionBarPage = function() return actionPreview.page end
GetBindingKey = function(command) return actionPreview.bindings[command] end
-- The search opens the Character panel's shortcut rows, which read the binding context.
C_KeyBindings = { GetBindingContextForAction = function() return 0 end }
GetBindingText = function(key) return key end
GetNumShapeshiftForms = function() return #actionPreview.forms end
GetShapeshiftFormInfo = function(index) return actionPreview.forms[index] end
GetShapeshiftFormCooldown = function() return 10, 20, 1 end
GetPetActionCooldown = function() return 30, 40, 1 end
GetPetActionInfo = function(index)
    local action = actionPreview.pet[index]
    if action then return action.name, action.icon, false end
end
C_ActionBar = {
    GetActionTexture = function(slot)
        actionPreview.reads = actionPreview.reads + 1
        return (actionPreview.actions[slot] or {}).icon
    end,
    HasAction = function(slot) return actionPreview.actions[slot] ~= nil end,
    GetActionDisplayCount = function(slot) return (actionPreview.actions[slot] or {}).count end,
    UsesActionText = function(slot) return (actionPreview.actions[slot] or {}).name ~= nil end,
    GetActionText = function(slot) return (actionPreview.actions[slot] or {}).name end,
    GetActionCooldownDuration = function(slot) return (actionPreview.actions[slot] or {}).duration end,
    GetActionCharges = function(slot) return (actionPreview.actions[slot] or {}).charges end,
    GetActionChargeDuration = function(slot) return (actionPreview.actions[slot] or {}).recharge end,
}
CreateColor = function(...) return { ... } end
C_Map = { GetBestMapForUnit = function() return nil end }
IsShiftKeyDown, IsControlKeyDown = function() return false end, function() return false end
IsModifierKeyDown = function() return IsShiftKeyDown() or IsControlKeyDown() or (IsAltKeyDown and IsAltKeyDown()) end
IsMouseButtonDown = function() return false end
GetCursorPosition = function() return 0, 0 end
GetCurrentKeyBoardFocus = function() return nil end
GetCurrentKeyBoardFocus = function() return nil end
time = os.time
TimeUtil = { BetterDate = function(format) return format end }
SlashCmdList = {}
IsLoggedIn = function() return false end
InCombatLockdown = function() return false end
-- The player's combat flag follows the lockdown here (no combat start).
UnitAffectingCombat = function(unit) return unit == "player" and InCombatLockdown() == true end
LoggingCombat = function() return false end
GetInstanceInfo = function() return "outside", "none", 0 end
GetLocale = function() return "deDE" end
-- The specialization is not known yet at this point of the login.
C_SpecializationInfo = { GetSpecialization = function() return nil end }

C_SpecializationInfo.GetNumSpecializationsForClassID = function(classID) return (classID == 8 or classID == 9) and 3 or 0 end
GetSpecializationInfoForClassID = function(classID, index)
    local ids = classID == 8 and {62,63,64} or classID == 9 and {265,266,267} or {}
    return ids[index], ids[index] and ("Spec " .. ids[index])
end

WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
-- Forever loads the Mainline TOCs; Blizzard's camelot marker tells it apart.
GameEvent = flavor == "Forever" and { RegisterCamelotEvents = function() end } or nil
GameFontHighlightSmall = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
local optionsNS
local function LoadTOC(addon, ns)
    local toc = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc"))
    for line in toc:lines() do
        line = line:gsub("\r", ""):match("^%s*(.-)%s*$")
        if line ~= "" and line:sub(1, 1) ~= "#" then
            assert(loadfile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/")))(addon, ns)
        end
    end
    toc:close()
end
-- No combinedBags setting: the Bags module stays unavailable in this fixture.
-- Registered native Nameplate CVars, using the same explicit client values
-- as suite_nameplates_cvars_contract. Unknown settings, including combinedBags,
-- remain absent; the catalog's controlAvailable path is not bypassed.
do
local nativeNameplateCVars = {
    nameplateMaxDistance = "60", nameplateOccludedAlphaMult = "0.4", nameplateMinAlpha = "0.6",
    nameplateMinScale = "0.8", nameplateOverlapV = "1.1", nameplateOverlapH = "0.8",
    nameplateOtherTopInset = "0.08", nameplateOtherBottomInset = "0.1", nameplateMotionSpeed = "0.025",
    clampTargetNameplateToScreen = "0", nameplateShowEnemies = "1", nameplateShowFriendlyPlayers = "1",
    nameplateShowSelf = "1", nameplateShowEnemyPets = "1", nameplateShowEnemyGuardians = "0",
    nameplateShowEnemyTotems = "0", nameplateShowFriendlyPlayerPets = "0", nameplateShowFriendlyPlayerGuardians = "0",
    nameplateShowFriendlyPlayerTotems = "0", nameplateShowEnemyMinions = "1", nameplateShowFriendlyPlayerMinions = "0",
    nameplateSelectedScale = "1.1",
}
C_CVar = { GetCVar = function(key) return nativeNameplateCVars[key] end }
C_GameRules = { IsGameRuleActive = function() return false end, GetGameRuleAsFloat = function() return 0 end }
end
-- Blizzard_NamePlates is always loaded, and CvarUtil is SharedXMLBase.
NamePlateSetupOptions = {}
NamePlateConstants = { DEBUFF_PADDING_CVAR = "nameplateDebuffPadding" }
GetCVarNumberOrDefault = function(name) return tonumber((C_CVar.GetCVar(name))) end
-- Every installed AddOn is enabled for every character unless a step says otherwise.
local function AllEnabled() return 2 end
UnitGUID = function() return "Player-Test" end
C_AddOns = {
    IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
    DoesAddOnExist = function(name) return name ~= "MapkoSkin" end,
    GetAddOnEnableState = AllEnabled,
    LoadAddOn = function(name)
        if name == "MSUF_Suite_EditorContent" then
            LoadTOC(name, {})
            loaded[name] = true
            return true
        end
        if name == "MSUF_Suite_Options" then
            loaded[name] = true
            optionsNS = {}
            LoadTOC(name, optionsNS)
            return true
        end
        return false, "MISSING"
    end,
}

-- MSUF host (Main build shape: no MSUF.Client) with its locale table.
local L = setmetatable({ ["Enable module"] = "MSUF-eigene Übersetzung" }, { __index = function(_, k) return k end })
MSUF_NS = { L = L, GetEffectiveLocale = function() return "deDE" end }
dofile(root .. "/tools/tests/suite_test_support.lua").LoadBossTargetIndicator(root, MSUF_NS)

-- Menu2 public surface
local M, W, T = {}, {}, {}
T.SkinEditBox = function(widget) widget.editSkinApplied = true end
T.SkinPrimaryButton = function(widget) widget.primarySkinApplied = true end
-- Menu2's alpha pulse (a search hit's row flash): records the last pulse.
T.PlayAlpha = function(frame, fromAlpha, toAlpha, duration) frame.pulse = { fromAlpha, toAlpha, duration } end
M.CreateMenuPopupPanel = function() return Widget("SectionPopup") end
W.TopButton = function(parent, text)
    local button = Widget("SectionAction")
    button.parent, button.text = parent, text
    return button
end
MSUF2 = M
local layerProvider
M.RegisterLayerOverviewProvider = function(id, provider)
    assert(id == "suite-owned-surfaces" and type(provider) == "function")
    layerProvider = provider
    return true
end
local historyProvider, historyWrites = nil, 0
M.RegisterHistoryProvider = function(_, capture, restore)
    if type(capture) ~= "function" or type(restore) ~= "function" then return false end
    historyProvider = { capture = capture, restore = restore }
    return true
end
local arrowBinding
M.SetPreviewArrowBindings = function(box, enabled, spec)
    arrowBinding = { box = box, enabled = enabled == true, spec = spec }
    return true
end
M.RunWithHistory = function(_, _, fn) historyWrites = historyWrites + 1; return fn() end
M.Widgets, M.Theme = W, T
T.ApplyBackdrop = function(frame, fill, border) frame.fill, frame.border = fill, border end
T.ApplyMenuFont = function(label, _, role) label.fontRole = role end
T.StyleFontString = function(label, _, _, role) label.fontRole = role end
T.SkinSuccessButton = function(button) return T.ApplyButtonRole(button, "success") end
T.SkinDangerButton = function(button) return T.ApplyButtonRole(button, "danger") end
T.ApplyButtonRole = function(button, role) button.role = role end
M.RefreshPageHistoryNav = function() end
M.PreviewSelectionBar = {
    Create = function(box, deps)
        box.selectionDeps = deps
        local bar = Widget("SelectionBar")
        bar:SetSize(785, 24)
        bar.axisX, bar.axisY = Widget("AxisX"), Widget("AxisY")
        bar.axisX.edit, bar.axisY.edit = false, false -- Legacy toolbar fixture has no edit children.
        bar.label, bar.swatch = Widget("SelectionLabel"), Widget("Texture")
        bar.axisX:SetSize(110, 22)
        bar.axisY:SetSize(110, 22)
        bar.axisY.plusButton = Widget("YPlus")
        -- The exact X and Y inputs (MSUF's selection bar).
        bar.editX, bar.editY = Widget("EditBox"), Widget("EditBox")
        bar.openButton, bar.resetButton = Widget("OpenSettings"), Widget("Reset")
        bar.openButton:SetSize(110, 18)
        bar.resetButton:SetSize(60, 18)
        for _, part in ipairs({ bar.axisX, bar.axisY, bar.label, bar.swatch, bar.openButton, bar.resetButton }) do part.parent = bar end
        bar.resetButton.SetPoint = function(self, ...) self.lastPoint = { ... } end
        box.selectionBar = bar
        return bar
    end,
    Refresh = function(box)
        local handle = box._selectedHandle
        if handle then
            box.selectionX, box.selectionY = box.selectionDeps.ReadOffsets(box, handle)
        else
            box.selectionX, box.selectionY = nil, nil
        end
    end,
    SetShown = function(box, shown)
        if box.selectionBar then box.selectionBar:SetShown(shown) end
    end,
}
M.ShouldExpandFixedPreview = function() return true end
M.pages, M.bound = {}, {}
M.Tr = function(text) return L[text] end
T.colors = { muted = {}, text = {}, dim = {}, panel = { .08, .09, .1, 1 },
    panel2 = { .1, .11, .12, 1 }, pillHover = { .13, .14, .15, 1 },
    accent = { .23, .51, .96, 1 }, border = { .1, .17, .26, .86 }, borderSoft = { .09, .15, .23, .72 } }
T.navIconGrid = { home = { 0, 0 }, gameplay = { 7, 1 } }
T.navIconColors = { home = { 1 }, gameplay = { 2 }, profiles = { 3 } }
T.Font = function(parent, template, text) local fs = Widget("FontString"); fs.text = text; return fs end
T.Button = function(parent, text)
    local b = Widget("Button")
    b.text, b.parent = text, parent
    b._msuf2Label = T.Font(b, nil, text)
    if parent then
        parent._testButtons = parent._testButtons or {}
        parent._testButtons[#parent._testButtons + 1] = b
    end
    return b
end
T.Panel = function() return Widget("Panel") end
T.ApplySurface = function() end
T.CenterButtonLabel = function() end
T.SelectTab = function(button, on) button:SetActive(on) end
M.navItems = {
    { key = "home", label = "Dashboard" },
    { title = "Frames", id = "frames" }, { key = "uf_player", label = "Unitframes", group = "frames" },
    { title = "Combat", id = "combat" }, { title = "Interface", id = "interface" },
    { title = "Style", id = "style" }, { key = "opt_colors", label = "Colors", group = "style" },
    { title = "General", id = "general" }, { key = "gameplay", label = "Gameplay", group = "general" },
    { key = "opt_misc", label = "Miscellaneous", group = "general" },
    { key = "profiles", label = "Profiles", group = "general" },
}
-- MSUF's shared Copy To popup; the stub keeps the page's options for the checks below.
local copyPopups = {}
M.UnitSectionsShared = { MakeScopeCopyPopup = function(button, opts)
    local api = { button = button, opts = opts }
    function api.Show() api.shown = true end
    function api.Hide() api.shown = false end
    function api.Refresh() api.refreshed = (api.refreshed or 0) + 1 end
    copyPopups[#copyPopups + 1] = api
    return api
end }
M.navPrimaryForKey = { home = "home", profiles = "profiles" }
M.ALIASES = { meter = "opt_bars" }
-- A font choice as both hosts list it: fontKey and fontPath are what a dropdown row draws its face from.
M.GlobalPage = { FontValues = function()
    return { { value = "Expressway", text = "Expressway", fontKey = "EXPRESSWAY", fontPath = "Expressway" } }
end }
M.StatusBarTextureItems = function(follow) return { { value = "", text = follow }, { value = "Flat", text = "Flat" } } end
M.RegisterPage = function(key, spec) M.pages[key] = spec end
M.ControlMeta = function(page, domain, path, classification, exact)
    local meta = { controlId = "menu2." .. page .. "." .. path, classification = classification }
    for k, v in pairs(exact or {}) do meta[k] = v end
    return meta
end
local previewControls, registeredControls = {}, {}
M.RegisterControlMetadata = function(widget, meta, label)
    widget.registeredLabel = label
    if meta and meta.prepareExactSearchTarget and meta.searchPrepareKind and meta.searchPrepareValue then
        widget._msuf2ExactTargetKinds = { [meta.searchPrepareKind] = true }
        widget._msuf2ExactTargetContracts = { [meta.searchPrepareKind] = { [meta.searchPrepareValue] = true } }
        widget._msuf2PrepareExactSearchTarget = meta.prepareExactSearchTarget
    end
    if meta and meta.controlId then
        registeredControls[meta.controlId] = widget
        widget.registeredMeta = meta
    end
    if meta and meta.controlId and meta.controlId:find("%.preview%.") then previewControls[meta.controlId] = widget end
end

-- Find the actual control for this key, including a palette pinned beside Layer.
local function HomesColorControl(mod, key)
    local ui = mod.nav.ui
    local panel = mod.allSettings.Current(ui)
    local row = panel and panel.rowByKey[key]
    if row then
        if row.spec and row.spec.editor == "healthTint" then return row.widgets[2], true end
        return row.frame
    end
    for i = 0, panel and #panel.order or 0 do
        local group = i == 0 and ui.inspector.headerPalette or panel and panel.order[i]
        local colors = group and group.registry and group.registry.dotColors
        for _, other in ipairs(colors and colors.keys or {}) do
            if other == key then return group.header.colorDots, true end
        end
    end
end

-- Compare cold provider targets with metadata produced by real page builders.
-- This catches nonexistent sections and controls that moved into custom UI.
local function CheckSearchTargets(searchRows, pageContexts, requireReverse)
    local bySetting, byId, sections, indexed = {}, {}, {}, {}
    local function Collect(meta)
        if not meta then return end
        if meta.settingKey then
            local sections = bySetting[meta.settingKey] or {}
            bySetting[meta.settingKey] = sections
            sections[meta.sectionId or false] = meta
        end
        if meta.controlId then byId[meta.controlId] = meta end
    end
    for _, widget in pairs(registeredControls) do Collect(widget.registeredMeta) end
    for _, meta in pairs(M.searchWidgets) do Collect(meta) end
    for pageKey, ctx in pairs(pageContexts) do
        sections[pageKey] = {}
        for _, section in ipairs(ctx.sections) do sections[pageKey][section.sectionId] = true end
        for _, id in ipairs(ctx.qualityOfLifeFeatureOrder or {}) do sections[pageKey][id] = true end
        if ctx.fixedPreview then sections[pageKey][pageKey .. "_preview"] = true end
        if ctx.minimapSections then
            local resolve = optionsNS.HM.GetMissingSectionResolver(ctx.entry)
            for source, group in pairs(ctx.minimapSections.routes) do
                local sectionId = "suite_minimap_" .. source
                assert(resolve(sectionId) == group.body, "minimap section alias did not resolve: " .. source)
                sections[pageKey][sectionId] = true
            end
        end
        for _, widget in ipairs(ctx.widgets) do Collect(rawget(widget, "registeredMeta") or widget.meta) end
    end
    -- Each editor allocates its widgets on demand. Check its resolved search identity
    -- against the independently indexed owning part and group before building that section.
    local editors = {}
    for _, mod in pairs(optionsNS.EditorRegistry.Modules()) do
        if mod.searchHost then
            local pages = editors[mod.page] or {}
            pages[#pages + 1], editors[mod.page] = mod, pages
        end
    end
    local function EditorTarget(row)
        for _, mod in ipairs(editors[row.pageKey] or {}) do
            local destination, focus = mod.searchHost.ResolveTarget(row.pageKey, row)
            local key = mod.hostState.pending
            local part, group = mod.registry.HomeOf(key)
            local entry = key and mod.search.EntryFor(key)
            if part and group and entry and entry.sectionId == mod.registry.SectionId(part, group) then
                local actual = focus and focus.sectionId or entry.sectionId
                if actual == row.sectionId then return { sectionId = actual } end
                -- The host also rewrites older section ids before opening the correct registry home.
                if destination == mod.page and focus and focus.sectionId == entry.sectionId then
                    return { sectionId = row.sectionId }
                end
            elseif key and not entry and mod.registry.PartOf(key) then
                -- Some older shortcuts and host switches were never individual catalog rows. Reveal
                -- the public target and compare the selected part with its declared registry owner.
                local owner = mod.registry.PartOf(key)
                if mod.nav.Reveal(key, { quiet = true }) and select(2, mod.nav.Current()) == owner.key then
                    return { sectionId = row.sectionId }
                end
            elseif destination == "opt_fonts" and focus and focus.sectionId then
                return { sectionId = row.sectionId }
            end
        end
    end
    local checked = 0
    for _, row in ipairs(searchRows) do
        if pageContexts[row.pageKey] then
            local target = row.controlId or row.settingKey
            if target then
                local matches = bySetting[row.settingKey]
                local actual = row.controlId and byId[row.controlId]
                    or matches and matches[row.sectionId or false]
                if not actual and row.kind == "color" and row.pageKey == "suite_nameplates" then
                    local section = (row.sectionId or ""):match("^suite_nameplates_(.+)$")
                    actual = section and byId["menu2.suite_nameplates.nameplates." .. section .. ".colors"]
                    local item = row.settingKey and row.settingKey:match("^msufsuite%.nameplates%.(.+ExtraText%a+)Color$")
                    if not actual and item then actual = byId["menu2.suite_nameplates.nameplates." .. item .. ".colors"] end
                end
                local destination, focus = optionsNS.NameplateFonts.TargetForSetting(row.settingKey)
                local movedToFonts = destination == "opt_fonts" and focus.sectionId == "opt_fonts_nameplate_text"
                    and pageContexts.suite_nameplates and pageContexts.suite_nameplates.nameplateTypography[row.settingKey]
                if movedToFonts then actual = { sectionId = row.sectionId } end
                if not actual or actual.sectionId ~= row.sectionId then actual = EditorTarget(row) or actual end
                local barChip = row.controlId and (row.controlId:match("%.bar%d+%.manage$") or row.controlId:match("%.bar%d+%.duplicate$"))
                if row.pageKey == "suite_dataTexts" and (row.editorAction or barChip) and row.sectionId then
                    local part, _, scope = optionsNS.DataTextsRegistry.LegacyTarget(row.sectionId)
                    if scope and scope.bar then
                        local mod = optionsNS.EditorRegistry.Module("dataTexts")
                        local tab = "bar" .. scope.bar
                        assert(part == "bar" and mod.nav.SelectPart(part, { kind = tab, tab = "basics" }))
                        local action = row.controlId and registeredControls[row.controlId]
                        if action or row.settingKey == "msufsuite.dataTexts." .. tab .. "Enabled"
                                and mod.registry.PartOf(tab .. "Enabled") == mod.registry.Part(part) then
                            actual = { sectionId = row.sectionId }
                        end
                    end
                end
                if not actual and row.sectionId then
                    local ctx = pageContexts[row.pageKey]
                    local resolve = ctx.entry and optionsNS.HM.GetMissingSectionResolver(ctx.entry)
                    current = ctx
                    if resolve and resolve(row.sectionId) then
                        for _, meta in pairs(M.searchWidgets) do Collect(meta) end
                        local matches = bySetting[row.settingKey]
                        local widget = row.controlId and registeredControls[row.controlId]
                        actual = widget and widget.registeredMeta or matches and matches[row.sectionId]
                        if not actual and row.settingKey then
                            for _, control in ipairs(ctx.widgets) do
                                local meta = rawget(control, "registeredMeta") or rawget(control, "meta")
                                if meta and meta.settingKey == row.settingKey and meta.sectionId == row.sectionId then
                                    actual = meta
                                    break
                                end
                            end
                        end
                    end
                end
                if not actual or actual.sectionId ~= row.sectionId then
                    for _, resolve in pairs(M.searchResolvers) do
                        local page, focus = resolve(row.pageKey, row)
                        if page and focus then
                            local ctx = pageContexts[page]
                            current = ctx
                            local reveal = ctx and ctx.entry and optionsNS.HM.GetMissingSectionResolver(ctx.entry)
                            local landed = reveal and focus.sectionId and reveal(focus.sectionId)
                            local options = bySetting[focus.settingKey]
                            local widget = focus.controlId and registeredControls[focus.controlId]
                            local mapped = widget and widget.registeredMeta or options and options[focus.sectionId or false]
                            if mapped and (mapped.sectionId == focus.sectionId or landed or not focus.sectionId) then
                                actual = { sectionId = row.sectionId }
                                break
                            end
                            if landed and not focus.controlId and not focus.settingKey then
                                local mod = optionsNS.EditorRegistry.Modules()[row.suiteModuleId]
                                local state = mod and mod.hostState.landed
                                local key = state and state.key
                                local part = key and mod.registry.PartOf(key)
                                local selected = mod and select(2, mod.nav.Current())
                                local record = key and mod.registry.Setting(key)
                                local rule = key and mod.rows.Rule(key)
                                local chip = part and mod.nav.ui.inspector.chips and mod.nav.ui.inspector.chips.colors
                                local homes = mod and optionsNS.EditorHomes and optionsNS.EditorHomes.Of(mod)
                                local control = homes and part and HomesColorControl(mod, key)
                                local foundColor = part and selected == part.key and (record.color or rule and rule.color)
                                    and (not homes and chip and chip:IsShown() or control and control:IsVisible())
                                local allBars = row.pageKey == "suite_dataTexts" and target:match("%.bar%d+%.shared$")
                                    and mod and mod.nav.Current() == "allBars" and selected == "bar"
                                if foundColor or allBars then actual = { sectionId = row.sectionId }; break end
                            end
                        end
                    end
                end
                assert(actual, "cold search target has no built control: " .. target)
                assert(actual.sectionId == row.sectionId,
                    "cold search target points to the wrong section: " .. target .. " expected=" .. tostring(row.sectionId) .. " actual=" .. tostring(actual.sectionId))
                if row.settingKey then indexed[row.settingKey] = true end
                checked = checked + 1
            end
            if row.sectionId then
                if not sections[row.pageKey][row.sectionId] then
                    local ctx = pageContexts[row.pageKey]
                    local resolve = ctx.entry and optionsNS.HM.GetMissingSectionResolver(ctx.entry)
                    local target = resolve and resolve(row.sectionId)
                    assert(target, "cold search target has no built section: " .. row.sectionId)
                    sections[row.pageKey][row.sectionId] = true
                end
                assert(sections[row.pageKey][row.sectionId],
                    "cold search target has no built section: " .. row.sectionId)
            end
        end
    end
    if requireReverse then
        for _, ctx in pairs(pageContexts) do
            for _, widget in ipairs(ctx.widgets) do
                local key = widget.meta and widget.meta.settingKey
                assert(not key or indexed[key], "built setting has no cold search target: " .. tostring(key))
            end
        end
    end
    return checked
end
M.searchWidgets, M.searchResolvers = {}, {}
M.RegisterSearchTargetResolver = function(name, resolve) M.searchResolvers[name] = resolve end
M.RegisterSearchWidget = function(widget, meta)
    assert(widget and type(meta) == "table" and type(meta.pageKey) == "string")
    widget.searchMeta = meta
    M.searchWidgets[widget] = meta
    return widget
end
M.AddTooltip = function(widget, title, body, opts)
    assert(widget)
    widget.tooltip = { title = title, body = body, options = opts }
    return widget
end
M.SelectPage = function(key) M.selectedPage = key end
local current
M.rebuiltViews, M.invalidations = {}, {}
M.RebuildPageKeepingScroll = function(key)
    assert(current and key == current.key and key == M.activeKey, "rebuilt the wrong menu page")
    M.rebuiltViews[#M.rebuiltViews + 1] = M.pages[key].variantKey(key)
    return true
end
M.InvalidatePage = function(key)
    M.invalidations[key] = (M.invalidations[key] or 0) + 1
end
M.TrackRefresh = function(ctx, fn) ctx.refreshers[#ctx.refreshers + 1] = fn end
M.RequestRefresh = function()
    if current then for _, fn in ipairs(current.refreshers) do fn() end end
end
local function Bind(ctx, widget, get, set, meta, label)
    widget.get, widget.set, widget.meta, widget.label = get, set, meta, label
    if ctx.key == "suite_actionbars" or ctx.key == "suite_hud" then widget._msuf2SearchMeta = { label = label } end
    ctx.widgets[#ctx.widgets + 1] = widget
    return widget
end
M.BindSwitchAt = function(ctx, parent, label, x, y, w, get, set, meta)
    local switch = Widget("Switch")
    switch._msuf2Label, switch._msuf2LabelHit = Widget("FontString"), Widget("Button")
    switch._msuf2Label.parent, switch._msuf2LabelHit.parent = parent, parent
    return Bind(ctx, switch, get, set, meta, label)
end
M.BindBoolWidget = function(ctx, widget, get, set, meta) return Bind(ctx, widget, get, set, meta, widget.label) end
M.BindSliderAt = function(ctx, parent, label, _, _, low, high, step, _, get, set)
    local slider = Widget("Slider")
    slider.parent, slider.low, slider.high, slider.step = parent, low, high, step
    return Bind(ctx, slider, get, set, nil, label)
end
M.BindToggleAt = function(ctx, parent, label, x, y, width, get, set, meta)
    local toggle = W.SwitchAt(parent, label, x, y, width)
    return Bind(ctx, toggle, get, set, meta, label)
end
M.BindDropdownAt = function(ctx, parent, label, x, y, values, w, get, set, meta)
    local dropdown = Widget("Dropdown")
    dropdown._msuf2Title = Widget("FontString")
    dropdown.values = values
    dropdown:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 24)
    return Bind(ctx, dropdown, get, set, meta, label)
end
M.BindTextInputAt = function(ctx, parent, label, x, y, w, get, set, blur, meta)
    local box = Widget("EditBox")
    function box:SetMaxBytes(value) self.maxBytes = value end
    function box:SetMaxLetters(value) self.maxLetters = value end
    return Bind(ctx, box, get, set, meta, label)
end
M.BindDropdownWidget = function(ctx, widget, get, set, meta) return Bind(ctx, widget, get, set, meta, widget.label) end
W.Dropdown = function(parent, label, values)
    local dropdown = Widget("Dropdown")
    dropdown.parent, dropdown.label, dropdown.values = parent, label, values
    return dropdown
end
W.SwitchAt = function(parent, label)
    local switch = Widget("Switch")
    switch.parent, switch.text = parent, Widget("FontString")
    switch.text:SetText(label)
    return switch
end
W.MoveWidget = function() end
-- The scope bar's rows: buttons wrap at maxRight (Menu2 measures before it builds).
local function ScopeRows(values, opts, place)
    local startX, y = opts.startX or 16, opts.centerY or -28
    local x, maxRight = startX, opts.maxRight or opts.width or 720
    for index, item in ipairs(values) do
        local width = item.width or math.max(44, #(item.text or "") * 7 + 16)
        if x > startX and x + width > maxRight then x, y = startX, y - 30 end
        if place then place(index, item, x, y) end
        x = x + width + 8
    end
    return { bottomY = y - 12 }
end
W.MeasureScopeOverrideBar = function(values, opts) return ScopeRows(values, opts) end
W.ScopeOverrideBar = function(ctx, parent, opts)
    local bar = Widget("ScopeOverrideBar")
    bar.values, bar.buttons, bar.label = opts.values, {}, Widget("FontString")
    local metrics = ScopeRows(opts.values, opts, function(index, item)
        local button = Widget("Button")
        button.text, button.value = item.text, item.value
        button:SetScript("OnClick", function() bar:SetValue(item.value) end)
        bar.buttons[index] = button
    end)
    function bar:GetLayoutMetrics() return metrics end
    function bar:SetValue(value)
        if opts.getValue() ~= value then opts.setValue(value) end
        self.value = opts.getValue()
    end
    M.TrackRefresh(ctx, function() bar:SetValue(opts.getValue()) end)
    return bar
end
W.Segment = function(parent, _, values, width)
    local segment = Widget("Segment")
    segment.parent, segment.values, segment.buttons = parent, values, {}
    segment:SetSize(width, 26)
    for i, item in ipairs(values) do
        local button = Widget("Button")
        button.parent, button.value = segment, item.value
        button:SetText(item.text)
        segment.buttons[i] = button
    end
    return segment
end
M.BindSegment = function(ctx, segment, get, set, meta)
    segment.meta = meta
    for _, button in ipairs(segment.buttons) do
        button:SetScript("OnClick", function()
            set(button.value)
            segment:SetValue(get())
        end)
    end
    M.TrackRefresh(ctx, function() segment:SetValue(get()) end)
end
W.SegmentTabs = function(ctx, parent, opts)
    local segment = Widget("SegmentTabs")
    segment.values = opts.values
    segment._msuf2Title = Widget("FontString")
    segment:SetPoint("TOPLEFT", parent, "TOPLEFT", opts.x or 0, (opts.y or 0) - 24)
    local function Refresh()
        local tab = opts.get and opts.get() or opts.defaultTab
        for key, panel in pairs(opts.frames) do panel:SetShown(key == tab) end
        segment:SetValue(tab)
        if opts.afterRefresh then opts.afterRefresh(tab) end
    end
    function segment:Choose(tab) opts.set(tab); Refresh() end
    ctx.tabControls = ctx.tabControls or {}
    ctx.tabControls[#ctx.tabControls + 1] = { segment = segment, frames = opts.frames, sectionId = parent.sectionId }
    M.TrackRefresh(ctx, Refresh)
    return segment, Refresh, function() return opts.get() end, function(tab) segment:Choose(tab) end
end
W.BoolAt = function(parent, label, x, y, width)
    local widget = Widget("CheckButton")
    widget.parent, widget.label = parent, label
    widget:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    widget:SetWidth(width)
    return widget
end
W.ToggleAt = function(parent, label, x, y, width)
    local widget = W.BoolAt(parent, label, x, y, width)
    widget._msuf2Label = Widget("FontString")
    widget._msuf2Label.parent = parent
    widget._msuf2Label:SetText(label)
    return widget
end
W.ControlCard = function() return Widget("Card") end
W.SectionSwitch = function(section, label)
    local widget = Widget("Switch")
    widget.label = label
    section.headerSwitch = widget
    local entry = section._msuf2CollapsibleEntry
    if entry then widget.parent, entry.featureSwitch = entry.header, widget end
    return widget
end
W.AttachContextColorShortcut = function(section, opts)
    local shortcut = Widget("ColorShortcut")
    shortcut.options = opts
    section.colorShortcut = shortcut
    if current then
        current.colorShortcuts = current.colorShortcuts or {}
        current.colorShortcuts[#current.colorShortcuts + 1] = shortcut
    end
    return shortcut
end
W.WireDisabledReason = function(widget) widget.motionScriptsWhileDisabled = true end
W.SetControlDisabledReason = function(widget, reason) widget.disabledReason = reason end
W.SetControlEnabled = function(widget, enabled) widget.enabled = enabled and true or false end
W.SetControlShown = function(widget, shown)
    widget:SetShown(shown)
    for _, key in ipairs({ "_msuf2Title", "_msuf2Label", "_msuf2LabelHit" }) do
        if widget[key] then widget[key]:SetShown(shown) end
    end
end
W.SetCollapsibleSummary = function(body, text)
    body.summary = text
    body._msuf2CollapsibleEntry._msuf2UXSummary = true
end
W.SettingsRows = function(ctx, parent, spec)
    local controls, list, y = {}, {}, spec.y
    for _, row in ipairs(spec.rows) do
        -- Check at creation so later lazy sections and tab switches cannot escape the inventory.
        if row.kind == "color" and ctx.key ~= "opt_colors" then
            local mob = ctx.key == "suite_nameplates" and row.id and row.id:match("(%u%l+)Color$")
            local grid = mob and (" Boss Miniboss Caster Melee Trivial Quest "):find(" " .. mob .. " ", 1, true)
            assert(grid or ctx.key == "suite_skin" and row.id and row.id:find("skin:", 1, true),
                tostring(ctx.key) .. " has a loose color row: " .. tostring(row.id))
        end
        local widget
        if row.kind == "segment" then
            local values = type(row.values) == "function" and row.values() or row.values
            widget = W.Segment(parent, row.label, values, row.width or spec.width)
            M.BindSegment(ctx, widget, row.get, row.set, row)
        else
            widget = Widget(row.kind)
        end
        Bind(ctx, widget, row.get, row.set, row, row.label)
        widget.rowKind, widget.row = row.kind, row
        widget.parent = parent
        if row.kind == "slider" then
            widget._msuf2Title = Widget("FontString")
            widget._msuf2Title.parent, widget._msuf2Title.text = parent, row.label
        end
        controls[row.id] = widget
        list[#list + 1] = widget
        y = y - 40
    end
    -- Menu2 returns the controls by id and in row order.
    return { controls = controls, list = list, bottomY = y }
end
W.RoleButton = function(parent, text, role)
    local button = Widget("RoleButton")
    button.text, button.role, button.parent = text, role, parent
    return button
end
T.RoleButton = W.RoleButton
FCF_CanOpenNewWindow = function() return true end
W.PageBuilder = function(ctx)
    ctx.wrapper = ctx.wrapper or Widget("Frame")
    local b = { width = ctx.width, parent = ctx.wrapper, x = ctx._msuf2ContentX or 0,
        y = -12 - (ctx._msuf2TopInset or 0), collapsibles = {}, layoutEntries = {} }
    function b:Header() ctx.headers = (ctx.headers or 0) + 1 end
    function b:RequestRelayoutCollapsibles() self:RelayoutCollapsibles() end
    function b:RelayoutCollapsibles()
        self.relayouts = (self.relayouts or 0) + 1
        local y = self._collapsibleStartY or -12
        for _, entry in ipairs(#self.layoutEntries > 0 and self.layoutEntries or self.collapsibles) do
            local frame = entry.kind == "section" and entry.frame or entry.outer
            local height = entry.kind == "section" and frame:GetHeight()
                or 32 + (entry.open and entry.body:GetHeight() or 0)
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x, y)
            frame:SetHeight(height)
            y = y - height - (entry.gap or 8)
        end
        self.y = y
        if ctx.SetContentHeight then ctx:SetContentHeight(-y + 42) end
    end
    -- Menu2's plain section (every editor page's shell, Menu/EditorShell.lua).
    function b:Section(title, height)
        local body = Widget("Panel")
        body.title, body.parent = Widget("FontString"), ctx.wrapper
        body._msuf2Width = ctx.width
        body:SetHeight(height)
        self.y = self.y - height - 12
        if ctx.key == "suite_dataTexts" then ctx.pageItems[#ctx.pageItems + 1] = body end
        return body
    end
    function b:CollapsibleSection(id, title, _, defaultOpen)
        local body, outer, header = Widget("Section"), Widget("SectionOuter"), Widget("SectionHeader")
        body.sectionId, body.title, body.defaultOpen = id, title, defaultOpen
        body._msuf2Width, body.parent = ctx.width, ctx.category and outer or ctx.wrapper
        outer.parent, header.parent = ctx.wrapper, outer
        if ctx.category then body:SetPoint("TOPLEFT", outer, "TOPLEFT", 0, -32) end
        local entry = { kind = "collapsible", label = Widget("FontString"), body = body, builder = self,
            open = defaultOpen == true, outer = outer, header = header }
        body._msuf2CollapsibleEntry = entry
        self._collapsibleStartY = self._collapsibleStartY or self.y
        self.collapsibles[#self.collapsibles + 1] = entry
        self.layoutEntries[#self.layoutEntries + 1] = entry
        if ctx.category or ctx.key == "suite_dataTexts" then body:SetShown(entry.open) end
        function entry.SetOpenByUser(open)
            entry.open = open == true
            body:SetShown(entry.open)
            if entry.open and entry._msuf2EnsureContent then entry._msuf2EnsureContent() end
            b:RelayoutCollapsibles()
        end
        entry.SetOpenImmediate = entry.SetOpenByUser -- This host double has no click animation.
        header:SetScript("OnClick", function() entry.SetOpenByUser(not entry.open) end)
        if ctx.entry then ctx.entry.sections[id] = body end
        ctx.sections[#ctx.sections + 1] = body
        ctx.pageItems[#ctx.pageItems + 1] = id
        return body
    end
    function b:FinishSection(body)
        body.finished = true
        body:SetHeight(-(body._msuf2CursorY or -80) + 12)
        if ctx.category then self:RelayoutCollapsibles()
        elseif ctx.SetContentHeight then ctx:SetContentHeight(body:GetHeight() + 48) end
    end
    -- QoL categories exercise the host's actual shell/content lifecycle;
    -- the general fixture below also tests the eager fallback for other pages.
    if ctx.category then
        function b:LazyCollapsibleSection(id, title, height, open, build, opts)
            local body = self:CollapsibleSection(id, title, height, open)
            local entry = body._msuf2CollapsibleEntry
            if opts and opts.shell then opts.shell(body, entry) end
            entry._msuf2EnsureContent = function()
                if not entry.contentBuilt then entry.contentBuilt = true; build(body, entry) end
                return true
            end
            return body
        end
    end
    return b
end
W.EnsureSectionContent = function(body)
    local entry = body and body._msuf2CollapsibleEntry
    return not (entry and entry._msuf2EnsureContent) or entry._msuf2EnsureContent()
end
W.FocusCollapsibleSection = function(body)
    local entry = body and body._msuf2CollapsibleEntry
    if entry then entry.SetOpenByUser(true) end
    return entry ~= nil
end
W.FixedPreviewSection = function(ctx, b, spec)
    local section, toolbar, record = Widget("FixedPreview"), Widget("Toolbar"), {}
    local height = math.min(180, spec.height or 180)
    section:SetSize(ctx.width, height)
    record.heightResolver = function() return section._msuf2FixedPreviewActiveHeight or height end
    section._msuf2Width = ctx.width
    section.title = Widget("FontString")
    ctx.fixedPreviews = ctx.fixedPreviews or {}
    ctx.fixedPreviews[#ctx.fixedPreviews + 1] = { section = section, toolbar = toolbar, record = record }
    ctx.fixedPreview = ctx.fixedPreviews[1]
    ctx.pageItems[#ctx.pageItems + 1] = "fixed-preview"
    return section, toolbar, record
end
function W.ActivateFixedPreviews(ctx)
    for _, fixed in ipairs(ctx.fixedPreviews or {}) do
        if fixed.record.onActivate then fixed.record.onActivate() end
    end
end
W.AttachFixedPreviewExpander = function(section, toolbar, box, opts)
    local expander = { section = section, toolbar = toolbar, box = box, opts = opts }
    function expander:Open()
        self.expanded = true
        box:ApplyCompactPreviewPresentation(false)
        return true
    end
    function expander:Close()
        self.expanded = false
        box:ApplyCompactPreviewPresentation(true)
        return true
    end
    -- Menu2 lays the open preview out again (a fill or a window resize).
    function expander:Relayout()
        box:ApplyCompactPreviewPresentation(not self.expanded)
    end
    section.expander = expander
    return expander
end

-- Capabilities the catalogs probe, so every module counts as available.
SecureHandlerExecute, SecureHandlerSetFrameRef, RegisterStateDriver =
    function() end, function() end, function() end
C_Secrets = { ShouldAurasBeSecret = function() return false end }
C_UnitAuras = C_UnitAuras or {}
C_DamageMeter = { GetCombatSessionFromType = function() end }
Enum = { DamageMeterType = { DamageDone = 0 }, SpellBookSpellBank = { Player = 0 }, UITextureSliceMode = { Stretched = 0 },
    StatusBarInterpolation = { Immediate = 0, ExponentialEaseOut = 1 },
    GameRule = { PersonalResourceDisplayDisabled = 5 } }
PowerBarColor = { MANA = { r = 0.1, g = 0.4, b = 1 } }
EventRegistry = { callbacks = {} }
function EventRegistry:RegisterCallback(event, callback, owner)
    self.callbacks[event] = self.callbacks[event] or {}
    self.callbacks[event][owner] = callback
end
function EventRegistry:UnregisterCallback(event, owner)
    if self.callbacks[event] then self.callbacks[event][owner] = nil end
end
C_SpellBook = { IsSpellKnown = function() return true end, IsSpellInSpellBook = function() return true end,
    GetNumSpellBookSkillLines = function() return 0 end }
issecretvalue = function(value) return actionPreview.secret ~= nil and rawequal(value, actionPreview.secret) end
Minimap = { SetMaskTexture = function() end }
C_EventUtils = { IsEventValid = function() return true end }
-- The client's pixel helper (the caption painter, MSUF_Suite/Core/WindowCaption.lua).
PixelUtil = PixelUtil or { GetPixelToUIUnitFactor = function() return 1 end,
    GetNearestPixelSize = function(size, scale, minimum) return math.max(minimum or 0, math.floor(size * scale + .5)) / scale end }
-- The client's timers: callbacks wait for the next frame (RunFrames); a check that counts or forbids
-- timers swaps in its own C_Timer and restores this one.
local frameQueue = {}
local function Timer(fn)
    local timer = { callback = fn }
    function timer:Cancel() self.cancelled = true end
    frameQueue[#frameQueue + 1] = function() if not timer.cancelled then fn(timer) end end
    return timer
end
C_Timer = {
    After = function(_, fn) Timer(fn) end,
    NewTimer = function(_, fn) return Timer(fn) end,
    NewTicker = function(_, fn) return Timer(fn) end,
}
local function RunFrames()
    while frameQueue[1] do table.remove(frameQueue, 1)() end
end
-- The chat colors the Chat editor's sample lines read (empty: the preview's fallbacks).
ChatTypeInfo = ChatTypeInfo or {}
-- Blizzard's main chat window (the Chat preview reads where Blizzard keeps it).
ChatFrame1 = ChatFrame1 or Widget("ChatFrame")
-- An item the client has not cached has no name yet (the sample's link falls back to its own).
C_Item = C_Item or { GetItemNameByID = function() return nil end, GetItemIconByID = function() return nil end }
C_Spell = C_Spell or { GetSpellName = function() return nil end, GetSpellTexture = function() return 134400 end }
RAID_CLASS_COLORS = RAID_CLASS_COLORS or { MAGE = { r = .25, g = .78, b = .92 }, PRIEST = { r = 1, g = 1, b = 1 },
    WARRIOR = { r = .78, g = .61, b = .43 }, HUNTER = { r = .67, g = .83, b = .45 }, ROGUE = { r = 1, g = .96, b = .41 } }
GetClassAtlas = GetClassAtlas or function(class) return "classicon-" .. tostring(class):lower() end

-- Boot the suite core as the client would, then attach the menu.
LoadTOC("MSUF_Suite", {})
local Suite = assert(MSUFSuite)
local S = Suite.Suite
Suite.Database.Initialize(nil)
S.Start()
if not SUITE_OPTIONS_FIXTURE and flavor == "Mainline" then
    -- The 6.5 host accepts these Suite sections as page tails.
    local function HostPage(ctx)
        ctx._msuf2PageBuilders = { W.PageBuilder(ctx) }
    end
    M.pages.opt_fonts = { title = "Fonts", build = HostPage }
    M.pages.opt_bars = { title = "Bars", build = HostPage }
    M.pages.opt_castbar = { title = "Castbars", build = HostPage }
    M.ResetPageToDefaults = function() return false end
    M.BuildPageResetWarning = function() end
end
local globalsBefore = {}
for k in pairs(_G) do globalsBefore[k] = true end
assert(Suite.Menu.Attach(), "suite menu did not attach")
assert(Suite.Menu.attached == true)
assert(historyProvider and Suite.Options.BuildColorsCategory, "Suite did not register MSUF history and colors")
for k in pairs(_G) do assert(globalsBefore[k], "options addon created global " .. tostring(k)) end
-- suite_options_pages_contract.lua reuses this client and menu fixture.
if SUITE_OPTIONS_FIXTURE then
    return { M = M, W = W, T = T, S = S, Suite = Suite, optionsNS = optionsNS, L = L, Widget = Widget,
        actionPreview = actionPreview, registeredControls = registeredControls,
        SetCurrent = function(ctx) current = ctx end }
end
do
    local db, target = Suite.DB.suite, {}
    local states = db.moduleState
    db.moduleState = nil
    optionsNS.BindColorState(target, "minimap", "infoDifficultyBoxColor", nil, function() return true end)
    local saved = assert(target.captureState())
    assert(db.moduleState == nil, "opening a color picker created module state")
    target.restoreState(saved)
    assert(db.moduleState == nil, "canceling an untouched color picker created module state")
    db.moduleState = states
end
-- The first action after a cold options attach must also offer the reload.
do
    local previousConfirm, previousHide, previous = S.Confirm, S.HideQuestion, S.Config("objectives").enabled
    local asked, hidden = 0, nil
    S.Confirm = function() asked = asked + 1 end
    S.HideQuestion = function(key) hidden = key end
    assert(optionsNS.Set("objectives", "enabled", not previous) and asked == 1,
        "the first tracker switch after a cold menu attach missed its reload prompt")
    assert(S.Set("objectives", "enabled", previous))
    assert(asked == 1 and hidden == "options:quest-tracker-reload", "returning to the loaded tracker left its prompt open")
    S.Confirm, S.HideQuestion = previousConfirm, previousHide
end
-- Exercise the actual Edit Mode callback through the core menu bridge, including
-- a cold page and repeated jumps across the refactored categories and tabs.
do (function()
    local previousOpen, previousFocus, previousCache = MSUF2_Open, W.FocusCollapsibleSection, M.cache
    local previousAPI, previousCurrent = MSUF_EditModeAPI, current
    local previousBridge = M.SearchBridge
    local previousPrint = Suite.Print
    local records, contexts, ctx, focused = {}, {}, nil, nil
    MSUF_EditModeAPI = { RegisterElement = function(owner, record) records[owner] = record; return true end }
    local movers = setmetatable({ Text = Suite.Text }, { __index = S })
    assert(loadfile(root .. "/MSUF_Suite_Modules/EditMode.lua"))("MSUF_Suite_Modules", { NS = Suite, Suite = movers })
    M.cache = {}
    MSUF2_Open = function(page)
        assert(M.pages[page], "mover opened an unregistered page")
        ctx = contexts[page]
        if not ctx then
            ctx = { key = page, width = 720, refreshers = {}, widgets = {}, sections = {},
                pageItems = {}, entry = { sections = {} } }
            current = ctx
            M.pages[page].build(ctx)
            M.cache[page], contexts[page] = ctx.entry, ctx
        end
        return true
    end
    W.FocusCollapsibleSection = function(section)
        if section and section._msuf2CollapsibleEntry then section._msuf2CollapsibleEntry.SetOpenByUser(true) end
        assert(section and section:IsShown(), "mover target is not a visible detail panel")
        focused = section
        return true
    end
    M.SearchBridge = { OpenSearchTarget = function(page, query, fallback, anchor, route)
        assert(page == ctx.key and query == "" and fallback == nil
            and type(route) == "table" and next(route) == nil,
            "Edit Mode details must use their frame directly, without a text search or setting change")
        return true, true, W.FocusCollapsibleSection(anchor)
    end }
    local targets = {
        { "combatStatsHUD", "combat", "secondary_stats" },
        { "durabilityAlert", "warning", "durability_warning" },
        { "xpBar", "experience", "xp_bar" },
        { "actionTracker", "actions", "action_tracker" },
        { "battleRes", "charges", "battle_res" },
        { "groupBloodlust", "lockout", "bloodlust_lockout" },
        { "innervateCue", "alert", "innervate_cue" },
        { "combatPetStatus", "warning", "pet_status" },
        { "combatMovementCue", "combat", "movement_cue" },
        { "burningRushCue", "combat", "burning_rush_cue" },
        { "battlegroundTimers", "timers", "battleground_timers" },
        { "igniteTracker", "cue", "ignite_tracker" },
        { "powershiftPreview", "cue", "powershift_preview" },
        { "totemSets", "sets", "totem_sets" },
        { "skyriding", "flight", "flight_hud" },
    }
    for i = #targets, 1, -1 do
        local id = targets[i][1]
        if optionsNS.QoLOwners.PageFor(id) and not optionsNS.Available(id) then table.remove(targets, i)
        -- The HUD page's displays are editor tabs there (pattern v2); suite_hud_basics_view_contract
        -- checks their Edit Mode route on the real host.
        elseif optionsNS.QoLOwners.PageFor(id) == "suite_hud" then table.remove(targets, i) end
    end
    for _, target in ipairs(targets) do
        assert(movers.RegisterOwnedMover(target[1], target[2], { quickPosition = false,
            label = target[1], getFrame = function() end }))
    end
    for pass = 1, 2 do
        for _, target in ipairs(targets) do
            focused = nil
            local record = records["MSUFSuite." .. target[1]]
            assert(record.openSettings() == true, "Edit Mode settings failed: " .. target[1])
            assert(ctx.key == optionsNS.QoLView.GetFeaturePage(optionsNS.QoLView.FindFeature(target[1])), "wrong mover destination")
            local row = assert(ctx.qualityOfLifeFeatureRows["suite_qualityOfLife_" .. target[1] .. "_" .. target[3]])
            assert(row.details and focused == row.details and row.details.shown and row.body._msuf2CollapsibleEntry.open,
                "Edit Mode did not reveal the exact feature: " .. target[1])
            assert(ctx.entry.qualityOfLifeView.selected == row.category
                and ctx.entry.qualityOfLifeView.panels[row.category].frame:IsShown(),
                "Edit Mode did not select the feature's category: " .. target[1])
            row.reveal(false)
            assert(not row.details:IsShown(), "closing a feature left its details visible")
        end
    end
    Suite.Print = function() end
    assert(MSUF2_Open(optionsNS.QoLView.GetFeaturePage(optionsNS.QoLView.FindFeature("combatStatsHUD"))))
    local resolve = ctx.entry._msuf2ResolveMissingSection
    ctx.entry._msuf2ResolveMissingSection = function() return nil end
    assert(records["MSUFSuite.combatStatsHUD"].openSettings() == false,
        "Edit Mode reported success for a missing feature target")
    ctx.entry._msuf2ResolveMissingSection = resolve
    MSUF2_Open = function() return false end
    assert(records["MSUFSuite.combatStatsHUD"].openSettings() == false,
        "Edit Mode reported success when the host could not open")
    MSUF2_Open = previousOpen
    W.FocusCollapsibleSection, M.cache = previousFocus, previousCache
    M.SearchBridge = previousBridge
    MSUF_EditModeAPI, current = previousAPI, previousCurrent
    Suite.Print = previousPrint
end)() end

do
    local previous = current
    local ctx = { key = "suite_bags", width = 720, refreshers = {}, widgets = {}, sections = {},
        pageItems = {}, entry = { sections = {} } }
    current = ctx
    -- The page is the shared editor shell (pattern v2): parts instead of sections. This
    -- fixture's frames cannot host the shell (suite_editor_shell_contract.lua bags and
    -- suite_bags_inspector_contract.lua build it on the real menu); its data and adapter here.
    assert(M.pages.suite_bags and M.pages.suite_bags.build, "the Bags page is not registered")
    local editor = assert(optionsNS.EditorRegistry.Get("bags"), "the Bags page has no editor registry")
    local bankPart = editor.Part("bank")
    assert(bankPart and #editor.GroupsFor(bankPart) > 0,
        "the Bank part must list the bank settings this client has")
    local bags = S.Config("bags")
    do
        -- The reagent bag window part is greyed with the setting that blocks its position
        -- (the parts list names it); navigation never changes the placement.
        local adapter, part = optionsNS.BagsAdapter, editor.Part("reagentWindow")
        local available, gamepad, panel = S.Availability, S.GamepadUI, S.PanelButton
        local enabled, view, merged = bags.enabled, bags.inventoryView, bags.combineReagentBag
        local moved, x, y = bags.reagentWindowMoved, bags.reagentWindowX, bags.reagentWindowY
        local views = Suite.BagsView
        local position = S.catalog.bags.rules.reagentWindowMoved
        S.Availability = function() return true end
        S.GamepadUI = function() return false end
        S.PanelButton = function() return nil end
        bags.enabled, bags.inventoryView, bags.combineReagentBag = true, views.CATEGORIES, false
        bags.reagentWindowMoved, bags.reagentWindowX, bags.reagentWindowY = true, -1084, 1010
        optionsNS.Refresh()
        assert(adapter.Blocker(nil, part) == nil and optionsNS.RuleEnabled("bags", position), "a blocker with no blocker")
        assert(S.Set("bags", "combineReagentBag", true))
        assert(adapter.Blocker(nil, part) == "combineReagentBag" and not optionsNS.RuleEnabled("bags", position),
            "an active merge setting did not block the reagent window part")
        local label = optionsNS.Tr(S.catalog.bags.rules.combineReagentBag.label)
        assert(adapter.ReasonText("combineReagentBag"):find(label, 1, true),
            "the blocked reagent window part does not name the merge setting")
        bags.inventoryView = views.SINGLE
        assert(adapter.Blocker(nil, part) == "inventoryView", "One bag did not name the inventory view first")
        bags.inventoryView, bags.combineReagentBag = views.REAGENT_SECTION, false
        assert(adapter.Blocker(nil, part) == "inventoryView" and not optionsNS.RuleEnabled("bags", position),
            "the reagent section did not block the reagent window part")
        bags.inventoryView = views.BLIZZARD_GRID
        assert(adapter.Blocker(nil, part) == nil and optionsNS.RuleEnabled("bags", position),
            "Blizzard grid treated integration as active")
        bags.inventoryView = views.SINGLE
        S.GamepadUI = function() return true end
        assert(adapter.Blocker(nil, part) == nil and optionsNS.RuleEnabled("bags", position),
            "the Gamepad UI treated integration as active")
        assert(bags.reagentWindowMoved and bags.reagentWindowX == -1084 and bags.reagentWindowY == 1010,
            "the blocker changed the reagent bag placement")
        S.Availability, S.GamepadUI, S.PanelButton = available, gamepad, panel
        bags.enabled, bags.inventoryView, bags.combineReagentBag = enabled, view, merged
        bags.reagentWindowMoved, bags.reagentWindowX, bags.reagentWindowY = moved, x, y
        optionsNS.Refresh()
    end
    -- A part reset restores the part's rows only; the player's custom categories are
    -- data with no row (noControl, keep), so no reset ever touches them.
    local savedCategories, savedColumns = bags.customCategories, bags.inventoryColumns
    bags.customCategories, bags.inventoryColumns = "1|Raid mats|12", 9
    local categories = editor.Setting("customCategories")
    assert(categories and categories.noControl and categories.keep and editor.RowId(categories, "customCategories") == nil,
        "the custom categories became a resettable row")
    local rows = optionsNS.EditorRegistry.Module("bags").rows
    assert(rows.Reset({ "inventoryColumns" }), "the Whole bag window part has no reset")
    assert(S.Config("bags").inventoryColumns == S.catalog.bags.rules.inventoryColumns.default
        and S.Config("bags").customCategories == "1|Raid mats|12",
        "Reset section must keep the player's custom categories")
    bags.customCategories, bags.inventoryColumns = savedCategories, savedColumns
    -- One clear for remembered character gold: DataTexts balances and the Bags history.
    -- It sits on the finance part's currency row (BagsAdapter.Editors.currencyPicker).
    if not registeredControls["menu2.suite_bags.bags.action.clearGold"] then
        local env = { ctx = ctx, controlWidth = 400, sectionId = "suite_bags_finance_currencies" }
        optionsNS.BagsAdapter.Editors.currencyPicker(env, { frame = CreateFrame("Frame"), widgets = {} },
            { keys = { "currencyIDs" } })
    end
    local clear = registeredControls["menu2.suite_bags.bags.action.clearGold"]
    local savedLedger, savedHistory = Suite.RootDB.goldLedger, Suite.RootDB.suiteBagGold
    Suite.RootDB.goldLedger = { alt = { name = "Alt", money = 5 } }
    Suite.RootDB.suiteBagGold = { characters = { alt = { days = {} } } }
    assert(clear and clear.scripts.OnClick, "the Bags page has no Clear saved character gold action")
    -- It cannot be undone: it asks first, and only Yes clears.
    local previousGeneric, previousConfirm, asked = _G.StaticPopup_ShowCustomGenericConfirmation, S.Confirm, nil
    S.Confirm = nil
    _G.StaticPopup_ShowCustomGenericConfirmation = function(data) asked = data end
    clear.scripts.OnClick(clear)
    assert(asked and asked.text_arg1 == optionsNS.Tr(
        "Clear the saved gold balances of all your characters and their gold history? This cannot be undone.")
        and Suite.RootDB.goldLedger ~= nil and Suite.RootDB.suiteBagGold ~= nil,
        "Clear saved character gold cleared without asking")
    asked.callback()
    assert(Suite.RootDB.goldLedger == nil and Suite.RootDB.suiteBagGold == nil,
        "Clear saved character gold must remove the balances and the gold history")
    Suite.RootDB.goldLedger, Suite.RootDB.suiteBagGold = savedLedger, savedHistory
    -- With the runtime installed but not loaded yet, a page on WoW Forever
    -- loads it (out of combat) and asks through S.Confirm and S.ContextMenu,
    -- which show the Suite's own list under the Gamepad UI; Blizzard's dialog
    -- code would run its frame controls manager in the page's call there.
    -- Retail has no Gamepad UI: a page loads nothing for a question there and
    -- keeps Blizzard's dialog and menu, as before.
    local previousLoad, previousContext, previousMenuUtil = C_AddOns.LoadAddOn, S.ContextMenu, _G.MenuUtil
    local runtimeQuestion, runtimeMenu, loaded, blizzardQuestion, blizzardMenu
    S.Confirm, S.ContextMenu = nil, nil
    _G.StaticPopup_ShowCustomGenericConfirmation = function(data) blizzardQuestion = data end
    _G.MenuUtil = { CreateContextMenu = function(owner) blizzardMenu = owner end }
    C_AddOns.LoadAddOn = function(name)
        if name ~= "MSUF_Suite_Modules" then return previousLoad(name) end
        loaded = true
        S.Confirm = function(key, data) runtimeQuestion = { key = key, data = data } end
        S.ContextMenu = function(owner) runtimeMenu = owner end
        return true
    end
    optionsNS.Confirm("probe", "Question?", function() end)
    optionsNS.ContextMenu("owner", function() end)
    if flavor == "Forever" then
        assert(loaded and runtimeQuestion and runtimeQuestion.key == "options:probe"
            and runtimeQuestion.data.text_arg1 == "Question?" and runtimeMenu == "owner"
            and not blizzardQuestion and not blizzardMenu,
            "a Forever page asked through Blizzard's dialog or menu instead of loading the Suite runtime")
    else
        assert(not loaded and blizzardQuestion and blizzardQuestion.text_arg1 == "Question?" and blizzardMenu == "owner",
            "a Retail page loaded the Suite runtime for a question instead of Blizzard's dialog and menu")
    end
    C_AddOns.LoadAddOn, S.ContextMenu, _G.MenuUtil = previousLoad, previousContext, previousMenuUtil
    _G.StaticPopup_ShowCustomGenericConfirmation, S.Confirm = previousGeneric, previousConfirm
    -- OpenAllBags from the page's call would leave the bags' item buttons
    -- tainted: Open bags works through its secure overlay alone.
    -- Open bags is a top bar action of the editor shell; a fixture host without MSUF's
    -- scope bar builds no top bar (suite_bags_inspector_contract checks it on the real menu).
    local open = registeredControls["menu2.suite_bags.bags.action.open"]
    if open then
        local previousOpenAll, bagOpens = _G.OpenAllBags, 0
        _G.OpenAllBags = function() bagOpens = bagOpens + 1 end
        open.scripts.OnClick(open)
        assert(bagOpens == 0, "Open bags ran OpenAllBags from the Suite's call")
        _G.OpenAllBags = previousOpenAll
    end
    -- disabledCategories was read but never written; per-category switches cover it.
    assert(S.catalog.bags.rules.disabledCategories == nil, "the dead disabledCategories setting returned")
    -- The look's choices name its presets; the setting carries no help paragraph under it (HINTS_BRIEF).
    assert(editor.Setting("look").hint == nil, "the look setting has a hint again")
    current = previous
end

-- Healclassic: moving the manual countdown-size slider must not remain
-- masked by the selected bar's automatic fit cap (18 vs 16 on a 40px button).
do
    local previous=current
    local bars={key="suite_actionbars",width=720,refreshers={},widgets={},sections={},pageItems={},entry={sections={}}}
    current=bars
    -- The page runs on the shared editor shell (pattern v2; suite_editor_shell_contract.lua "actionbars"
    -- covers the parts, inspector, bar tabs, search and Copy To). This fixture's frames cannot host the
    -- shell, so the live preview is built on its own here, on the bar the editor's tab selects.
    local chosenBar = 1
    local picker = { get = function() return chosenBar end, set = function(value) chosenBar = value end }
    optionsNS.ActionBarPreview.Build(bars, UIParent, 0, 600, 240, function() return chosenBar end)
    local clicks = {}
    bars._msufSuiteActionBarPreview.onSelect = function(handle) clicks[#clicks + 1] = handle end
    -- Live action-bar preview: actual action data, immediate style changes,
    -- navigation-only clicks and bounded subscriptions on the visible page.
    do
        local ui = assert(bars._msufSuiteActionBarPreview, "action bar preview is still a sample grid")
        local c, saved, previousBar = S.Config("actionbars"), {}, picker.get()
        for key, value in pairs(c) do saved[key] = value end
        local duration, recharge = {}, {}
        actionPreview.actions[1] = { icon = 135810, count = "4", name = "Live macro", duration = duration,
            charges = { isActive = true, maxCharges = 2, currentCharges = 1 }, recharge = recharge }
        actionPreview.bindings.ACTIONBUTTON1 = "SHIFT-1"
        picker.set(1)
        c.bar1Buttons, c.bar1Rows, c.bar1Size, c.bar1Spacing = 12, 2, 42, 3
        c.bar1Keybind, c.bar1Macro, c.bar1ShowEmpty, c.iconZoom = true, true, true, 12
        ui.Paint()
        local tile = ui.tiles[1]
        assert(tile.icon.texture == 135810 and tile.count.text == "4" and tile.name.text == "Live macro",
            "preview does not show the actual spell, stack count and macro name")
        assert(tile.key.text == optionsNS.ActionBarPreview.Key(1, 1) and tile.cooldown.durationObject == duration
            and tile.chargeCooldown.durationObject == recharge,
            "preview lost live key bindings or the native cooldown duration")
        -- Menu2's themed font strings look up their text as a locale key.
        -- Opening a fresh preview must send Blizzard's protected text directly to its native regions.
        do
            local font = T.Font
            T.Font = function(parent, template, text)
                local label = font(parent, template, text)
                local setText = label.SetText
                function label:SetText(value)
                    assert(not issecretvalue(value), "preview sent protected action text to Menu2 localization")
                    setText(self, value)
                end
                return label
            end
            local action = actionPreview.actions[1]
            actionPreview.secret = "Protected action display count"
            action.count = actionPreview.secret
            local context = { refreshers = {} }
            optionsNS.ActionBarPreview.Build(context, UIParent, -20, 520, 200, function() return 1 end)
            T.Font = font
            local preview = context._msufSuiteActionBarPreview
            local first = preview.tiles[1]
            assert(first.count.text == actionPreview.secret, "preview lost the protected action count")
            action.count = "4"
            actionPreview.secret = "Protected macro text"
            action.name = actionPreview.secret
            preview.Paint()
            assert(first.count.text == "4" and first.name.text == actionPreview.secret,
                "preview lost ordinary counts or protected macro text on repaint")
            action.name, actionPreview.secret = "Live macro", nil
            preview.host.scripts.OnHide()
        end
        assert(tile.width == 42 and tile.icon.texCoords[1] == .12 and ui.tiles[7].points[1][5] == -45,
            "preview did not repaint size, icon crop and row layout")
        c.bar1Size, c.bar1HeightPercent = 48, 67
        ui.Paint()
        assert(tile.width == 48 and tile.height == 32 and ui.tiles[7].points[1][5] == -35
            and tile.icon.texCoords[1] < tile.icon.texCoords[3], "flat action bar preview differs from runtime")
        c.buttonShape = 2;ui.Paint()
        assert(tile.height == 48, "circle preview inherited flat geometry")
        c.buttonShape, c.bar1HeightPercent, c.bar1Size = 1, 100, 42
        ui.Paint()
        local initialScale = ui.canvas.scale
        c.bar1KeybindY = 80
        ui.Paint()
        assert(ui.canvas.scale < initialScale and ui.host.clipsChildren,
            "offset text can escape the preview into the header controls")
        -- SetPoint offsets use the canvas scale natively. The decorated bar
        -- must fit even when its background extends only towards one side.
        do
            local beforeBounds = {}
            for key, value in pairs(c) do beforeBounds[key] = value end
            c.bar1Rows, c.bar1Size, c.bar1Spacing = 1, 64, 6
            c.bar1Keybind, c.bar1Macro, c.cooldownNumbers = false, false, false
            c.bar1CountX, c.bar1CountY, c.borderExpansion, c.borderScale = 0, 0, 0, 100
            c.bar1LeftEndcap, c.bar1RightEndcap = 1, 1
            c.bar1Background, c.bar1BackgroundPaddingX, c.bar1BackgroundPaddingY = true, 80, 80
            c.bar1BackgroundX, c.bar1BackgroundY = 80, 80
            ui.Paint()
            local point, scale = ui.canvas.points[1], ui.canvas.scale
            local x, y = point[4] * scale, point[5] * scale
            local back = ui.background
            local bx, by = x + 80 * scale, y + 80 * scale
            local halfWidth, halfHeight = back.width * scale / 2, back.height * scale / 2
            assert(scale < 1 and bx - halfWidth >= -ui.width / 2 - .001
                and bx + halfWidth <= ui.width / 2 + .001
                and by - halfHeight >= -(ui.height - 44) / 2 + 2 - .001
                and by + halfHeight <= (ui.height - 44) / 2 + 2 + .001,
                "asymmetric decorated preview escapes its bounds after native anchor scaling")
            for key, value in pairs(beforeBounds) do c[key] = value end
        end
        c.bar1KeybindY = saved.bar1KeybindY
        c.bar1ShowEmpty = false
        ui.Paint()
        assert(tile.shown and not ui.tiles[2].shown, "empty-slot setting does not affect the live preview")
        local historyBefore = historyWrites
        tile.textHit.scripts.OnClick()
        assert(clicks[#clicks] == "key", "preview key text did not select the keybind")
        tile.scripts.OnClick()
        assert(clicks[#clicks] == "button" and historyWrites == historyBefore,
            "preview icon did not select the buttons without writing settings")
        local timers, previousTimer = {}, C_Timer
        C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
        ui.host.events = {}
        function ui.host:RegisterEvent(event) self.events[event] = true end
        function ui.host:UnregisterAllEvents() self.events = {} end
        ui.host.scripts.OnShow()
        assert(ui.host.events.UPDATE_BINDINGS and ui.host.events.ACTIONBAR_SLOT_CHANGED, "live preview is not listening while visible")
        assert(ui.host.events.UPDATE_SHAPESHIFT_COOLDOWN and ui.host.events.PET_UI_UPDATE and ui.host.events.UNIT_PET,
            "preview misses stance cooldown or pet replacement updates")
        assert(ui.host.events.SPELL_UPDATE_ICON and ui.host.events.UPDATE_SUMMONPETS_ACTION,
            "preview misses icon changes that do not replace the action slot")
        ui.host.scripts.OnEvent(ui.host, "UNIT_PET", "party1")
        assert(#timers == 0, "another player's pet repainted the actionbar preview")
        actionPreview.actions[1].icon = 136048
        ui.host.scripts.OnEvent(ui.host, "SPELL_UPDATE_ICON")
        ui.host.scripts.OnEvent(ui.host, "UPDATE_SUMMONPETS_ACTION")
        assert(#timers == 1, "preview events are not coalesced")
        table.remove(timers, 1)()
        assert(tile.icon.texture == 136048, "an action change did not repaint the preview")
        ui.host.scripts.OnEvent()
        ui.host.scripts.OnHide()
        local reads = actionPreview.reads
        table.remove(timers, 1)()
        assert(not next(ui.host.events) and actionPreview.reads == reads and not ui.host:GetScript("OnUpdate"),
            "hidden preview retained subscriptions or background painting")
        C_Timer = previousTimer
        actionPreview.forms[1] = 132276
        picker.set(11); ui.Paint()
        assert(tile.icon.texture == 132276 and tile.cooldown.cooldown[1] == 10,
            "stance preview used action-bar slots or omitted its cooldown")
        actionPreview.pet[1] = { name = "Attack", icon = 132152 }
        picker.set(12); ui.Paint()
        assert(tile.icon.texture == 132152 and tile.cooldown.cooldown[2] == 40,
            "pet preview used action-bar slots or omitted its cooldown")
        local petCooldown = GetPetActionCooldown
        actionPreview.secret = 987654321
        for secretIndex = 1, 3 do
            GetPetActionCooldown = function()
                local values = { 30, 40, 1 }
                values[secretIndex] = actionPreview.secret
                return unpack(values)
            end
            ui.Paint()
            assert(rawget(tile.cooldown, "cooldown") == nil, "legacy preview passed protected cooldown data to SetCooldown")
        end
        GetPetActionCooldown, actionPreview.secret = petCooldown, nil
        actionPreview.actions[1], actionPreview.forms[1], actionPreview.pet[1] = nil, nil, nil
        actionPreview.bindings.ACTIONBUTTON1 = nil
        for key, value in pairs(saved) do c[key] = value end
        picker.set(previousBar)
    end
    -- The countdown size is edited in the preview (grip or exact field: P.Set); the auto fit is a
    -- checkbox row. Both write through the bridge, on the bar the editor's tab selects.
    local original=historyProvider.capture()
    assert(S.SetMany("actionbars", {bar1CooldownSize=16,bar1CooldownAutoSize=true,
        bar12CooldownSize=16,bar12CooldownAutoSize=true}))
    local function Field(suffix)
        return { get = function() return S.Config("actionbars")["bar" .. chosenBar .. suffix] end,
            set = function(value) return optionsNS.Set("actionbars", "bar" .. chosenBar .. suffix, value) end }
    end
    local countdown, autoFit = Field("CooldownSize"), Field("CooldownAutoSize")
    for _, index in ipairs({1,12}) do
        picker.set(index)
        assert(S.SetMany("actionbars", { ["bar"..index.."CooldownSize"]=16,
            ["bar"..index.."CooldownAutoSize"]=true }))
        local snapshot=historyProvider.capture()
        local before=historyWrites
        countdown.set(18)
        local config=S.Config("actionbars")
        assert(config["bar"..index.."CooldownSize"]==18 and not autoFit.get(),
            "manual cooldown size remained capped by auto fit on bar "..index)
        assert(historyWrites==before+1,"manual countdown size and fit must form one undo step")
        local other=index==1 and 12 or 1
        assert(config["bar"..other.."CooldownSize"]==16 and config["bar"..other.."CooldownAutoSize"],
            "manual countdown size changed another bar")
        assert(historyProvider.restore(snapshot))
        assert(countdown.get()==16 and autoFit.get(),"undo did not restore both countdown settings")
        countdown.set(16)
        assert(autoFit.get(),"an unchanged size disabled automatic fitting")
        autoFit.set(true)
        InCombatLockdown=function() return true end
        countdown.set(20)
        InCombatLockdown=function() return false end
        assert(countdown.get()==16 and autoFit.get(),"combat refusal partially changed countdown settings")
        countdown.set(18)
        autoFit.set(true)
        assert(countdown.get()==18 and autoFit.get(),"explicit automatic fitting could not be restored")
        assert(historyProvider.restore(snapshot))
    end
    picker.set(1)
    assert(historyProvider.restore(original))
    current=previous
end


-- The HUD page (Suite pattern v2, Pages/HUD/HUDPage.lua; replaces the accordion workspace checks): every
-- feature tab's sample works with every module disabled, never activates the real surfaces, holds no picker
-- or button in its body (owner rules 2 and 7), replays the banner with the game's timing, stops its playback
-- and its character reads when hidden; each HUD switch changes only its feature, and switching the quest
-- tracker offers a reload (refusal and repeated-click paths). The tabs' shells, inspector and search have
-- their own contracts (suite_editor_shell_contract, suite_hud_registry_contract, suite_hud_basics_view,
-- suite_quest_progress_menu).
do (function()
    local previousCurrent = current
    local hudCtx = { key = "suite_hud", width = 1000, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
        entry = { sections = {} } }
    current = hudCtx
    M.pages.suite_hud.build(hudCtx)
    local Page, Preview = optionsNS.HUDMenu, optionsNS.HUDPreview
    local ui = assert(Page.ui, "the HUD page has no tabs")
    local ids = { "objectives", "announcements", "afkScreen" }
    local saved, historyBefore = {}, historyWrites
    local timerAPI, menuTimer, now, pending = C_Timer, optionsNS.MenuTimer, 0, {}
    C_Timer = { NewTimer = function(delay, callback)
        local timer = { due = now + delay, callback = callback }
        function timer:Cancel() self.cancelled = true end
        pending[#pending + 1] = timer
        return timer
    end }
    -- The samples' timers are menu tasks (Bridge.lua P.MenuTimer); this host has no MenuTimer.
    optionsNS.MenuTimer = C_Timer
    local function Advance(seconds)
        now = now + seconds
        for _, timer in ipairs(pending) do
            if not timer.cancelled and not timer.fired and timer.due <= now then
                timer.fired = true
                timer.callback()
            end
        end
    end
    local function ActiveTimers()
        local count = 0
        for _, timer in ipairs(pending) do
            if not timer.cancelled and not timer.fired then count = count + 1 end
        end
        return count
    end
    for _, id in ipairs(ids) do
        saved[id] = {}
        for key, value in pairs(S.Config(id)) do saved[id][key] = value end
        S.Config(id).enabled = false
    end
    local function Sample(id)
        Page.Choose(ui, id)
        return assert(ui.hudPreviews and ui.hudPreviews[id] and ui.hudPreviews[id].preview, id .. " has no sample")
    end
    for _, id in ipairs(ids) do
        local preview = Sample(id)
        assert(preview.id == id and ui.panels[id]:IsShown(), "HUD tab did not show its own sample")
        for other, panel in pairs(ui.panels) do assert(panel:IsShown() == (other == id), "another HUD tab stayed shown") end
        local drawn = #preview.labels > 0 or id == "announcements" and preview.bannerArt.title.shown
        assert(drawn and preview.canvas:GetWidth() > 0, "disabled module has no preview: " .. id)
        assert(preview.pickers == nil and preview.playButton == nil and preview.artPicker == nil
            and preview.framePicker == nil and preview.levelDetailsButton == nil,
            id .. ": a sample picker or button is back inside the preview body")
        if id ~= "announcements" then
            assert((not preview.bannerArt or not preview.bannerArt.background.shown)
                and (not preview.handles or not preview.handles.entries.frame1 or not preview.handles.entries.frame1.region.shown),
                "announcement art or its click targets leaked into " .. id)
        end
    end
    -- The banner plays as the real one: fade-in .22 s and the display clock start together, the fade-out
    -- (.36 s) starts at the deadline; the animation driver replays it (HUDPreviewTools.lua).
    local preview = Sample("announcements")
    local announcement = S.Config("announcements")
    preview.motion.movers.sample(.05)
    assert(not preview.playing and preview.canvas.alpha == 1, "opening Announcements starts with a transparent fade")
    preview.motion.movers.sample(2)
    assert(preview.playing and preview.dismissTimer, "automatic replay never started")
    Advance(announcement.duration)
    preview.leave.scripts.OnFinished()
    assert(preview.canvas.alpha == 1 and not preview.playing, "automatic replay left an empty banner")
    for _, duration in ipairs({ 2, 4, 8 }) do
        announcement.duration = duration
        Preview.Play(preview)
        assert(preview.playing and preview.animation.playing, "the banner sample did not start its animation")
        assert(preview.animation._animations[1].duration == .22 and preview.leave._animations[1].duration == .36,
            "preview fade timings differ from the real banner")
        assert(ActiveTimers() == 1 and preview.dismissTimer.due == now + duration,
            "preview must wait the configured display time before starting fade-out")
        local leaves = rawget(preview.leave, "playCount") or 0
        Advance(.22)
        preview.canvas:SetAlpha(0)
        preview.animation.playing = false
        if preview.animation.scripts.OnFinished then preview.animation.scripts.OnFinished() end
        assert(preview.canvas.alpha == 1 and preview.playing and ActiveTimers() == 1,
            "fade-in completion did not establish a visible hold until the display deadline")
        Advance(duration - .22 - .125)
        optionsNS.Refresh()
        assert((rawget(preview.leave, "playCount") or 0) == leaves and preview.playing and preview.canvas.alpha == 1,
            "preview disappeared before the configured display time")
        Advance(.125)
        assert(preview.leave.playCount == leaves + 1 and ActiveTimers() == 0, "preview did not start fading at its deadline")
        preview.leave.scripts.OnFinished()
        assert(not preview.playing and preview.canvas.alpha == 0, "finished example did not fade away")
        optionsNS.Refresh()
        assert(preview.canvas.alpha == 0, "menu refresh resurrected a completed preview")
    end
    assert(preview.motion and preview.motion.movers.sample, "the banner sample is not replayed by the animation driver")
    Preview.Play(preview)
    local hiddenTimer = preview.dismissTimer
    preview.host.scripts.OnHide()
    assert(not preview.playing and not preview.animation.playing and hiddenTimer.cancelled and ActiveTimers() == 0,
        "closing the menu did not stop playback and cancel its deadline")
    preview.host.scripts.OnShow()
    Preview.Play(preview)
    local abandoned = preview.dismissTimer
    local tracker = Sample("objectives")
    assert(abandoned.cancelled and ActiveTimers() == 0 and preview.canvas.alpha == 1,
        "changing HUD tab leaves playback running or the sample invisible")
    abandoned.callback()
    local config = S.Config("objectives")
    config.showHeader, config.width = false, 480
    tracker:Paint()
    assert(tracker.labels[1].text ~= optionsNS.Tr("OBJECTIVES") and tracker.canvas:GetWidth() == 480,
        "tracker preview does not reflect heading or width")
    Preview.SetMode(tracker, "world")
    config.showWorldQuests = false
    tracker:Paint()
    assert(tracker.used == 0, "disabled tracker content still appears in the sample")
    assert(Preview.Choices.runSummary == nil, "the retired run summary still has preview samples")
    local afk = Sample("afkScreen")
    assert(afk.afk.model._modelUnit == "player" and afk.host._events.PLAYER_EQUIPMENT_CHANGED,
        "AFK preview lacks the character or visible event refresh")
    local reads = afk.afk.model._modelReads
    afk.host:Hide()
    afk.host.scripts.OnHide()
    assert(next(afk.host._events) == nil, "closing HUD leaves character event listeners registered")
    for _, refresh in ipairs(hudCtx.refreshers) do refresh() end
    assert(afk.afk.model._modelReads == reads and next(afk.host._events) == nil,
        "hidden HUD preview still reads the character or watches events")
    afk.host:Show()
    afk.host.scripts.OnShow()
    assert(afk.afk.model._modelReads > reads, "a shown AFK sample did not read the character again")
    assert(historyWrites == historyBefore, "HUD navigation or preview wrote undo history")
    for id, values in pairs(saved) do
        assert(S.Config(id).enabled == false, "preview enabled a runtime feature")
        for key, value in pairs(values) do S.Config(id)[key] = value end
    end
    Preview.SetMode(tracker, "quests")
    C_Timer, optionsNS.MenuTimer = timerAPI, menuTimer
    -- Each HUD switch changes only its feature; the quest tracker's switch offers a reload.
    local switches, questions, reloads = {}, {}, 0
    local oldConfirm, oldReload, oldCombat, oldHide = S.Confirm, ReloadUI, InCombatLockdown, S.HideQuestion
    S.HideQuestion = function(key) assert(key == "options:quest-tracker-reload") end
    S.Confirm = function(key, data) questions[#questions + 1] = { key = key, data = data } end
    ReloadUI = function() reloads = reloads + 1 end
    for _, id in ipairs(ids) do switches[id] = S.Config(id).enabled; assert(S.Set(id, "enabled", true)) end
    optionsNS.Refresh()
    questions = {}
    local function Switch(id, value) return optionsNS.Set(id, "enabled", value) end
    Switch("objectives", false)
    assert(not S.Config("objectives").enabled)
    for i = 2, #ids do assert(S.Config(ids[i]).enabled, "tracker switch disabled " .. ids[i]) end
    assert(#questions == 1 and questions[1].key == "options:quest-tracker-reload", "changing the quest tracker must offer a reload")
    assert(reloads == 0, "tracker switch reloaded before the user accepted")
    local beforeXP = historyProvider.capture()
    Switch("xpBar", false)
    assert(historyProvider.restore(beforeXP) and #questions == 1, "Undo replaced the outstanding tracker prompt")
    Switch("objectives", false)
    assert(#questions == 1, "unchanged tracker switch reopened the reload prompt")
    questions[1].data.callback()
    assert(reloads == 1, "accepting the tracker prompt did not reload")
    Switch("objectives", true)
    assert(#questions == 1 and S.Config("objectives").enabled, "restoring the loaded tracker asked for a reload")
    Switch("objectives", false)
    assert(#questions == 2 and not S.Config("objectives").enabled, "switching away again missed the question")
    InCombatLockdown = function() return true end
    questions[2].data.callback()
    assert(reloads == 1, "reload prompt bypassed combat refusal")
    Switch("objectives", true)
    assert(not S.Config("objectives").enabled and #questions == 2, "a refused edit changed the tracker or opened a prompt")
    InCombatLockdown = oldCombat
    Switch("objectives", true)
    assert(S.Config("objectives").enabled and #questions == 2, "the loaded tracker still needs a reload")
    for i = 2, #ids do
        Switch(ids[i], false)
        assert(not S.Config(ids[i]).enabled and S.Config("objectives").enabled, ids[i] .. " disabled the tracker")
    end
    assert(#questions == 2, "another HUD switch prompted a tracker reload")
    for _, id in ipairs(ids) do assert(S.Set(id, "enabled", switches[id])) end
    questions[2].data.callback()
    assert(reloads == 1, "an obsolete tracker prompt reloaded after the setting was restored")
    Switch("objectives", false)
    local stale = questions[#questions].data
    local count = #questions
    S.HideQuestion("options:quest-tracker-reload")
    beforeXP = historyProvider.capture()
    Switch("xpBar", not S.Config("xpBar").enabled)
    assert(historyProvider.restore(beforeXP) and #questions == count, "Undo reopened a dismissed tracker prompt")
    Suite.OnProfileChanged("another profile")
    stale.callback()
    assert(reloads == 1, "the previous profile's tracker prompt still works")
    questions[#questions].data.callback()
    assert(reloads == 2, "the new profile did not get a working tracker prompt")
    Switch("objectives", switches.objectives)
    S.Confirm, ReloadUI, InCombatLockdown, S.HideQuestion = oldConfirm, oldReload, oldCombat, oldHide
    current = previousCurrent
    optionsNS.Refresh()
end)() end
-- A whole HUD change has one reload decision, even though each module reports its own change.
do (function()
    local switch, page = optionsNS.ModuleSwitch, "suite_hud"
    local tracker, hud = "options:quest-tracker-reload", "options:module-switch-reload"
    local saved, confirm, hide, set = historyProvider.capture(), S.Confirm, S.HideQuestion, S.Set
    local open, asked, reload, reloads = {}, 0, ReloadUI, 0
    ReloadUI = function() reloads = reloads + 1 end
    S.Confirm = function(key, data)
        open[key] = data
        if key == tracker or key == hud then asked = asked + 1 end
    end
    S.HideQuestion = function(key) open[key] = nil end
    assert(S.trackerAtLogin and set("objectives", "enabled", true) and set("announcements", "enabled", true))
    assert(set("afkScreen", "enabled", false))
    optionsNS.Confirm("other", "Other?", function() end)
    assert(switch.Set(page, false) and not switch.On(page))
    Suite.Options.RefreshAll()
    assert(asked == 1 and open[hud] and not open[tracker], "HUD off must only ask for the HUD reload")
    assert(switch.Set(page, true) and not open[hud] and not open[tracker])
    assert(S.Config("objectives").enabled and S.Config("announcements").enabled and S.Config("afkScreen").enabled == false,
        "HUD on must preserve a module that was already off")
    assert(set("objectives", "enabled", false) and asked == 2 and open[tracker], "tracker-only change missed its prompt")
    local trackerOff = historyProvider.capture()
    assert(switch.Set(page, false) and asked == 3 and open[hud] and not open[tracker], "HUD off left an earlier tracker prompt")
    assert(switch.Set(page, true) and S.Config("objectives").enabled == false and not open[hud] and open[tracker],
        "HUD on lost the earlier unanswered tracker question")
    assert(switch.Set(page, false) and historyProvider.restore(trackerOff) and not open[hud] and open[tracker],
        "Undo of HUD off lost the earlier tracker question")
    local dismissed = open[tracker]
    open[tracker] = nil
    dismissed.cancelCallback()
    assert(switch.Set(page, false) and switch.Set(page, true) and not open[tracker],
        "restoring HUD reopened a declined tracker question")
    assert(set("objectives", "enabled", true))
    local allOn = historyProvider.capture()
    assert(switch.Set(page, false) and set("announcements", "enabled", true))
    assert(switch.On(page) and not open[hud] and open[tracker], "enabling a different HUD member lost the tracker reload")
    local trackerAnswer = open[tracker]
    open[tracker] = nil
    trackerAnswer.callback()
    assert(reloads == 1 and historyProvider.restore(allOn))
    assert(switch.Set(page, false))
    local off, question = historyProvider.capture(), open[hud]
    assert(historyProvider.restore(off) and open[hud] == question and not open[tracker], "Undo replaced the HUD prompt")
    open[hud] = nil
    question.callback()
    assert(reloads == 2, "same-profile restore left an unusable HUD reload")
    assert(historyProvider.restore(allOn) and not open[tracker])
    assert(switch.Set(page, false))
    local skipped = open[hud]
    open[hud] = nil
    skipped.cancelCallback()
    assert(set("announcements", "enabled", true) and not open[tracker], "a declined HUD question led to another prompt")
    assert(historyProvider.restore(allOn))
    assert(set("minimap", "enabled", true) and switch.Set(page, false))
    assert(switch.Set("suite_minimap", false) and switch.Set("suite_minimap", true))
    assert(open[tracker] and not open[hud], "a later page switch swallowed the unresolved tracker reload")
    assert(historyProvider.restore(allOn) and not open[tracker])
    local beforePartial = asked
    S.Set = function(id, key, value)
        if id == "announcements" and key == "enabled" and value == false then return false, "refused" end
        return set(id, key, value)
    end
    assert(not switch.Set(page, false) and switch.On(page), "a partial HUD change claimed success")
    S.Set = set
    assert(not S.Config("objectives").enabled and asked == beforePartial + 1 and open[tracker] and not open[hud],
        "a partial HUD change must still ask for the tracker's reload")
    assert(open["options:other"], "the HUD switch closed an unrelated question")
    optionsNS.HideQuestion("other")
    assert(historyProvider.restore(saved) and not open[tracker], "restoring the HUD left a tracker question")
    S.Confirm, S.HideQuestion, ReloadUI = confirm, hide, reload
end)() end
if arg[3] == "ownership" then
    return { Suite = Suite, P = optionsNS, M = M, S = S, widgets = registeredControls,
        inContext = function(ctx, callback)
            local previous = current
            current = ctx
            callback()
            current = previous
        end,
        build = function(key)
            local ctx = { key = key, width = 760, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
            local previous = current
            current = ctx
            M.pages[key].build(ctx)
            current = previous
            return ctx
        end }
end
do
    local oldContext, oldControls, oldPreview = current, registeredControls, previewControls
    -- A page wide enough for the parts list (below 760 px it folds into the Part picker).
    local ctx = { key = "suite_nameplates", width = 1100, refreshers = {}, widgets = {}, sections = {},
        pageItems = {}, entry = { sections = {} } }
    current, registeredControls, previewControls = ctx, {}, {}
    M.pages.suite_nameplates.build(ctx)
    local function Control(key)
        return assert(registeredControls["menu2.suite_nameplates.nameplates.preview." .. key], key)
    end
    -- Pattern v2: the parts list row's switch is the enemy power bar's one on/off control
    -- (Menu/ElementList.lua; the old preview layer chip and its eye are gone).
    local ui, plates = assert(optionsNS.NameplatesWorkspace.ui.preview), S.Config("nameplates")
    -- Showing the page opens the editor (parts list, inspector, preview). The stand-in frames do
    -- not resolve two-point anchors: the body gets the width its section insets give it.
    ui.body:SetWidth(ctx.width - 28)
    W.ActivateFixedPreviews(ctx)
    assert(optionsNS.NameplatesWorkspace.Tab() == "enemy", "the first visit did not open Enemy")
    assert(not ui.groupPreview and not ui.looksPage, "the Enemy tab loaded the overview")
    assert(Control("enemy.Health").previewUI == ui, "the Enemy tab did not bind the active editor")
    assert(ui.expander.expanded and not ui.compact and ui.elementPanel:IsVisible(), "the shown page did not open the editor")
    ui.sampleKind, ui.personal = "enemy", false
    local oldLook, oldEnemy = plates.enemyLook, plates.enemy
    plates.enemyLook, plates.enemy = 1, true
    ui:Paint()
    local key = "menu2.suite_nameplates.nameplates.preview.enemy.Power"
    assert(plates.enemyPowerEnabled == false and not registeredControls[key],
        "disabled enemy power eagerly allocated its preview")
    local row
    for _, candidate in ipairs(ui.elementPanel.rows) do
        if candidate.def.key == "enemyPower" then row = candidate end
    end
    local switch = assert(row and row.switch, "the parts list has no enemy power switch")
    assert(switch.on == false and switch:IsEnabled(), "the enemy power switch does not show the saved off state")
    local create, bars = CreateFrame, {}
    CreateFrame = function(kind, ...)
        local frame = create(kind, ...)
        if kind == "StatusBar" then bars[#bars + 1] = frame end
        return frame
    end
    switch.scripts.OnClick(switch)
    CreateFrame = create
    assert(plates.enemyPowerEnabled == true and switch.on == true,
        "the enemy power switch did not turn the saved bar on")
    local handle = Control("enemy.Power")
    local bar
    for _, candidate in ipairs(bars) do
        if candidate:GetParent() == handle then bar = candidate end
    end
    assert(plates.enemyPowerEnabled and handle:IsShown() and handle.mouseEnabled == true
        and bar and bar.mouseEnabled == false and bar:IsVisible() and bar.maxValue == 100,
        "the enemy power preview needs a click-through bar inside a draggable handle")
    assert(bar.interpolation == Enum.StatusBarInterpolation.ExponentialEaseOut,
        "the preview did not use the saved smooth setting")
    assert(optionsNS.Set("nameplates", "enemyPowerSmooth", false))
    ui:Paint()
    assert(bar.interpolation == Enum.StatusBarInterpolation.Immediate, "instant power did not clear preview interpolation")

    local cursor = GetCursorPosition
    local cx, cy = 100, 200
    GetCursorPosition = function() return cx, cy end
    handle.scripts.OnMouseDown(handle, "LeftButton")
    cx, cy = cx + 11, cy + 6
    handle.scripts.OnMouseUp(handle, "LeftButton")
    GetCursorPosition = cursor
    assert(plates.enemyPowerOffsetX == 11 and plates.enemyPowerOffsetY == 6,
        "dragging the enemy power preview did not save both offsets")
    ui.sizeBar.visibleFields[1].plus.scripts.OnClick()
    ui.sizeBar.visibleFields[2].plus.scripts.OnClick()
    assert(plates.enemyPowerWidth == 1 and plates.enemyPowerHeight == 5 and handle.height == 5,
        "the selected enemy power bar cannot be resized")
    assert(ui.body.selectionDeps.ResetOffsets == false and ui.selectedTools.reset:IsShown(),
        "the selected part must own the only position reset")
    ui.selectedTools.reset.scripts.OnClick(ui.selectedTools.reset, "LeftButton")
    assert(plates.enemyPowerOffsetX == 0 and plates.enemyPowerOffsetY == 0, "Reset missed the selected bar's offsets")
    assert(plates.enemyPowerWidth == 1 and plates.enemyPowerHeight == 5,
        "Reset position changed the selected bar's size")
    for _, field in ipairs(ui.sizeBar.visibleFields) do field.resetButton.scripts.OnClick(field.resetButton) end
    assert(plates.enemyPowerOffsetX == 0 and plates.enemyPowerOffsetY == 0
        and plates.enemyPowerWidth == 0 and plates.enemyPowerHeight == 4, "enemy power preview reset missed a setting")

    -- A right-click reveals the bar's switch in its part's All settings (NameplatesNav), inside the editor.
    local reveal, revealed = optionsNS.NameplatesNav.Reveal, nil
    optionsNS.NameplatesNav.Reveal = function(setting, opts)
        revealed = setting
        return reveal(setting, opts)
    end
    handle.scripts.OnClick(handle, "RightButton")
    optionsNS.NameplatesNav.Reveal = reveal
    local _, partKey, tab = optionsNS.NameplatesNav.Current()
    assert(revealed == "enemyPowerEnabled" and partKey == "enemyPower" and tab == "all",
        "right-clicking the enemy power bar did not focus its setting")

    plates.enemyLook = 2
    ui:Paint()
    assert(plates.enemyPowerEnabled and not handle:IsShown(), "the Blizzard look used or discarded the opt-in")
    plates.enemyLook = 1
    ui:Paint()
    assert(handle:IsShown() and Control("enemy.Power") == handle, "the enemy power sample did not reuse its handle")
    assert(optionsNS.Set("nameplates", "enemyPowerSmooth", true))
    switch.scripts.OnClick(switch)
    assert(not plates.enemyPowerEnabled and not handle:IsShown() and switch.on == false,
        "the enemy power switch did not disable the saved bar")
    plates.enemyLook, plates.enemy = oldLook, oldEnemy
    -- Include the opt-in control exercised above in the catalog coverage check.
    oldControls[key] = handle
    RunFrames()
    current, registeredControls, previewControls = oldContext, oldControls, oldPreview
end

do
    local colorSections, previousContext = {}, current
    local oldEncode, oldDecode = MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString
    MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString = function() return "" end, function() return nil end
    optionsNS.ForgetAvailability()
    local function NewColorContext()
        return { key = "opt_colors", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
    end
    local data = Suite.SuiteCatalog.dataTexts
    local dynamic = data.getControls
    data.getControls = function() error("opening Suite Colors materialized the Data Texts profile") end
    local combined = NewColorContext()
    current = combined
    -- Keep LazyCollapsibleSection lazy during this cold check so dataTexts stays cold until expanded.
    local coldBuilder = W.PageBuilder(combined)
    local eagerCollapsible = coldBuilder.CollapsibleSection
    function coldBuilder:LazyCollapsibleSection(id, title, height, open, build, opts)
        local body = eagerCollapsible(self, id, title, height, open)
        if opts and opts.shell then opts.shell(body) end
        body._msuf2EnsureContent = function()
            if body._built then return end
            body._built = true
            build(body)
        end
        if open then body._msuf2EnsureContent() end
        return body
    end
    Suite.API.BuildColorsCategory(combined, coldBuilder)
    data.getControls = dynamic
    for _, section in ipairs(combined.sections) do colorSections[section.sectionId] = section end
    assert(colorSections.colors_suite_skin and colorSections.colors_suite_actionbars
        and colorSections.colors_suite_minimap and colorSections.colors_suite_nameplates
        and colorSections.colors_suite_chat and colorSections.colors_suite_damageMeter
        and colorSections.colors_suite_dataTexts and colorSections.colors_suite_cooldownManager
        and colorSections.colors_suite_buffReminders and colorSections.colors_suite_hud
        and colorSections.colors_suite_qol,
        "grouped Suite Colors missed one of its 12 clean sections")
    assert(not colorSections.colors_suite_announcements and not colorSections.colors_suite_floatingCombatText
        and not colorSections.colors_suite_editors,
        "HUD/QoL modules leaked as standalone top-level color sections")
    -- Expanding HUD and QoL exposes client-filtered sub-tabs with live color pickers.
    colorSections.colors_suite_hud._msuf2EnsureContent()
    colorSections.colors_suite_qol._msuf2EnsureContent()
    local hudTabs = {}
    for _, tc in ipairs(combined.tabControls or {}) do
        if tc.sectionId == "colors_suite_hud" then
            for _, item in ipairs(tc.segment.values) do hudTabs[item.value] = true end
        end
    end
    if flavor == "Forever" then
        assert(hudTabs.flightTimer and not hudTabs.skyriding, "Forever HUD Colors showed Retail-only Skyriding tab")
    else
        assert(hudTabs.skyriding and not hudTabs.flightTimer, "Retail HUD Colors showed Forever-only Flight Timer tab")
    end
    -- Grouped HUD and QoL resets restore their modules cleanly.
    local annRule = Suite.SuiteCatalog.announcements.rules.zoneColor
    local oldAnnColor = S.Config("announcements").zoneColor
    S.Config("announcements").zoneColor = "112233"
    assert(colorSections.colors_suite_hud._msufSuiteSectionReset
        and colorSections.colors_suite_hud._msufSuiteSectionReset(), "HUD Colors reset did not run")
    assert(S.Config("announcements").zoneColor == annRule.default, "HUD Colors reset missed Announcements")
    S.Config("announcements").zoneColor = oldAnnColor

    local fctRule, procRule = Suite.SuiteCatalog.floatingCombatText.rules.hitColor, Suite.SuiteCatalog.procAlerts.rules.color
    local oldFct, oldProc = S.Config("floatingCombatText").hitColor, S.Config("procAlerts").color
    S.Config("floatingCombatText").hitColor, S.Config("procAlerts").color = "112233", "445566"
    assert(colorSections.colors_suite_qol._msufSuiteSectionReset
        and colorSections.colors_suite_qol._msufSuiteSectionReset(), "QoL Colors reset did not run")
    assert(S.Config("floatingCombatText").hitColor == fctRule.default and S.Config("procAlerts").color == procRule.default,
        "QoL Colors reset missed a module")
    S.Config("floatingCombatText").hitColor, S.Config("procAlerts").color = oldFct, oldProc
    MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString = oldEncode, oldDecode
    optionsNS.ForgetAvailability()
    current = previousContext
end

if flavor == "Forever" then
    local plates = S.Config("nameplates")
    assert(plates.enemyLook == 4 and plates.enemyBarGeometry == 2 and plates.enemyLevelEnabled == false,
        "Forever Mapko factory must share Retail's geometry and hidden level")
    plates.enabled, plates.enemyLook = false, 2
    assert(optionsNS.Set("nameplates", "enemyLook", 1)
        and plates.enabled and plates.enemyLook == 1 and plates.enemyLevelEnabled,
        "selecting Candies on Forever did not enable nameplates and levels")
    assert(M.PageHasReset("suite_dataTexts") and M.PageHasReset("suite_skin"),
        "Forever Suite pages lack Reset page")
    local rule = S.catalog.dataTexts.rules.bar1X
    assert(rule and optionsNS and optionsNS.ResetRules)
    assert(S.Set("dataTexts", "bar1X", 47))
    assert(optionsNS.ResetRules("dataTexts", { rule })
        and S.Config("dataTexts").bar1X == rule.default,
        "Forever section reset missed its setting")
    assert(S.Set("dataTexts", "bar1X", 47))
    assert(M.ResetPageToDefaults("suite_dataTexts")
        and S.Config("dataTexts").bar1X == rule.default,
        "Forever Reset page missed its module")
    print("Suite options reset: Forever page and accordion contracts passed")
    return
end

-- Navigation: suite pages join MSUF's groups by id and MSUF rows keep their places.
local expected = {
    "suite_actionbars", "suite_minimap", "suite_damageMeter", "suite_bags", "suite_dataTexts",
    "suite_qualityOfLife", "suite_hud", "suite_buffReminders", "suite_chat", "suite_nameplates", "suite_cooldownManager",
    "suite_shapes", "suite_skin", "suite_tooltips", "suite_devMode",
}
local function NavShape(items)
    local out = {}
    for _, item in ipairs(items) do
        out[#out + 1] = item.key and (item.key .. "@" .. tostring(item.group)) or ("#" .. tostring(item.id))
    end
    return table.concat(out, " ")
end
local COMBAT_ROWS = "#combat suite_nameplates@combat suite_cooldownManager@combat suite_buffReminders@combat"
local INTERFACE_ROWS = "#interface suite_actionbars@interface suite_minimap@interface suite_damageMeter@interface"
    .. " suite_bags@interface suite_chat@interface suite_dataTexts@interface suite_hud@interface"
local hostShape = "home@nil #frames uf_player@frames " .. COMBAT_ROWS .. " " .. INTERFACE_ROWS
    .. " #style opt_colors@style suite_shapes@style suite_skin@style suite_tooltips@style"
    .. " #general gameplay@general suite_qualityOfLife@general"
    .. " suite_devMode@general opt_misc@general profiles@general"
assert(NavShape(M.navItems) == hostShape, "suite navigation: " .. NavShape(M.navItems))
assert(not M.pages.suite_characterPanel and M.ALIASES.suite_characterPanel == "suite_hud",
    "old Character Panel navigation should resolve to HUD without a duplicate page")
for _, key in ipairs(expected) do
    assert(M.pages[key], "page not registered: " .. key)
    assert(M.navPrimaryForKey[key] == key)
    assert(T.navIconGrid[key] and T.navIconColors[key], "nav icon missing: " .. key)
end
assert(M.pages.suite_skin, "Suite-owned skinning page is missing")
do
    assert(type(layerProvider) == "function", "Suite layer overview provider was not registered")
    local layers = {}
    layerProvider({ Layer = function(_, row) layers[row.id] = row end })
    local function CheckLayer(id, key)
        local name = "suite." .. id .. "." .. key
        local row = assert(layers[name], "missing layer: " .. name)
        local config, rule = S.Config(id), Suite.SuiteCatalog[id].rules[key]
        assert(rule and rule.max == 30 and row.edit.module == id and row.edit.key == key, "wrong layer owner: " .. name)
        assert(row.edit.allowAuto and row.automatic and config[key] < 0, "new layers must start on Auto: " .. name)
        for _, level in ipairs({ 1, 30, -1 }) do
            assert(row.edit:set(level) and config[key] == level, "layer did not round-trip: " .. name)
        end
    end
    for _, id in ipairs(Suite.SuiteOrder) do
        local surfaces = Suite.SuiteCatalog[id].hudLayers
        if surfaces then
            for _, row in ipairs(surfaces) do CheckLayer(id, row.key) end
        end
    end
    assert(layers["suite.enemyCastStack.surfaceLayer"] and layers["suite.innervateCue.glowLayer"]
        and layers["suite.chatMessenger.launcherLayer"] and layers["suite.cooldownManager.readyPulseLayer"]
        and layers["suite.cooldownManager.assistIconLayer"] and layers["suite.damageMeter.timerLayer"])
    -- Exercise the real Core bridge without loading the optional modules.
    -- Owner-specific fixtures cover frames created on demand after Enable.
    local _, owner = dofile(root .. "/tools/tests/suite_test_support.lua").LayerPlatform(root)
    if owner and owner.ApplyHUDLayer then
        local previous, host, writes = MSUF_NS.UF, Widget("Frame"), 0
        MSUF_NS.UF = { Layers = owner }
        host.level, host.strata = 77, "HIGH"
        function host:GetFrameStrata() return self.strata end
        function host:SetFrameStrata(v) self.strata, writes = v, writes + 1 end
        function host:SetFrameLevel(v) self.level, writes = v, writes + 1 end
        for _, id in ipairs(Suite.SuiteOrder) do
            local surfaces = Suite.SuiteCatalog[id].hudLayers
            if surfaces then
                for _, row in ipairs(surfaces) do
                    if row.field then
                        local instance = { [row.field] = row.child and { [row.child] = host } or host }
                        local config = {}
                        for rank = 1, 30 do
                            config[row.key] = rank
                            Suite.ApplyModuleLayers(id, instance, config, surfaces)
                            assert(host.level == owner.ElementLevel(rank, 0) and host.strata == "MEDIUM", id)
                            local before = writes
                            Suite.ApplyModuleLayers(id, instance, config, surfaces)
                            assert(writes == before, id .. " repeated a frame write")
                        end
                        config[row.key] = -1
                        Suite.ApplyModuleLayers(id, instance, config, surfaces)
                        assert(host.level == 77 and host.strata == "HIGH", id .. " failed to restore Auto")
                    end
                end
            end
        end
        MSUF_NS.UF = previous
    end
    assert(layers["suite.skyriding.surfaceLayer"].area == "Suite HUD")
    assert(layers["suite.hudVisibility.alertLayer"], "HUD alert missing")
    local toast = assert(layers["suite.bnetToast.raise"])
    assert(toast.edit.toggle and not layers["suite.bnetToast.surfaceLayer"], "a preview must not stand in for the native toast")
    local action = layers["suite.actionbars.bar1Layer"]
    local meter = layers["suite.damageMeter.w1Layer"]
    local data = layers["suite.dataTexts.bar1Layer"]
    assert(action and meter and data and action.automatic and action.value == 0,
        "Suite-owned layer rows did not expose legacy Auto without loading a module")
    assert(action.edit.kind == "external" and action.edit.module == "actionbars"
        and action.edit.key == "bar1Layer" and type(action.edit.set) == "function",
        "Suite layer row cannot write through its module controller")
    -- Every configured DataText bar is listed under its name, dynamic bars too.
    local dataConfig = S.Config("dataTexts")
    local savedData = Suite.CopyValue(dataConfig)
    assert(S.SetMany("dataTexts", Suite.DataTextBarCreationValues(dataConfig, 13))
        and S.Set("dataTexts", "bar13Name", "Raid info"), "could not configure a dynamic DataText bar")
    layers = {}
    layerProvider({ Layer = function(_, row) layers[row.id] = row end })
    local dynamic = layers["suite.dataTexts.bar13Layer"]
    assert(dynamic and dynamic.scope == "Raid info" and dynamic.edit.key == "bar13Layer",
        "a configured DataText bar beyond the first three has no layer row")
    local listed = 0
    for id in pairs(layers) do
        if id:match("^suite%.dataTexts%.bar%d+Layer$") then listed = listed + 1 end
    end
    assert(listed == #Suite.DataTextBarIDs(S.Config("dataTexts")),
        "the layer overview lists other DataText bars than the configured ones")
    Suite.DB.suite.modules.dataTexts = savedData
end
local rows = {}
for _, item in ipairs(M.navItems) do if item.key then rows[item.key] = item end end
assert(Suite.SuiteCatalog.qol.addon == "MSUF_Suite_QualityOfLife"
    and Suite.SuiteCatalog.quests.addon == Suite.SuiteCatalog.qol.addon
    and Suite.SuiteCatalog.loot.addon == Suite.SuiteCatalog.qol.addon,
    "Quality of Life should have one Blizzard AddOn checkbox")
assert(Suite.SuiteCatalog.dataTexts.addon == "MSUF_Suite_DataTexts",
    "DataTexts should have its own Blizzard AddOn checkbox")
C_AddOns.GetAddOnEnableState = function(name, guid)
    assert(guid == "Player-Test", "AddOn enable state must use the current character")
    return name == "MSUF_Suite_ActionBars" and 0 or 1
end
assert(select(2, rows.suite_actionbars.availability()) ~= "You need to turn on the module in Blizzard's AddOn list",
    "independent key review must keep its page available with ActionBars disabled")
assert(Suite.Client.AddOnEnabled("MSUF_Suite_Minimap")
    and Suite.Client.AddOnEnabled("MSUF_Suite_QualityOfLife"), "unrelated AddOns were disabled")
C_AddOns.GetAddOnEnableState = AllEnabled
assert(M.ALIASES.meter == "opt_bars", "suite overrode an MSUF alias")
assert(M.ALIASES.damage_meter == "suite_damageMeter" and M.ALIASES.minimap == "suite_minimap")
assert(M.ALIASES.chat == "suite_chat", "chat page alias is missing")
-- Attaching twice must not duplicate rows.
local function Reattach()
    Suite.Menu.attached = false
    assert(loadfile(root .. "/MSUF_Suite_Options/Menu/Register.lua"))("MSUF_Suite_Options", optionsNS)
end
do
    local function Feedback() end
    M.ShowHistoryFeedback, M.GetHistoryState, M.ShortenUtf8 = Feedback, Feedback, Feedback
    for _, missing in ipairs({ "RefreshHistoryControls", "Format" }) do
        M.RefreshHistoryControls, M.Format = Feedback, string.format
        M[missing] = nil
        Reattach()
        assert(M.ShowHistoryFeedback == Feedback, "history hooked without " .. missing)
    end
    M.ShowHistoryFeedback, M.GetHistoryState, M.ShortenUtf8, M.RefreshHistoryControls, M.Format = nil, nil, nil, nil, nil
end
Reattach()
assert(NavShape(M.navItems) == hostShape, "suite navigation inserted twice: " .. NavShape(M.navItems))
-- HD hosts get distinct Suite destinations; legacy hosts keep page cells.
;(function()
    local legacy = T.navIconGrid
    for _, page in ipairs(optionsNS.pages) do
        if page.icon then assert(legacy[page.key] == page.icon, "older host received an unavailable icon") end
    end
    T.navIconGrid, T.navIconAtlasVersion = {}, 2
    Reattach()
    local cells, count = {}, 0
    for _, page in ipairs(optionsNS.pages) do
        local cell = assert(T.navIconGrid[page.key], "HD icon missing: " .. page.key)
        local hostIcon = page.key == "suite_devMode" and cell[1] == 4 and cell[2] == 2
            or page.key == "suite_tooltips" and cell[1] == 4 and cell[2] == 0
            or page.key == "suite_shapes" and cell[1] == 5 and cell[2] == 1
        assert(cell[1] >= 0 and cell[1] < 8 and (cell[2] == 3 or cell[2] == 4 or hostIcon), "invalid HD atlas cell")
        local key = cell[1] .. ":" .. cell[2]
        assert(not cells[key], "unrelated Suite pages share a navigation symbol")
        cells[key], count = true, count + 1
    end
    assert(count == #expected, "Suite navigation coverage changed")
    local chosen = T.navIconGrid.suite_bags
    Reattach()
    assert(T.navIconGrid.suite_bags == chosen, "reattaching replaces registered icons")
    -- Version 3 hosts draw Tooltips and Dev Mode apart from Chat (4 0) and Miscellaneous (4 2).
    T.navIconGrid, T.navIconAtlasVersion = {}, 3
    Reattach()
    local v3 = {}
    for _, page in ipairs(optionsNS.pages) do
        local cell = assert(T.navIconGrid[page.key], "HD icon missing: " .. page.key)
        local key = cell[1] .. ":" .. cell[2]
        assert(not v3[key] and key ~= "4:0" and key ~= "7:1" and key ~= "4:2", "a Suite page shares a navigation symbol: " .. page.key)
        v3[key] = true
    end
    assert(v3["7:2"] and v3["0:5"], "version 3 Suite symbols missing")
    T.navIconGrid, T.navIconAtlasVersion = legacy, nil
end)()
-- A host without those groups (Retail MSUF) keeps its own: Skinning joins
-- Appearance, Quality of Life joins Features after Gameplay, and Combat and
-- Interface are created in front of Features.
local hostItems = M.navItems
M.navItems = {
    { key = "home", label = "Dashboard" },
    { title = "Frames", id = "frames" }, { key = "uf_player", label = "Unitframes", group = "frames" },
    { title = "Appearance", id = "appearance" }, { key = "opt_bars", label = "Bars", group = "appearance" },
    { key = "opt_misc", label = "Miscellaneous", group = "appearance" },
    { title = "Features", id = "features" }, { key = "classpower", label = "Class Resources", group = "features" },
    { key = "gameplay", label = "Gameplay", group = "features" },
    { key = "profiles", label = "Profiles", group = "features" },
}
Reattach()
local legacyShape = "home@nil #frames uf_player@frames"
    .. " #appearance opt_bars@appearance opt_misc@appearance suite_shapes@appearance suite_skin@appearance"
    .. " suite_tooltips@appearance "
    .. COMBAT_ROWS .. " " .. INTERFACE_ROWS
    .. " #features classpower@features gameplay@features suite_qualityOfLife@features"
    .. " suite_devMode@features profiles@features"
assert(NavShape(M.navItems) == legacyShape, "suite navigation on a legacy host: " .. NavShape(M.navItems))
M.navItems = hostItems

-- MSUF's Icon Skins page (MSUF 7.0) lists the Suite's areas (Register.lua):
-- a row per built-in cooldown manager bar, one for the custom bars and one
-- for the action bars, each reading and writing its hidden skin rule and its
-- shape setting with the Suite's own setters. Older hosts have no page.
do
    local areas = {}
    M.IconSkinsPage = { RegisterArea = function(spec) areas[#areas + 1] = spec return true end }
    -- MSUF's painter (GetIconSkins); ShapeOf answers the shape a pick
    -- matches as the page's MatchShape does (nil: no skin to match).
    local HB = Suite.HostBridge
    local iconSkins = HB.IconSkins
    local SHAPE_OF = { SHADOW1 = "RECTANGLE", DARK2 = "RECTANGLE", ROUND1 = "CIRCLE" }
    local defaultShape, defaultSkin -- MSUF's default skin and its shape (nil: no skin)
    HB.IconSkins = function()
        return { Compile = function() end, ShapeOf = function(choice)
            if choice == "DEFAULT" then return defaultShape, defaultSkin end
            return SHAPE_OF[choice], SHAPE_OF[choice] and choice or nil
        end }
    end
    -- The hook that writes the shapes waiting for MSUF's committed default.
    local hooks, onChanged = {}, HB.OnIconSkinsChanged
    HB.OnIconSkinsChanged = function(key, fn) hooks[key] = fn end
    -- Writes counted (one SetMany is one module apply); labels translated
    -- through the Suite's own Tr while the areas register.
    local sets, loading = 0, true
    local function Counted(fn) return function(...) sets = sets + 1 return fn(...) end end
    local function Tr(text)
        if loading and type(text) == "string" then return "T:" .. text end
        return M.Tr(text)
    end
    Suite.Menu.attached = false
    local confirmSkin
    local registerNS = {
        Suite = Suite, M = M, T = T, HM = optionsNS.HM, pages = optionsNS.pages, Tr = Tr, host = MSUF_NS,
        ModuleSwitch = optionsNS.ModuleSwitch, -- ModuleView uses rawget, bypassing __index.
        Refresh = function() end,
        BuildColorsCategory = optionsNS.BuildColorsCategory, ApplyForeverStyle = optionsNS.ApplyForeverStyle,
        ForgetAvailability = optionsNS.ForgetAvailability, GameplayPage = optionsNS.GameplayPage, NameplateFonts = optionsNS.NameplateFonts, QoLOwners = optionsNS.QoLOwners,
        S = optionsNS.S, catalog = optionsNS.catalog, Text = optionsNS.Text, SkinningEnabled = optionsNS.SkinningEnabled,
        Get = optionsNS.Get, Set = Counted(optionsNS.Set), SetMany = Counted(optionsNS.SetMany),
        StatusText = optionsNS.StatusText,
        CDMPage = { ConfirmIconBorder = function(key, enabling, callback)
            assert(enabling == true)
            confirmSkin = callback
            return false
        end },
    }
    setmetatable(registerNS, { __index = optionsNS })
    assert(loadfile(root .. "/MSUF_Suite_Options/Menu/Register.lua"))("MSUF_Suite_Options", registerNS)
    loading = false
    HB.OnIconSkinsChanged = onChanged
    M.IconSkinsPage = nil
    M.navItems = hostItems
    local keys, byKey = {}, {}
    for i, spec in ipairs(areas) do keys[i], byKey[spec.key] = spec.key, spec end
    assert(table.concat(keys, " ") == "suite_cdm_ess suite_cdm_uti suite_cdm_def suite_cdm_ext suite_cdm_buf suite_cdm_bar "
        .. "suite_cdm_custom suite_actionbars suite_playerauras_buffs suite_playerauras_debuffs "
        .. "suite_minimap suite_buffreminders suite_damageMeter",
        "icon skin areas: " .. table.concat(keys, " "))
    local GROUPS = { suite_actionbars = "Action Bars", suite_playerauras_buffs = "Player aura layout",
        suite_playerauras_debuffs = "Player aura layout", suite_minimap = "Minimap",
        suite_buffreminders = "Buff Reminders", suite_damageMeter = "Damage Meter" }
    for _, spec in ipairs(areas) do
        assert(spec.group == "T:" .. (GROUPS[spec.key] or "Cooldown Manager") and spec.label:sub(1, 2) == "T:",
            spec.key .. ": the Suite translates its own group and row labels")
        local default = spec.module == "minimap" or spec.module == "buffReminders" or spec.module == "damageMeter"
        assert(spec.read() == (default and "CUSTOM" or "DEFAULT") and (not spec.shape or spec.shape() == "RECTANGLE"),
            spec.key .. ": an area must start Like default and square")
    end
    -- Each row says whether its icons are drawn now (Page.RegisterArea
    -- `available`): while its module is off (Buffs and Debuffs: Player aura
    -- skins and Player aura layout), false and a translated reason naming it.
    local MODULES = { suite_actionbars = { "actionbars" }, suite_playerauras_buffs = { "playerAuraSkins", "playerAuras" },
        suite_playerauras_debuffs = { "playerAuraSkins", "playerAuras" }, suite_minimap = { "minimap" },
        suite_buffreminders = { "buffReminders" }, suite_damageMeter = { "damageMeter" } }
    -- The rows read `enabled` through the Get of the namespace Register.lua
    -- was loaded with (S.Config hands out a copy without an active profile):
    -- the cases set it there. Reasons are translated when a row is asked: Tr
    -- marks them again meanwhile.
    local get, enabled = registerNS.Get, {}
    registerNS.Get = function(id, key)
        if key == "enabled" and enabled[id] ~= nil then return enabled[id] end
        return get(id, key)
    end
    loading = true
    for _, spec in ipairs(areas) do
        local ids = MODULES[spec.key] or { "cooldownManager" }
        assert(type(spec.available) == "function", spec.key .. ": the row must say whether its icons are drawn")
        -- Each module's running state and controller error (the fixture's
        -- loader leaves runtime modules with a load error) are set per case.
        local active, errors = {}, {}
        for i, id in ipairs(ids) do
            active[i], errors[i] = S.states[id].active, S.states[id].error
            enabled[id], S.states[id].active, S.states[id].error = false, false, nil
        end
        local ok, turnOn = spec.available()
        assert(ok == false and type(turnOn) == "string" and turnOn:sub(1, 2) == "T:",
            spec.key .. ": off: false and a translated reason")
        S.states[ids[1]].active = true
        assert(spec.available() == true, spec.key .. ": running: the row is available")
        if ids[2] then
            S.states[ids[1]].active, S.states[ids[2]].active = false, true
            assert(spec.available() == true, spec.key .. ": its other module running alone: the row is available")
            S.states[ids[2]].active = false
        end
        -- Enabled but not running (its addon off in the AddOns list, failed):
        -- the controller's own reason, not "turn on".
        enabled[ids[1]], S.states[ids[1]].active = true, false
        S.states[ids[1]].error = "Enable the module's addon in the AddOns list"
        local why
        ok, why = spec.available()
        assert(ok == false and why == optionsNS.StatusText(ids[1]) and why ~= turnOn,
            spec.key .. ": an enabled module that does not run shows the controller's reason")
        for i, id in ipairs(ids) do
            enabled[id], S.states[id].active, S.states[id].error = nil, active[i], errors[i]
        end
    end
    loading = false
    registerNS.Get = get
    -- Blizzard's player buffs and debuffs are square only: no shape to read
    -- or set, so the page offers those rows only square skins.
    local auras = S.Config("playerAuras")
    for _, key in ipairs({ "suite_playerauras_buffs", "suite_playerauras_debuffs" }) do
        assert(not byKey[key].shape and not byKey[key].setShape, key .. ": a square-only row has no shape")
    end
    assert(byKey.suite_playerauras_debuffs.write("DARK2") and auras.debuffSkin == "DARK2" and auras.buffSkin == "DEFAULT",
        "the Debuffs row writes only the debuff skin")
    assert(optionsNS.Set("playerAuras", "debuffSkin", "DEFAULT"))
    local map, reminders, meter = S.Config("minimap"), S.Config("buffReminders"), S.Config("damageMeter")
    -- The map's shape is its own setting (mask, terrain, ring, style preset):
    -- a skin pick never writes it, so the page offers only the skins drawn on
    -- that shape, and a skin for another shape draws nothing there.
    assert(not byKey.suite_minimap.setShape, "the map's shape belongs to the Minimap page")
    assert(byKey.suite_minimap.skinVariants == true, "the map must offer shape-specific skin art")
    assert(byKey.suite_minimap.write("ROUND1") and optionsNS.Get("minimap", "shape") == 1 and map.iconSkin == "ROUND1"
        and byKey.suite_minimap.shape() == "RECTANGLE", "a round skin must not make a square map round")
    -- Ember (round, with its ring): Like default for a square default, then
    -- No skin, keeps the round map and its preset; nothing waits for a report.
    local look = { stylePreset = optionsNS.Get("minimap", "stylePreset") }
    for key in pairs(Suite.MinimapStyleVisualKeys) do look[key] = optionsNS.Get("minimap", key) end
    assert(optionsNS.Set("minimap", "stylePreset", 4) and map.shape == 2 and map.styleTexture == 3
        and byKey.suite_minimap.shape() == "CIRCLE", "the Ember preset is round")
    defaultShape, defaultSkin = "RECTANGLE", "SHADOW1"
    sets = 0
    assert(byKey.suite_minimap.write("DEFAULT") and sets == 1 and map.iconSkin == "DEFAULT")
    hooks["MSUF_Suite_Options.shapes"]({}, "apply")
    assert(map.shape == 2 and map.stylePreset == 4, "a square default must not square the round Ember map")
    assert(byKey.suite_minimap.write("SHADOW1") and map.shape == 2 and map.stylePreset == 4,
        "a square skin must not square the round Ember map")
    assert(byKey.suite_minimap.write("CUSTOM") and map.shape == 2 and map.stylePreset == 4 and map.styleTexture == 3,
        "No skin must leave the round Ember map with its own ring")
    assert(optionsNS.SetMany("minimap", look))
    assert(optionsNS.Set("minimap", "shape", 3) and byKey.suite_minimap.write("SHADOW1") and map.shape == 3
        and byKey.suite_minimap.shape() == "RECTANGLE", "a rectangular skin must preserve the existing wide map")
    assert(byKey.suite_minimap.write("DEFAULT"))
    hooks["MSUF_Suite_Options.shapes"]({}, "apply")
    assert(map.shape == 3, "following a rectangular default must preserve Wide geometry")
    defaultShape, defaultSkin = nil, nil
    assert(byKey.suite_buffreminders.write("ROUND1") and reminders.iconShape == 2 and reminders.iconSkin == "ROUND1")
    assert(not byKey.suite_damageMeter.shape and byKey.suite_damageMeter.write("SHADOW1") and meter.iconSkin == "SHADOW1")
    assert(byKey.suite_minimap.write("CUSTOM") and byKey.suite_buffreminders.write("CUSTOM")
        and byKey.suite_damageMeter.write("CUSTOM"), "each new area restores its previous appearance")
    local cdm, bars = S.Config("cooldownManager"), S.Config("actionbars")
    local borderBefore = {}
    for _, slot in ipairs(Suite.CDM.SLOTS) do
        local setting = Suite.CDM.KEYS[slot.key].showIconBorder
        borderBefore[setting] = cdm[setting]
    end
    assert(optionsNS.SetMany("cooldownManager", { ess_showIconBorder = false, uti_showIconBorder = false, def_showIconBorder = true }))
    local essential = byKey.suite_cdm_ess
    do
        local art, look = Suite.ShapeArt, HB.IconSkinLook
        Suite.ShapeArt = { Follow = function() return "ROUNDED_S4" end }
        HB.IconSkinLook = function(_, shape) return shape == "ROUNDED_S4" and {} or nil end
        assert(byKey.suite_cdm_def.write("ROUND1") and cdm.def_iconShape == 1, "skin replaced global rounding")
        Suite.ShapeArt.Follow = function() return "SLANTED_MIRROR_S2" end
        HB.IconSkinLook = function(_, shape) return shape == "SLANTED_MIRROR_S2" and {} or nil end
        assert(byKey.suite_cdm_def.write("DEFAULT"))
        defaultShape, defaultSkin = "CIRCLE", "ROUND1"
        byKey.suite_cdm_def.setShape("CIRCLE")
        byKey.suite_cdm_def.refresh()
        assert(cdm.def_iconShape == 1, "default skin replaced global rounding")
        Suite.ShapeArt, HB.IconSkinLook = art, look
        defaultShape, defaultSkin = nil, nil
    end
    sets = 0
    assert(essential.asks("ROUND1") and not essential.asks("CUSTOM") and not byKey.suite_cdm_def.asks("ROUND1")
        and not byKey.suite_actionbars.asks("ROUND1") and not confirmSkin and sets == 0,
        "a row must say that a pick needs its border question without asking it")
    assert(not essential.write("ROUND1") and confirmSkin and sets == 0 and cdm.ess_iconSkin == "DEFAULT"
        and not essential.setShape("CIRCLE"), "a skin must wait for the border confirmation, including its shape")
    confirmSkin = nil -- Cancel.
    essential.refresh()
    assert(not cdm.ess_showIconBorder and cdm.ess_iconShape == 1 and cdm.ess_iconSkin == "DEFAULT")
    assert(essential.write("CUSTOM") and not confirmSkin and not cdm.ess_showIconBorder,
        "a bar can choose No skin while its border is off")
    sets = 0
    assert(not essential.write("SHADOW1") and confirmSkin and sets == 0)
    essential.refresh()
    confirmSkin()
    confirmSkin = nil
    assert(sets == 1 and cdm.ess_showIconBorder and cdm.ess_iconSkin == "SHADOW1" and cdm.uti_iconSkin == "DEFAULT",
        "a bar's border and chosen skin are applied in one write")
    -- A new default skin (Page.SelectDefault) marks the areas whose shape it
    -- does not fit; the mark is settled in that page action: by MSUF's report
    -- (the hook, one write per module, recorded in `refreshed`) or by the
    -- area's refresh after the apply. A report without a pick (an undo, a
    -- profile switch, a look edit) moves nothing; in combat nothing is marked.
    assert(byKey.suite_cdm_ess.write("DEFAULT") and cdm.ess_iconSkin == "DEFAULT")
    assert(not byKey.suite_actionbars.setShape("STAR"), "the action bars have no star")
    local report = hooks["MSUF_Suite_Options.shapes"]
    defaultShape, defaultSkin = "HEXAGON", "HEX1"
    sets = 0
    assert(byKey.suite_cdm_ess.setShape("HEXAGON") and byKey.suite_cdm_def.setShape("HEXAGON")
        and byKey.suite_cdm_uti.setShape("HEXAGON")
        and byKey.suite_actionbars.setShape("HEXAGON") and sets == 0 and cdm.ess_iconShape == 1,
        "setShape only marks the area")
    local refreshed = {}
    report(refreshed, "apply")
    assert(cdm.ess_iconShape == 5 and cdm.def_iconShape == 5 and bars.buttonShape == 5 and cdm.uti_iconShape == 1,
        "the report gives the marked areas the new default's shape")
    assert(sets == 2 and refreshed.cooldownManager and refreshed.actionbars, "one write per module")
    -- An undo restores the old default with no pick: the report moves nothing.
    defaultShape, defaultSkin = "RECTANGLE", "SQ1"
    sets = 0
    report({}, "apply")
    byKey.suite_cdm_ess.refresh()
    assert(sets == 0 and cdm.ess_iconShape == 5, "a report without a pick (an undo) must not move a shape")
    -- No report (the default's look was unchanged): the area's refresh settles the mark.
    assert(byKey.suite_cdm_ess.setShape("RECTANGLE"))
    byKey.suite_cdm_ess.refresh()
    assert(cdm.ess_iconShape == 1 and cdm.def_iconShape == 5, "the page's refresh settles the marked area")
    -- In combat the Suite refuses writes: nothing is marked, nothing waits.
    local lockdown = InCombatLockdown
    InCombatLockdown = function() return true end
    assert(not byKey.suite_cdm_def.setShape("RECTANGLE"), "no mark in combat")
    InCombatLockdown = lockdown
    sets = 0
    report({}, "combat")
    assert(sets == 0 and cdm.def_iconShape == 5, "a pick made in combat moves no shape later")
    assert(optionsNS.SetMany("cooldownManager", { def_iconShape = 1 }) and optionsNS.Set("actionbars", "buttonShape", 1))
    defaultShape, defaultSkin = nil, nil
    -- A custom bar row writes every custom bar, and a skin picked for bars
    -- of different shapes brings its shape to all of them in that write.
    assert(optionsNS.Set("cooldownManager", "c2_iconShape", 2) and byKey.suite_cdm_custom.shape() == "MIXED",
        "custom bars with different shapes must not answer the first bar's shape")
    assert(optionsNS.Set("cooldownManager", "c2_showIconBorder", false))
    sets = 0
    assert(not byKey.suite_cdm_custom.write("DARK2") and confirmSkin and sets == 0)
    byKey.suite_cdm_custom.refresh()
    confirmSkin()
    confirmSkin = nil
    assert(sets == 1)
    for i = 1, 6 do
        local bar = "c" .. i
        assert(cdm[bar .. "_iconSkin"] == "DARK2" and cdm[bar .. "_showIconBorder"], "custom bars need the border to follow their row")
    end
    assert(cdm.c2_iconShape == 1 and byKey.suite_cdm_custom.shape() == "RECTANGLE",
        "a skin picked for the custom bars sets every bar's shape")
    assert(byKey.suite_cdm_custom.write("SHADOW1"), "the custom bars' row, shapes matching")
    for i = 1, 6 do assert(cdm["c" .. i .. "_iconSkin"] == "SHADOW1", "custom bar " .. i .. " did not follow its row's skin") end
    -- A skin made for another shape comes with its shape in one write (the
    -- page's MatchShape then finds it matching): one module apply.
    assert(optionsNS.Set("cooldownManager", "uti_showIconBorder", true))
    sets = 0
    assert(byKey.suite_cdm_uti.write("ROUND1") and sets == 1 and cdm.uti_iconSkin == "ROUND1"
        and byKey.suite_cdm_uti.shape() == "CIRCLE", "a round skin and its shape in one write")
    sets = 0
    assert(byKey.suite_cdm_uti.write("DEFAULT") and sets == 1 and cdm.uti_iconShape == 2,
        "a pick with no skin to match leaves the shape")
    -- A new default moves only the custom bars that follow it: after a reset
    -- of c2 (c1 keeps its own skin) the row reads Like default, so the page's
    -- SelectDefault (MatchShape for every row that reads DEFAULT) reaches it,
    -- and only c2 takes the new shape; the others keep their round skin.
    assert(byKey.suite_cdm_custom.write("ROUND1"), "the custom bars take a round skin")
    for i = 1, 6 do assert(cdm["c" .. i .. "_iconShape"] == 2, "custom bar " .. i .. " takes the round skin's shape") end
    assert(byKey.suite_cdm_custom.read() == "ROUND1", "the row reads the bars' own skin")
    assert(optionsNS.SetMany("cooldownManager", { c2_iconSkin = "DEFAULT", c2_iconShape = 1 }), "one custom bar reset")
    assert(byKey.suite_cdm_custom.read() == "DEFAULT", "a custom bar that follows the default makes its row read Like default")
    defaultShape, defaultSkin = "HEXAGON", "HEX1"
    -- Page.SelectDefault matches the shape of a row that reads DEFAULT.
    if byKey.suite_cdm_custom.read() == "DEFAULT" then assert(byKey.suite_cdm_custom.setShape("HEXAGON")) end
    report({}, "apply")
    assert(cdm.c2_iconShape == 5, "the custom bar that follows the default takes its shape")
    for _, i in ipairs({ 1, 3, 4, 5, 6 }) do
        assert(cdm["c" .. i .. "_iconShape"] == 2 and cdm["c" .. i .. "_iconSkin"] == "ROUND1",
            "custom bar " .. i .. " with its own skin must keep its shape")
    end
    defaultShape, defaultSkin = nil, nil
    local reset = { ess_iconSkin = "DEFAULT", ess_iconShape = 1, uti_iconSkin = "DEFAULT", uti_iconShape = 1, def_iconShape = 1 }
    for i = 1, 6 do reset["c" .. i .. "_iconSkin"], reset["c" .. i .. "_iconShape"] = "DEFAULT", 1 end
    for key, value in pairs(borderBefore) do reset[key] = value end
    assert(optionsNS.SetMany("cooldownManager", reset) and optionsNS.Set("actionbars", "buttonShape", 1))
    HB.IconSkins = iconSkins
end

-- The suite ships English pages and never writes into MSUF's locale table.
assert(rawget(L, "Interface") == nil, "suite wrote a translation into MSUF's locale table")
assert(rawget(L, "Enable module") == "MSUF-eigene Übersetzung", "suite changed an MSUF translation")

-- The Shapes inventory includes the Aura icons dropdown only when the host offers that part.
do
    local frames = {
        version = 2,
        Parts = function() return { "unitFrames" } end,
        Label = function(part) return part == "auras" and "Aura icons" or part == "unitFrames" and "Unit frames" or nil end,
        Get = function() return "square" end,
        Revision = function() return 0 end,
    }
    Suite.HostBridge.FrameShapes = function() return frames end
end

-- Build every page and collect the keys its controls read.
local contexts = {}
for _, key in ipairs(expected) do
    local ctx = { key = key, width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
    ctx.entry = { sections = {} }
    current = ctx
    M.pages[key].build(ctx)
    -- A look column builds its rows when it first shows (these stubs run no OnShow): its tiles are the controls
    -- of the shapes settings.
    if key == "suite_shapes" then
        local looks = optionsNS.ShapesPage.ui.looks
        looks.frame.clip:SetWidth(700)
        looks.frame.scripts.OnShow()
    end
    -- This inventory visits category rows without opening their detail editors.
    -- The dedicated navigation contract covers the cold, selected-category build.
    if ctx.entry and ctx.entry.qualityOfLifeView then
        local view = ctx.entry.qualityOfLifeView
        for id in pairs(view.categories) do view:SelectCategory(id) end
        if view.categories.character then view:SelectCategory("character") end
    end
    -- The broad inventory deliberately visits each lazy minimap editor.
    -- Cold construction and selection isolation have their own contract.
    if ctx.minimapSections then
        for _, group in pairs(ctx.minimapSections.groups) do
            local selected = group.selected
            for _, source in ipairs(group.sources) do ctx.minimapSections:SelectMinimapSettings(source) end
            ctx.minimapSections:SelectMinimapSettings(selected)
        end
    end
    W.ActivateFixedPreviews(ctx)
    for _, fn in ipairs(ctx.refreshers) do fn() end
    -- Every built section is finished; a lazy one builds (and finishes) when it first opens.
    for _, section in ipairs(ctx.sections) do
        local entry = section._msuf2CollapsibleEntry
        local unopened = entry and entry._msuf2EnsureContent and not entry.contentBuilt
        assert(section.finished or unopened, key .. " section not finished: " .. section.sectionId)
    end
    assert(not ctx.headers, key .. " still has a redundant page header")
    contexts[key] = ctx
end
-- DataTexts runs on the editor shell (DataTextsShell.lua, pattern v2; replaces the old bar workspace
-- checks one to one): "All bars" is the first tab and the module switch and bar actions share the top
-- bar; a cold page builds only the shown part, navigation and preview selection never write settings
-- and queue no timer, a preview click selects its place, old section ids and every search target reveal
-- their bar and part, an unconfigured bar is never selected, and the preset gallery overlay shows
-- isolated static previews that follow the chosen style without writing or undo history.
do
    local ctx = contexts.suite_dataTexts
    local previousCurrent, previousTimer = current, C_Timer
    current = ctx
    local function Forbidden() error("DataText navigation queued a timer") end
    C_Timer = { After = Forbidden, NewTimer = Forbidden, NewTicker = Forbidden }
    local ui = assert(ctx.dataTextShell, "DataTexts does not run on the editor shell")
    local mod = optionsNS.EditorRegistry.Module("dataTexts")
    local nav = mod.nav
    local function Scope() return optionsNS.EditorRegistry.Scope(mod) end
    assert(mod.registry.Scopes()[1] == "allBars" and ui.selector.buttons[1].value == "allBars",
        "All bars must be the first DataTexts tab")
    assert(ui.enableSwitch.parent == ui.head and ui.topActions.addBar.parent == ui.head and ui.topActions.more.parent == ui.head and not ui.topActions.deleteBars,
        "DataTexts switch and bar actions must share the top bar")
    assert(Scope() == "allBars", "new Data bars page did not open on All bars")
    local function BuiltFor(bar)
        for _, widget in ipairs(ctx.widgets) do
            local key = widget.meta and widget.meta.settingKey
            if key and key:find("^msufsuite%.dataTexts%.bar" .. bar .. "%u") then return key end
        end
    end
    assert(not BuiltFor(2), "cold page eagerly built another bar's settings")
    assert(not mod.overlay.IsOpen(), "the cold page opened the preset gallery")
    local config, oldSource = S.Config("dataTexts"), S.Config("dataTexts").bar1Slot2
    local preview = assert(ui.preview, "the DataTexts editor has no preview")
    assert(#preview.entries == 3, "preview does not show configured DataTexts")
    preview.slots[2].scripts.OnClick(preview.slots[2])
    assert(config.bar1Slot2 == oldSource and Scope() == "bar1" and ui.inspectedKey == "place2",
        "preview click changed the source instead of selecting its inspector")
    do
        local limit = optionsNS.Suite.DataTextSlotLimit
        local lastKey = "bar1Slot" .. limit
        local savedFirst, savedLast = config.bar1Slot1, config[lastKey]
        config.bar1Slot1, config[lastKey] = 1, 2
        local add = optionsNS.DataTextsShellChips.Actions({ key = "places" }, "bar1")[1]
        assert(add.enabled(), "Add data is disabled when the first place is empty and the last is filled")
        local picker, picked = optionsNS.DataTextsSourcePicker
        local open = picker.Open
        picker.Open = function(_, bar, slot) picked = { bar, slot } end
        add.click(ui.head)
        picker.Open = open
        config.bar1Slot1, config[lastKey] = savedFirst, savedLast
        assert(picked and picked[1] == 1 and picked[2] == 1, "Add data did not open the first empty place")
    end
    local coldCount = #ctx.widgets
    local section = ctx.entry._msuf2ResolveMissingSection("suite_dataTexts_bar2_slot12")
    assert(section and Scope() == "bar2" and ui.inspectedKey == "place12",
        "cold exact search did not reveal the correct bar and slot")
    local count = #ctx.widgets
    ctx.entry._msuf2ResolveMissingSection("suite_dataTexts_bar2_slot12")
    assert(#ctx.widgets == count and count > coldCount, "warm navigation rebuilt controls")
    -- A bar on the shared style shows its appearance on All bars (its own style would list bar2... keys).
    assert(not config.bar2StyleOverride and nav.Reveal("backgroundOpacity", { quiet = true }) and Scope() == "allBars",
        "the shared background opacity is not revealable on All bars")
    local function Bound(controlId)
        for _, widget in ipairs(ctx.widgets) do
            if widget.meta and widget.meta.controlId == controlId then return widget end
        end
    end
    local extra = assert(Bound("menu2.suite_dataTexts.dataTexts.backgroundOpacity"),
        "revealing the bar's appearance did not expose its advanced settings")
    assert(extra:IsVisible(), "advanced appearance is still hidden in a nested panel")
    local expandedCount = #ctx.widgets
    nav.Reveal("backgroundOpacity", { quiet = true })
    assert(#ctx.widgets == expandedCount, "revealing a setting again rebuilt its controls")
    assert(ctx.entry._msuf2ResolveMissingSection("suite_dataTexts_bar999") == nil and Scope() == "allBars",
        "unconfigured bar can be selected through search")
    -- Materialize the cold index through its own targets, then the ordinary
    -- all-page contract below proves each advertised exact control resolves.
    for _, rule in ipairs(Suite.SuiteCatalog.dataTexts.getControls(config)) do
        local target = optionsNS.DataTextSearchTarget(rule)
        if target then ctx.entry._msuf2ResolveMissingSection(target) end
    end
    local overlay = ctx.entry._msuf2ResolveMissingSection("suite_dataTexts_presets")
    local content = mod.overlay.Current()
    assert(overlay == mod.overlay.frame and content and content.overlay == "addBar", "the presets section did not open the gallery")
    local gallery = assert(content.special and content.special.dataTextCards, "the gallery overlay has no cards")
    assert(#gallery == 7, "starter gallery lost a preset")
    local modern = gallery[7]
    assert(modern.preset.id == "modern" and modern.config["bar" .. modern.bar .. "Look"] == 5,
        "the Modern preset did not preview its own default style")
    local before, historyBefore = {}, historyWrites
    for key, value in pairs(config) do before[key] = value end
    local picker = assert(Bound("menu2.suite_dataTexts.dataTexts.presets.look"), "preset style chooser missing")
    picker.set(1)
    for _, card in ipairs(gallery) do
        local cardPreview = card.preview
        assert(card.config ~= config and cardPreview.options.interactive == false and cardPreview.options.compact,
            "preset card is not an isolated static preview")
        local expectedLook = card.preset.id == "antique" and config.look or 1
        assert(card.config["bar" .. card.bar .. "Look"] == expectedLook,
            "preset thumbnail ignored chosen MSUF style or replaced Antique styling")
    end
    assert(historyWrites == historyBefore, "previewing a style created an undo checkpoint")
    for key, value in pairs(config) do assert(before[key] == value, "preset preview mutated saved configuration: " .. key) end
    optionsNS.DataTextPage.CloseGallery()
    assert(not mod.overlay.IsOpen(), "the gallery did not close")
    -- The preview paints the shown bar's own style.
    mod.adapter.SetScope("bar1")
    local real = Suite.DataTextEffectiveStyle
    local painted
    Suite.DataTextEffectiveStyle = function(settings, bar)
        painted = bar
        return real(settings, bar)
    end
    ui.preview:Refresh()
    Suite.DataTextEffectiveStyle = real
    assert(painted == 1, "preview did not resolve the selected bar's actual style")
    C_Timer, current = previousTimer, previousCurrent
end

do
    local qol = contexts.suite_qualityOfLife
    local rows = assert(qol.qualityOfLifeFeatureRows)
    local resolver = assert(qol.entry and qol.entry._msuf2ResolveMissingSection,
        "Quality of Life lost exact navigation to virtual feature sections")
    local actionId = "suite_qualityOfLife_actionTracker_action_tracker"
    local action = assert(rows[actionId])
    assert(action.hasDetails and not action.details and not action.colorShortcut,
        "Quality of Life built hidden action tracker settings eagerly")
    local resolved = resolver(actionId)
    assert(resolved == action.details and action.colorShortcut,
        "Quality of Life search did not lazily reveal action tracker settings")
    do
        local dots, available = action.colorShortcut, optionsNS.Available
        local target = assert(dots.options.getTargets()[1])
        optionsNS.Available = function(id)
            if id == "actionTracker" then return false, "Unavailable with the current settings." end
            return available(id)
        end
        for _, refresh in ipairs(qol.refreshers) do refresh() end
        assert(dots.enabled == false and dots.disabledReason and dots.disabledReason(),
            "Unavailable feature colors need disabled header dots with a reason")
        assert(target.isEnabled and not target.isEnabled() and target.set(1, 0, 0) == false,
            "An open picker can still change an unavailable feature")
        optionsNS.Available = available
        for _, refresh in ipairs(qol.refreshers) do refresh() end
        assert(dots.enabled and target.isEnabled(), "Feature colors did not recover")
    end
    local cachedDetails = action.details
    assert(resolver(actionId) == cachedDetails and action.details == cachedDetails,
        "Quality of Life rebuilt already materialized settings")
    local combatLogId = "suite_qualityOfLife_combatLog_log_dungeons"
    local combatLog = assert(rows[combatLogId])
    local actionEntry = action.body._msuf2CollapsibleEntry
    assert(actionEntry.open and action.row == actionEntry.outer and action.toggle == actionEntry.featureSwitch,
        "feature details must use the native accordion and header switch")
    resolver(combatLogId)
    assert(combatLog.body._msuf2CollapsibleEntry.open and actionEntry.open
        and qol.entry.qualityOfLifeView.selected == "groups",
        "feature navigation must keep independent native accordion state")
    actionEntry.header.scripts.OnClick(actionEntry.header)
    assert(not actionEntry.open and not action.details:IsShown(), "native header did not close details")
    resolver(actionId)
    local finderId = "suite_qualityOfLife_groupFinderDoubleClick_group_finder_double_click"
    local finder = assert(rows[finderId])
    assert(finder.hasDetails and resolver(finderId) == finder.details,
        "group finder quick apply and saved note settings must remain reachable")
    local autoQueueId = "suite_qualityOfLife_mythicAutoQueue_mythic_auto_queue"
    local autoQueue = assert(rows[autoQueueId])
    assert(autoQueue.hasDetails and resolver(autoQueueId) == autoQueue.details,
        "Mythic+ Auto Queue options must remain reachable")
    local autoQueueSpec = S.catalog.mythicAutoQueue
    assert(autoQueueSpec.optIn and autoQueueSpec.automation and autoQueueSpec.defaultEnabled == false
        and autoQueueSpec.rules.roleCheck.default and autoQueueSpec.rules.invites.default,
        "Mythic+ Auto Queue must require opt-in and preserve its independent action defaults")
    local simpleId = flavor == "Forever" and "suite_qualityOfLife_questRewardValue_quest_reward_value"
        or "suite_qualityOfLife_characterUpgradeWindow_upgrade_equipment"
    local simple = assert(rows[simpleId])
    assert(not simple.hasDetails and not simple.details and not simple.settings
        and resolver(simpleId) == simple.row,
        "one-switch Quality of Life feature should remain a direct compact row")
    assert(qol.entry.sections[simpleId] == nil and qol.entry.sections[actionId] == action.body,
        "stable feature IDs must resolve to native sections or direct switch rows")
    local repairId = "suite_qualityOfLife_qol_repair"
    local repair = assert(rows[repairId])
    assert(resolver(repairId) == repair.details and repair.details,
        "old merchant feature route did not open its settings")
    assert(qol.entry.qualityOfLifeView.selected == "lootMerchants"
        and qol.entry.qualityOfLifeView.panels.lootMerchants.frame:IsShown(),
        "old merchant feature route did not switch to its category")
    for sectionId, record in pairs(rows) do
        if record.hasDetails then
            assert(resolver(sectionId) == record.details and record.details,
                "Quality of Life detail panel could not be opened by its stable section ID")
        end
    end
    for _, refresh in ipairs(qol.refreshers) do refresh() end
end
do
    local plates = S.Config("nameplates")
    local enabled, look = plates.enabled, plates.enemyLook
    plates.enabled, plates.enemyLook = false, 2
    assert(optionsNS.Set("nameplates", "enemyLook", 1)
        and plates.enabled and plates.enemyLook == 1,
        "choosing Candies left an older Forever nameplate module disabled")
    plates.enabled, plates.enemyLook = enabled, look
end
-- A page refresh asks for module availability once per module, not once per
-- control; the next refresh asks again.
do
    local availability, calls = S.Availability, {}
    S.Availability = function(id)
        calls[id] = (calls[id] or 0) + 1
        return availability(id)
    end
    current = contexts.suite_damageMeter
    -- The first visit opens on the looks (DamageMeterLooks.lua), which ask nothing; the settings' controls ask.
    if optionsNS.DamageMeterLooks.Active() then optionsNS.DamageMeterLooks.Leave() end
    M.RequestRefresh()
    assert(calls.damageMeter == 1, "one Damage Meter refresh asked its availability "
        .. tostring(calls.damageMeter) .. " times")
    M.RequestRefresh()
    assert(calls.damageMeter == 2, "a second Damage Meter refresh asked its availability "
        .. tostring(calls.damageMeter - 1) .. " times")
    S.Availability = availability
end
(function()
    -- New installs use Mapko; switching to the retained preset still restores
    -- all legacy offsets and native sizing tested below.
    assert(optionsNS.Set("nameplates", "enemyLook", 4))
    local mapkoHealth = assert(registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.Health"])
    local mapkoCast = assert(registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.Cast"])
    mapkoHealth.previewUI:Paint()
    assert(mapkoHealth.width == 206 and mapkoHealth.height == 20
        and mapkoCast.width == 206 and mapkoCast.height == 10,
        "Mapko preview bar dimensions differ between Retail and Forever")
    assert(optionsNS.Set("nameplates", "enemyLook", 1))
    assert(optionsNS.Set("nameplates", "enemyPreviewRole", 1))
    assert(S.Config("nameplates").enemyLook == 1
        and S.Config("nameplates").enemyEliteMarker == false
        and S.Config("nameplates").enemyQuestMarker == true
        and S.Config("nameplates").enemyNeutralEnabled == true
        and S.Config("nameplates").enemyNeutralColor == "ffcb35"
        and S.Config("nameplates").enemyUnitFrameColors == false
        and S.Config("nameplates").enemyCasterColor == "00d1ff"
        and S.Config("nameplates").enemyTextOutline == 4,
        "Candies must use its own neutral and caster colors with SLUG and no extra elite markers")
    local function Control(key) return assert(registeredControls["menu2.suite_nameplates.nameplates.preview." .. key], key) end
    local name, cast, health = Control("enemy.Name"), Control("enemy.Cast"), Control("enemy.Health")
    local ui = name.previewUI
    if ui.expander then ui.expander:Open() end
    assert(ui.previewRole == nil, "nameplate preview must start with the saved enemy type")
    local plates = S.Config("nameplates")
    if flavor == "Forever" then
        assert(plates.enemyLevelAppearance == 1,
            "Forever Candies did not default to the plain level number")
    end
    local originalSize = plates.nativeSize
    plates.nativeSize = 2
    ui:Paint()
    local smallWidth = health.width
    plates.nativeSize = 6
    ui:Paint()
    assert(health.width > smallWidth, "Blizzard plate size did not scale preview health bars")
    plates.nativeSize = originalSize
    plates.enemyHealthWidthDelta, plates.enemyHealthHeightDelta = 0, 0
    ui:Paint()
    local nativeWidth, nativeHeight, castWidth = health.width, health.height, cast.width
    local followHealth = plates.enemyLook ~= 2 and plates.enemy and plates.enemyCastWidthMode == 2
    plates.enemyHealthWidthDelta, plates.enemyHealthHeightDelta = 73, 7
    ui:Paint()
    assert(health.width == nativeWidth + 73 and health.height == nativeHeight + 7
        and cast.width == castWidth + (followHealth and 73 or 0),
        "enemy health dimensions diverged from the native preview geometry")
    plates.enemyHealthWidthDelta, plates.enemyHealthHeightDelta = 0, 0
    ui:Paint()
    local debuffs = Control("enemy.Auras")
    local buffs, control = Control("enemy.Buffs"), Control("enemy.ControlAura")
    local debuffBaseY = debuffs.points[1][5]
    local buffBaseX, controlBaseY = buffs.points[1][4], control.points[1][5]
    assert(debuffs.points[1][1] == "BOTTOMLEFT" and debuffs.points[1][2] == health
        and debuffs.points[1][3] == "TOPLEFT" and debuffs.points[1][4] == 0,
        "debuff preview must start at Blizzard's health container left edge")
    assert(buffs.points[1][1] == "RIGHT" and buffBaseX == -5
        and control.points[1][1] == "LEFT" and control.points[1][2] == health,
        "buff and control preview lost their native side anchors")
    plates.enemyAurasOffsetX, plates.enemyAurasOffsetY = -14, 9
    plates.enemyBuffsOffsetX, plates.enemyControlAuraOffsetY = 13, -7
    plates.enemyNameOffsetX, plates.enemyNameOffsetY = 25, -8
    ui:Paint()
    assert(debuffs.points[1][4] == -14 and debuffs.points[1][5] == debuffBaseY + 9
        and buffs.points[1][4] == buffBaseX + 13
        and control.points[1][5] == controlBaseY - 7,
        "aura preview positions must follow their own saved offsets")
    plates.enemyAurasOffsetX, plates.enemyAurasOffsetY = 0, 0
    plates.enemyBuffsOffsetX, plates.enemyControlAuraOffsetY = 0, 0
    plates.enemyNameOffsetX, plates.enemyNameOffsetY = 0, 0
    ui:Paint()
    if flavor == "Forever" then
        local level = Control("enemy.Level")
        assert(health.width == 133 and cast.width == 166 and cast.height == 6 and level.width == 24,
            "Forever preview ignored Candies' plain number or Camelot bar width")
        assert(level:IsShown() and level.points[1][1] == "RIGHT"
            and level.points[1][2] == health,
            "Forever Candies preview did not place the plain number left of health")
        plates.levelAppearance = 2
        ui:Paint()
        assert(level.width == 28 and level.points[1][1] == "LEFT"
            and level.points[1][2] == health,
            "Forever Blizzard badge option did not move the preview level right")
        plates.levelAppearance = 1
        ui:Paint()
        local oldSetup = NamePlateSetupOptions
        NamePlateSetupOptions = { useClassicHealthBar = true, horizontalScale = 1,
            verticalScale = 1, classificationScale = 1, insetWidth = 12,
            playerLevelDiffWidth = 28 }
        ui:Paint()
        assert(health.width == 70.75 and cast.width == 103.75
            and Suite.NameplateStyle.ClassicNativePlate(2),
            "Forever preview ignored the effective Classic layout")
        assert(debuffs.points[1][4] == -3.5,
            "Classic debuffs must start at the container edge, left of the inset bar")
        NamePlateSetupOptions = oldSetup
        ui:Paint()
    end
    -- The editor creates the friendly preview handles on demand.
    ui:EnsureSample("friendly")
    for _, prefix in ipairs({ "enemy", "friendly" }) do
        for _, element in ipairs(Suite.NameplateStyle.Elements) do
            local handle = Control(prefix .. "." .. element.key)
            local scope = optionsNS.NameplatesPreviewState.SampleScope(ui, prefix)
            local x = optionsNS.NameplatesRegistry.Stored(scope, prefix .. element.key .. "OffsetX")
            local y = optionsNS.NameplatesRegistry.Stored(scope, prefix .. element.key .. "OffsetY")
            assert(handle.keyX == x and handle.keyY == y
                and handle.scripts.OnMouseDown and handle.scripts.OnMouseUp
                and handle.scripts.OnKeyDown,
                "nameplate element has no interactive drag or keyboard editor: " .. prefix .. "." .. element.key)
        end
    end
    -- The open editor plays the cast (NameplatesPreviewMotion); the compact strip keeps a still example fill.
    local progress, castSample = cast._npProgress, ui.samplesByPrefix.enemy
    assert(progress.kind == "StatusBar" and progress.minValue == 0 and progress.maxValue == 100
        and progress:GetStatusBarTexture().texture and castSample.animateCast and castSample.castMover,
        "cast preview must have an actual Blizzard StatusBar fill")
    castSample.castMover(1.5)
    assert(progress.value == 50, "the editor's cast preview does not play its cast")
    ui.expander:Close()
    -- Compacting paints next frame (leaving the page hides it before then); settle that frame here.
    ui.host.flush()
    assert(not castSample.animateCast and progress.value == 65, "the compact cast preview is not a still example fill")
    ui.expander:Open()
    assert(cast._npProgress:GetStatusBarTexture().texture == "ui-castingbar-filling-standard",
        "cast preview must show Blizzard's cast appearance")
    for _, element in ipairs({ "Classification", "CastIcon", "CastShield", "CastTarget" }) do
        assert(Control("enemy." .. element).scripts.OnMouseDown, "missing native icon drag handle: " .. element)
    end
    assert(S.catalog.nameplates.rules.friendlyNamesOnly.section == "friendly"
        and S.catalog.nameplates.rules.friendlyGroupOnly == nil,
        "friendly player display must be one control in Friendly appearance")
    S.Set("nameplates", "friendlyNamesOnly", 3)
    assert(ui.sampleCells.enemy:IsShown() and not ui.sampleCells.friendly:IsShown(),
        "preview must show only one plate at a time")
    optionsNS.ShowNameplatesSample("friendly", "friendly")
    assert(not ui.sampleCells.enemy:IsShown() and ui.sampleCells.friendly:IsShown(),
        "friendly sample did not replace the enemy sample")
    ui:Paint()
    assert(Control("friendly.Name"):IsShown())
    -- "Outside your group" is a switch of the preview toolbar's Sample menu (owner rule 7).
    local Tools = optionsNS.NameplatesEditorTools
    assert(Tools.ToggleSample(ui, "friendlyGroup") and ui.friendlyOutsider, "the outsider sample did not switch on")
    assert(not Control("friendly.Name"):IsShown(), "outsider name survived group-only preview")
    assert(Tools.ToggleSample(ui, "friendlyGroup") and not ui.friendlyOutsider, "the outsider sample did not switch off")
    assert(Control("friendly.Name"):IsShown(), "group member name missing in preview")
    S.Set("nameplates", "friendlyNamesOnly", 2)
    assert(ui.body.selectionDeps and ui.body.selectionBar:IsShown()
        and name.scripts.OnMouseDown and cast.scripts.OnMouseDown
        -- The editor drags by hand (manualDrag: mouse down, cursor follow, mouse up).
        and Control("friendly.Name").scripts.OnMouseDown and Control("friendly.Name").scripts.OnMouseUp,
        "nameplate preview must expose the UF/GF selection strip and direct drag handles")
    optionsNS.ShowNameplatesSample("enemy", "enemy")
    ui:Select(health)
    assert(ui.sizeBar.visibleFields[1].frame:IsShown() and ui.sizeBar.visibleFields[2].frame:IsShown()
        and ui.sizeBar.visibleFields[1].source.label == "Width" and ui.sizeBar.visibleFields[2].source.label == "Height"
        and tonumber(ui.sizeBar.visibleFields[1].box.text) == nativeWidth
        and tonumber(ui.sizeBar.visibleFields[2].box.text) == nativeHeight
        and ui.body.selectionBar.height == 24,
        "health selection did not reveal width and height beside X/Y")
    local selectionBar = ui.body.selectionBar
    selectionBar:SetWidth(640)
    selectionBar.scripts.OnSizeChanged()
    local function CheckSizeFields(width)
        assert(not selectionBar.openButton:IsShown() and not selectionBar.resetButton:IsShown(),
            "nameplates showed duplicate global open or reset buttons")
        local first, second = unpack(ui.sizeBar.visibleFields)
        assert(first and second and first.frame:IsShown() and second.frame:IsShown()
            and first.resetButton:IsShown() and second.resetButton:IsShown(), "size fields or their individual resets disappeared")
        assert(first.frame:GetWidth() <= width and second.frame:GetWidth() <= width,
            "size fields overflow the selection area")
    end
    CheckSizeFields(640)
    selectionBar:SetWidth(785)
    selectionBar.scripts.OnSizeChanged()
    CheckSizeFields(785)
    ui.sizeBar.visibleFields[1].plus.scripts.OnClick()
    ui.sizeBar.visibleFields[2].box.scripts.OnEditFocusGained(ui.sizeBar.visibleFields[2].box)
    ui.sizeBar.visibleFields[2].box:SetText(tostring(nativeHeight + 5))
    ui.sizeBar.visibleFields[2].box.scripts.OnEditFocusLost(ui.sizeBar.visibleFields[2].box)
    assert(plates.enemyHealthWidthDelta == 1 and plates.enemyHealthHeightDelta == 5
        and health.width == nativeWidth + 1 and health.height == nativeHeight + 5,
        "selected health size controls did not change runtime settings and preview")
    ui:ResetHandle(health)
    for _, field in ipairs(ui.sizeBar.visibleFields) do field.resetButton.scripts.OnClick(field.resetButton) end
    assert(plates.enemyHealthWidthDelta == 0 and plates.enemyHealthHeightDelta == 0,
        "selected health reset did not restore its dimensions")
    S.Set("nameplates", "friendlyNamesOnly", 4)
    ui:Paint()
    optionsNS.ShowNameplatesSample("friendly", "friendly")
    local friendlyHealth = Control("friendly.Health")
    local friendlyNativeWidth, friendlyNativeHeight = friendlyHealth.width, friendlyHealth.height
    ui:Select(friendlyHealth)
    assert(ui.sizeBar.visibleFields[1].frame:IsShown() and ui.sizeBar.visibleFields[2].frame:IsShown()
        and tonumber(ui.sizeBar.visibleFields[1].box.text) == friendlyNativeWidth
        and tonumber(ui.sizeBar.visibleFields[2].box.text) == friendlyNativeHeight,
        "friendly health selection did not expose its native dimensions")
    ui.sizeBar.visibleFields[1].plus.scripts.OnClick()
    assert(plates.friendlyHealthWidthDelta == 1 and friendlyHealth.width == friendlyNativeWidth + 1,
        "friendly health width did not update its preview and runtime setting: "
            .. tostring(plates.friendlyHealthWidthDelta) .. "/" .. tostring(friendlyHealth.width)
            .. "/" .. tostring(friendlyNativeWidth) .. "/" .. tostring(friendlyHealth:IsShown()))
    ui:ResetHandle(friendlyHealth)
    for _, field in ipairs(ui.sizeBar.visibleFields) do field.resetButton.scripts.OnClick(field.resetButton) end
    assert(plates.friendlyHealthWidthDelta == 0, "friendly health size reset failed")
    S.Set("nameplates", "friendlyNamesOnly", 2)
    optionsNS.ShowNameplatesSample("enemy", "enemy")
    ui:Select(name)
    assert(ui.sizeBar.visibleFields[1].frame:IsShown() and not ui.sizeBar.visibleFields[2]
        and ui.sizeBar.visibleFields[1].source.label == "Font size",
        "name selection showed an unsupported independent width or height")
    plates.enemyCastWidthMode, plates.enemyCastHeight = 1, 0
    ui:Paint()
    ui:Select(cast)
    local baseCastWidth, baseCastHeight = cast.width, cast.height
    assert(ui.sizeBar.visibleFields[1].frame:IsShown() and ui.sizeBar.visibleFields[2].frame:IsShown()
        and tonumber(ui.sizeBar.visibleFields[1].box.text) == math.floor(baseCastWidth + 0.5)
        and ui.sizeBar.visibleFields[2].box.text == optionsNS.Tr("Auto") and math.floor(ui.sizeBar.visibleFields[2].source.auto() + .5) == math.floor(baseCastHeight + .5),
        "castbar selection did not expose both current dimensions")
    ui.sizeBar.visibleFields[1].plus.scripts.OnClick()
    ui.sizeBar.visibleFields[2].box.scripts.OnEditFocusGained(ui.sizeBar.visibleFields[2].box)
    ui.sizeBar.visibleFields[2].box:SetText("28")
    ui.sizeBar.visibleFields[2].box.scripts.OnEditFocusLost(ui.sizeBar.visibleFields[2].box)
    assert(plates.enemyCastWidthDelta == 1 and plates.enemyCastHeight == 28
        and cast.width == baseCastWidth + 1 and cast.height == 28,
        "inline cast dimensions did not update the profile and preview")
    ui:ResetHandle(cast)
    for _, field in ipairs(ui.sizeBar.visibleFields) do field.resetButton.scripts.OnClick(field.resetButton) end
    assert(plates.enemyCastWidthDelta == 0 and plates.enemyCastHeight == 0
        and cast.width == baseCastWidth and cast.height == baseCastHeight,
        "castbar reset did not restore automatic size")
    local castRules = optionsNS.catalog.nameplates.rules
    assert(optionsNS.RuleEnabled("nameplates", castRules.enemyCastWidthDelta), "active skin cast size rule is disabled")
    S.Set("nameplates", "enemy", false)
    ui:Paint()
    assert(not ui.sizeBar.visibleFields[1] and not ui.sizeBar.visibleFields[2]
        and not optionsNS.RuleEnabled("nameplates", castRules.enemyCastWidthDelta)
        and not optionsNS.RuleEnabled("nameplates", castRules.enemyCastHeight)
        and not optionsNS.RuleEnabled("nameplates", castRules.enemyCastIconSize),
        "disabled enemy skin still offers cast size edits")
    S.Set("nameplates", "enemy", true)
    ui:Paint()
    ui:Select(Control("enemy.Auras"))
    assert(ui.sizeBar.visibleFields[1].source.label == "Size" and not ui.sizeBar.visibleFields[2],
        "Blizzard aura scale did not appear as a single uniform size")
    local auraScale = plates.auraEnemyDebuffScale
    local sharedScale = plates.auraScalePercent
    ui.sizeBar.visibleFields[1].plus.scripts.OnClick()
    assert(plates.auraEnemyDebuffScale > auraScale and plates.auraScalePercent == sharedScale,
        "aura size control did not update the selected enemy debuff lane")
    ui:ResetHandle(Control("enemy.Auras"))
    for _, field in ipairs(ui.sizeBar.visibleFields) do field.resetButton.scripts.OnClick(field.resetButton) end
    assert(plates.auraEnemyDebuffScale == castRules.auraEnemyDebuffScale.default,
        "aura reset did not restore the enemy debuff lane scale")
    ui:Select(nil)
    optionsNS.ShowNameplatesSample("enemy", "enemy")
    local elite = Control("enemy.Classification")
    local ex, ey = 10, 20
    GetCursorPosition = function() return ex, ey end
    elite.scripts.OnMouseDown(elite, "LeftButton")
    ex, ey = 30, 11
    elite.scripts.OnMouseUp(elite, "LeftButton")
    assert(S.Config("nameplates").enemyClassificationOffsetX == 20
        and S.Config("nameplates").enemyClassificationOffsetY == -9, "native elite icon drag did not save")
    ui:ResetHandle(elite)
    for _, field in ipairs(ui.sizeBar.visibleFields) do field.resetButton.scripts.OnClick(field.resetButton) end
    assert(S.Config("nameplates").enemyClassificationOffsetX == 0)
    local cx, cy = 100, 200
    GetCursorPosition = function() return cx, cy end
    name.GetEffectiveScale = function() return 0.75 end
    name.scripts.OnMouseDown(name, "LeftButton")
    -- The editor draws the drag itself (manualDrag): the press selects and arms it, frames follow the pointer.
    assert(ui.body._selectedHandle == name and ui.kit.drag and ui.kit.drag.entry.region == name and name.scripts.OnUpdate,
        "click/drag did not select the element")
    cx, cy = 115, 194
    name.scripts.OnMouseUp(name, "LeftButton")
    assert(S.Config("nameplates").enemyNameOffsetX == 20 and S.Config("nameplates").enemyNameOffsetY == -8,
        "scaled mouse drag did not persist name offsets")
    local historyBefore = historyWrites
    name.scripts.OnMouseDown(name, "LeftButton")
    name.scripts.OnMouseUp(name, "LeftButton")
    assert(historyWrites == historyBefore, "selection-only click wrote a profile/history entry")
    name.scripts.OnKeyDown(name, "RIGHT")
    assert(S.Config("nameplates").enemyNameOffsetX == 21, "arrow key did not nudge selected name")
    -- The preview kit's handle controller keeps the menu's 10-pixel steps (Shift or Ctrl), passes
    -- Escape to the menu, and ends hover and drag on the element exactly as the preview's own code did.
    IsShiftKeyDown = function() return true end
    name.scripts.OnKeyDown(name, "RIGHT")
    IsShiftKeyDown = function() return false end
    assert(S.Config("nameplates").enemyNameOffsetX == 31, "Shift must step a preview element by 10")
    IsControlKeyDown = function() return true end
    name.scripts.OnKeyDown(name, "LEFT")
    IsControlKeyDown = function() return false end
    assert(S.Config("nameplates").enemyNameOffsetX == 21, "Ctrl must step a preview element by 10")
    name.scripts.OnKeyDown(name, "UP")
    assert(S.Config("nameplates").enemyNameOffsetY == -7 and name.propagateKeyboard == false,
        "a nudged arrow must not reach the game")
    name.scripts.OnKeyDown(name, "DOWN")
    assert(S.Config("nameplates").enemyNameOffsetY == -8, "down must undo up")
    ui:Select(nil)
    name.scripts.OnKeyDown(name, "RIGHT")
    assert(S.Config("nameplates").enemyNameOffsetX == 21 and name.propagateKeyboard == true,
        "an arrow with nothing selected must go on to the game")
    ui.body.scripts.OnKeyDown(ui.body, "ESCAPE")
    assert(ui.body.propagateKeyboard == true and not ui.body._selectedHandle, "idle Nameplates preview swallowed Escape")
    ui:Select(name)
    assert(name.keyboardEnabled == true and ui.body._selectedHandle == name, "selecting hands the element the keyboard")
    -- Hovering an element lights its row in the parts list (the old hint strip is gone: owner rule 7).
    -- (A homes list marks the part's home row: model.LinkDef.)
    local nameRow, nameDef = nil, optionsNS.NameplatesElements.ForHandle(name)
    local linkDef = ui.elementPanel.model.LinkDef
    if linkDef then nameDef = linkDef(ui, nameDef) end
    for _, row in ipairs(ui.elementPanel.rows) do
        if row.def == nameDef then nameRow = row end
    end
    assert(nameRow and not nameRow.linked:IsShown(), "the name has no parts list row")
    name.scripts.OnEnter(name)
    assert(nameRow.linked:IsShown(), "hovering an element must mark its part in the list")
    name.scripts.OnLeave(name)
    assert(not nameRow.linked:IsShown(), "leaving must clear the part's mark")
    assert(ui.kit and ui.host and ui.handles == ui.kit.list, "the nameplate preview runs on the kit")
    -- Order, not count: what a selection, a press, a repaint, a release, Escape and an arrow do to the
    -- keyboard, the selection bar and the settings, as the old code did them (it is the oracle).
    do
        local order = {}
        local function Log(entry) order[#order + 1] = entry end
        local setBindings, sbRefresh, setMany = M.SetPreviewArrowBindings, M.PreviewSelectionBar.Refresh, optionsNS.SetMany
        M.SetPreviewArrowBindings = function(box, enabled, spec) Log("bindings:" .. tostring(enabled)); return setBindings(box, enabled, spec) end
        M.PreviewSelectionBar.Refresh = function(box) Log("sb"); return sbRefresh(box) end
        optionsNS.SetMany = function(id, values) Log("write"); return setMany(id, values) end
        for _, element in ipairs(ui.handles) do
            local keyboard = element.EnableKeyboard
            element.EnableKeyboard = function(self, on) Log("keyboard:" .. self._key .. ":" .. tostring(on)); return keyboard(self, on) end
        end
        -- A drag starts once the pointer travels (a frame of the follow) and ends on release or Escape;
        -- the editor's snapper begins and ends with it (NameplatesEditor TrackHandleDrag).
        local snapper, mouseDown = ui.snapper, IsMouseButtonDown
        local begin, finish, moving = snapper.Begin, snapper.End, false
        snapper.Begin = function(self, region) moving = true; Log("startMoving"); return begin(self, region) end
        snapper.End = function(self)
            if moving then Log("stopMoving") end
            moving = false
            return finish(self)
        end
        IsMouseButtonDown = function() return true end
        local function Took()
            local out = order
            order = {}
            return out
        end
        local function InOrder(entries, ...)
            local at = 1
            for _, want in ipairs({ ... }) do
                local found
                for i = at, #entries do
                    if entries[i] == want then found = i; break end
                end
                assert(found, "'" .. want .. "' missing or out of order in: " .. table.concat(entries, " "))
                at = found + 1
            end
        end
        ui:Select(nil)
        Took()
        ui:Select(name)
        InOrder(Took(), "keyboard:enemy.Name:true", "bindings:true", "sb")
        ui:Select(cast)
        InOrder(Took(), "keyboard:enemy.Name:false", "keyboard:enemy.Cast:true", "bindings:true", "sb")
        ui:Select(nil)
        Took()
        local x0 = S.Config("nameplates").enemyNameOffsetX
        cx, cy = 100, 200
        name.scripts.OnMouseDown(name, "LeftButton")
        cx = cx + 12
        name.scripts.OnUpdate(name, 0)
        InOrder(Took(), "keyboard:enemy.Name:true", "bindings:true", "sb", "startMoving")
        -- A repaint in the middle of a drag leaves the drag alone.
        ui:Paint()
        Took()
        name.scripts.OnMouseUp(name, "LeftButton")
        InOrder(Took(), "stopMoving", "write")
        assert(S.Config("nameplates").enemyNameOffsetX == x0 + math.floor(12 / name:GetEffectiveScale() + .5),
            "a repaint during the drag took the drag away")
        -- Escape ends a drag without writing.
        local x1 = S.Config("nameplates").enemyNameOffsetX
        name.scripts.OnMouseDown(name, "LeftButton")
        Took()
        cx = cx + 30
        name.scripts.OnUpdate(name, 0)
        name.scripts.OnKeyDown(name, "ESCAPE")
        assert(name.propagateKeyboard, "selected handle swallowed Escape")
        ui.body.scripts.OnKeyDown(ui.body, "ESCAPE")
        assert(ui.body.propagateKeyboard, "canvas swallowed Escape while cancelling a drag")
        local escaped = Took()
        InOrder(escaped, "stopMoving")
        name.scripts.OnMouseUp(name, "LeftButton")
        for _, entry in ipairs(escaped) do assert(entry ~= "write", "Escape wrote the drag") end
        assert(S.Config("nameplates").enemyNameOffsetX == x1 and ui.body._selectedHandle == nil, "Escape kept the drag or the selection")
        ui:Select(name)
        Took()
        name.scripts.OnKeyDown(name, "RIGHT")
        local nudged = Took()
        InOrder(nudged, "write")
        for _, entry in ipairs(nudged) do assert(entry ~= "startMoving" and entry ~= "stopMoving", "an arrow moved the element by hand") end
        M.SetPreviewArrowBindings, M.PreviewSelectionBar.Refresh, optionsNS.SetMany = setBindings, sbRefresh, setMany
        snapper.Begin, snapper.End, IsMouseButtonDown = begin, finish, mouseDown
        ui:Select(nil)
    end
    -- The drag threshold counts raw screen pixels, whatever the UI scale: 2 pixels never drag, 3 always do.
    for _, scale in ipairs({ 0.5, 2 }) do
        name.GetEffectiveScale = function() return scale end
        ui:Select(nil)
        local before = S.Config("nameplates").enemyNameOffsetX
        cx, cy = 100, 200
        name.scripts.OnMouseDown(name, "LeftButton")
        cx = cx + 2
        name.scripts.OnMouseUp(name, "LeftButton")
        assert(S.Config("nameplates").enemyNameOffsetX == before, "two pixels dragged at UI scale " .. scale)
        name.scripts.OnMouseDown(name, "LeftButton")
        cx = cx + 3
        name.scripts.OnMouseUp(name, "LeftButton")
        assert(S.Config("nameplates").enemyNameOffsetX == math.floor(before + 3 / scale + .5),
            "three pixels did not drag at UI scale " .. scale)
    end
    name.GetEffectiveScale = function() return 0.75 end
    ui:ResetHandle(name)
    assert(S.Config("nameplates").enemyNameOffsetX == 0, "selected-element reset failed")
    local previousSampleKind, previousPersonal = ui.sampleKind, ui.personal
    ui.sampleKind, ui.personal = "enemy", false
    plates.enemyTargetMarker = true
    ui:Paint()
    -- The target arrows' switch is their parts list row (pattern v2: the switch is what the preview shows).
    -- A homes page: the switch in the heading of its section (Target and focus / Target arrows).
    local target, targetSwitch = Control("enemy.target"), nil
    local plateMod = optionsNS.EditorRegistry.Modules().nameplates
    if optionsNS.EditorHomes.Of(plateMod) then
        plateMod.nav.SelectPart("target", { kind = "enemy", tab = "all" })
        local arrows = plateMod.allSettings.Current(ui).groups["Target arrows"]
        targetSwitch = arrows and arrows.header.homeSwitch
    end
    for _, row in ipairs(ui.elementPanel.rows) do
        if row.def.key == "target" then targetSwitch = row.switch end
    end
    assert(targetSwitch, "the target arrows have no parts list switch")
    assert(plates.enemyTargetMarker and target:IsShown() and targetSwitch.on == true,
        "target arrows did not start from the saved nameplate setting")
    targetSwitch.scripts.OnClick(targetSwitch)
    assert(plates.enemyTargetMarker == false and not target:IsShown()
        and not ui:LayerActive("target") and targetSwitch.on == false,
        "target arrow switch did not save the live setting")
    local savedRoot = assert(Suite.Database.Prepare(Suite.CopyValue(Suite.RootDB), nil))
    S.Normalize(savedRoot.profiles[savedRoot.activeProfile])
    assert(savedRoot.profiles[savedRoot.activeProfile].suite.modules.nameplates.enemyTargetMarker == false,
        "target arrow setting was lost while preparing a reload")
    assert(optionsNS.Set("nameplates", "enemyTargetMarker", true))
    ui:Paint()
    assert(plates.enemyTargetMarker and target:IsShown() and ui:LayerActive("target"),
        "re-enabled target arrows did not return in the preview")
    target.scripts.OnMouseDown(target, "LeftButton")
    cx = cx + 20
    target.scripts.OnMouseUp(target, "LeftButton")
    local right = assert(Control("enemy.targetRight"))
    assert(right:IsShown() and plates.enemyTargetPrimaryOffsetX == 20 and plates.enemyTargetMirrorOffsetX == 0,
        "primary arrow drag moved the pair")
    right.scripts.OnMouseDown(right, "LeftButton")
    cx, cy = cx + 11, cy + 6
    right.scripts.OnMouseUp(right, "LeftButton")
    assert(plates.enemyTargetPrimaryOffsetX == 20 and plates.enemyTargetMirrorOffsetX == 11
        and plates.enemyTargetMirrorOffsetY == 6, "right arrow cannot move independently")
    savedRoot = assert(Suite.Database.Prepare(Suite.CopyValue(Suite.RootDB), nil))
    S.Normalize(savedRoot.profiles[savedRoot.activeProfile])
    local savedPlates = savedRoot.profiles[savedRoot.activeProfile].suite.modules.nameplates
    assert(savedPlates.enemyTargetPrimaryOffsetX == 20 and savedPlates.enemyTargetMirrorOffsetX == 11,
        "independent arrow positions were lost while preparing a reload")
    ui:ResetHandle(target)
    assert(plates.enemyTargetPrimaryOffsetX == 0 and plates.enemyTargetMirrorOffsetX == 11,
        "resetting one arrow moved the other")
    ui:ResetHandle(right)
    assert(optionsNS.Set("nameplates", "enemyTargetLayout", 1))
    ui:Paint()
    assert(target:IsShown() and not right:IsShown(), "single layout retained an invisible second drag target")
    assert(optionsNS.Set("nameplates", "enemyTargetLayout", 2))
    ui.sampleKind, ui.personal = previousSampleKind, previousPersonal
    ui:Paint()
    cast.scripts.OnMouseDown(cast, "LeftButton")
    cx = cx + 12
    cast.scripts.OnKeyDown(cast, "ESCAPE")
    assert(cast.propagateKeyboard, "selected handle swallowed Escape")
    ui.body.scripts.OnKeyDown(ui.body, "ESCAPE")
    assert(ui.body.propagateKeyboard, "canvas swallowed Escape while cancelling a drag")
    cast.scripts.OnMouseUp(cast, "LeftButton")
    assert(S.Config("nameplates").enemyCastOffsetX == 0 and not ui.dragging,
        "Escape must cancel an unfinished drag")
    -- Ctrl+wheel zooms the canvas; the plain wheel scrolls the menu page.
    local oldZoom, forward, scrolled = ui.zoom, M.ForwardMenuScrollWheel, nil
    M.ForwardMenuScrollWheel = function(delta) scrolled = delta end
    ui.canvas.scripts.OnMouseWheel(ui.canvas, 1)
    assert(ui.zoom == oldZoom and scrolled == 1, "the plain wheel must scroll the page, not zoom")
    IsControlKeyDown = function() return true end
    ui.canvas.scripts.OnMouseWheel(ui.canvas, 1)
    IsControlKeyDown = function() return false end
    M.ForwardMenuScrollWheel = forward
    assert(ui.zoom > oldZoom, "Ctrl+wheel must zoom the canvas")
    ui.canvas.scripts.OnMouseDown(ui.canvas, "LeftButton")
    cx = cx + 20
    ui.canvas.scripts.OnMouseUp(ui.canvas, "LeftButton")
    assert(ui.panX == 20 and S.Config("nameplates").enemyCastOffsetX == 0,
        "background pan must move only the viewport")
    -- Every color role, the twelve EQoL ones and the other tank, then back to the first: the Type
    -- radios of the preview toolbar's Sample menu (owner rule 7). A sample choice never writes.
    local function MenuRecorder()
        local menu = { items = {} }
        local function Add(kind, label, get, set)
            local item = MenuRecorder()
            item.kind, item.label, item.get, item.set = kind, label, get, set
            function item.SetEnabled(self, value) self.enabled = value end
            function item.SetTooltip() end
            menu.items[#menu.items + 1] = item
            return item
        end
        function menu.CreateTitle(_, label) return Add("title", label) end
        function menu.CreateCheckbox(_, label, get, set) return Add("checkbox", label, get, set) end
        function menu.CreateRadio(_, label, get, set) return Add("radio", label, get, set) end
        function menu.CreateButton(_, label, set) return Add("button", label, nil, set) end
        function menu.CreateDivider() return Add("divider") end
        return menu
    end
    local anchored, sampleMenu = optionsNS.AnchoredContextMenu, MenuRecorder()
    optionsNS.AnchoredContextMenu = function(owner, generator) generator(owner, sampleMenu) end
    assert(ui.previewToolbar:OpenSample())
    optionsNS.AnchoredContextMenu = anchored
    local typeMenu
    for _, item in ipairs(sampleMenu.items) do
        if item.kind == "button" and tostring(item.label):find("^Type") then typeMenu = item end
    end
    assert(typeMenu and #typeMenu.items == #Suite.NameplateStyle.Roles + 1, "the Sample menu does not list every color role")
    local savedRole = S.Config("nameplates").enemyPreviewRole
    for role = 2, #Suite.NameplateStyle.Roles do
        typeMenu.items[role].set()
        assert(ui.previewRole == role and typeMenu.items[role].get() and not ui.enemyPlayer,
            "preview did not reach every color role")
    end
    typeMenu.items[1].set()
    assert(ui.previewRole == 1 and S.Config("nameplates").enemyPreviewRole == savedRole,
        "choosing the sample's type wrote the profile")
    local friendly = Control("friendly.Name")
    optionsNS.ShowNameplatesSample("friendly", "friendly")
    friendly.GetEffectiveScale = function() return 1 end
    friendly.scripts.OnMouseDown(friendly, "LeftButton")
    cx = cx + 15
    friendly.scripts.OnMouseUp(friendly, "LeftButton")
    assert(S.Config("nameplates").friendlyNameOffsetX == 15, "friendly preview was not directly draggable")
    local npcMode = S.Config("nameplates").friendlyNPCs
    S.Set("nameplates", "friendlyNPCs", 5)
    optionsNS.ShowNameplatesSample("friendly", "friendlyNpc")
    assert(not Control("friendly.Classification"):IsShown(), "name-only NPC sample exposed a hidden classification")
    S.Set("nameplates", "friendlyNPCs", 2)
    ui:Paint()
    assert(not Control("friendly.Classification"):IsShown(),
        "friendly elite NPC sample drew an icon Blizzard never shows on friendly plates")
    for _, kind in ipairs({ "Elite", "Quest" }) do
        S.Set("nameplates", "friendlyNpc" .. kind .. "Marker", true)
        ui:Paint()
        local handle = Control("friendly." .. kind:lower())
        assert(handle:IsShown(), "friendly marker missing from preview")
        local before = S.Config("nameplates")["friendlyNpc" .. kind .. "OffsetX"]
        handle.scripts.OnMouseDown(handle, "LeftButton")
        cx = cx + 9
        handle.scripts.OnMouseUp(handle, "LeftButton")
        assert(S.Config("nameplates")["friendlyNpc" .. kind .. "OffsetX"] == before + 9,
            "friendly marker drag did not write its runtime setting")
        ui:ResetHandle(handle)
        S.Set("nameplates", "friendlyNpc" .. kind .. "Marker", false)
    end
    S.Set("nameplates", "friendlyNPCs", npcMode)
    optionsNS.ShowNameplatesSample("enemy", "enemy")
    cast.GetEffectiveScale = function() return 1 end
    cast.scripts.OnMouseDown(cast, "LeftButton")
    cy = cy - 9
    cast.scripts.OnMouseUp(cast, "LeftButton")
    assert(S.Config("nameplates").enemyCastOffsetY == -9, "cast drag did not save the live offset")
    name.scripts.OnMouseDown(name, "LeftButton")
    ui.body.scripts.OnHide(ui.body)
    assert(not ui.dragging and not ui.body._selectedHandle, "hidden preview retained a drag or keyboard capture")
    S.Set("nameplates", "enemyLook", 1)

end)()
-- UX12 Action Bars: Find my bar shows where the bar stands and moves nothing (E31); a layout preset asks
-- first, with the verb on its button (E31, N10); Copy is offered on a bar tab only (E32).
do
    local previousContext = current
    current = contexts.suite_actionbars
    local mod, config = optionsNS.EditorRegistry.Module("actionbars"), S.Config("actionbars")
    local enabled, availability, SetMany, confirm = config.enabled, S.Availability, optionsNS.SetMany, optionsNS.Confirm
    local writes, asked = 0, nil
    config.enabled, S.Availability = true, function() return true end
    optionsNS.SetMany = function(...) writes = writes + 1 return SetMany(...) end
    optionsNS.Confirm = function(_, _, _, accept) asked = accept end
    mod.adapter.SetScope("bar1")
    MSUFSuiteBar1 = Widget("Frame")
    MSUFSuiteBar1.GetRect = function() return 100, 50, 300, 40 end
    assert(optionsNS.ActionBarsAdapter.FindBar() and writes == 0, "E31: Find my bar moved the bar or showed nothing")
    assert(mod.nav.Reveal("bar1Vertical", { quiet = true }), "the bar's Size tools are not revealable")
    local preset = assert(registeredControls["menu2.suite_actionbars.actionbars.editor.preset.row"], "One row is missing")
    preset.scripts.OnClick(preset)
    assert(asked == optionsNS.Tr("Apply") and writes == 0, "E31: a layout preset rewrote the bar without asking")
    local function RefreshBars() for _, fn in ipairs(contexts.suite_actionbars.refreshers) do fn() end end
    local copy = mod.nav.ui and mod.nav.ui.topActions and mod.nav.ui.topActions.copy
    if copy then
        mod.adapter.SetScope("all")
        RefreshBars()
        assert(not copy:IsShown(), "E32: All bars offers Copy, which has nothing to copy there")
        mod.adapter.SetScope("bar1")
        RefreshBars()
        assert(copy:IsShown(), "E32: a bar tab lost Copy")
    end
    optionsNS.SetMany, optionsNS.Confirm, MSUFSuiteBar1 = SetMany, confirm, nil
    config.enabled, S.Availability = enabled, availability
    current = previousContext
end
-- Blizzard enters its Edit Mode only from secure code (the game menu,
-- /editmode: Blizzard_GameMenu, SlashCommandsOverrides.lua). The action bar
-- page's "Move in Blizzard's Edit Mode" button runs /editmode from one secure overlay
-- in UIParent that covers the hovered button out of combat (P.SecureMacroButton);
-- the page never opens Edit Mode itself, which would run EnterEditMode
-- tainted, and the Suite never reparents the protected button.
do
    -- The button is a row of the editor's "Extra Action and Zone Ability buttons" part (built when it shows).
    local previousContext = current
    current = contexts.suite_actionbars
    assert(optionsNS.EditorRegistry.Module("actionbars").nav.Reveal("hideSpecialArtwork", { quiet = true }),
        "the extra action buttons' part is not revealable")
    current = previousContext
    local extra = assert(registeredControls["menu2.suite_actionbars.actionbars.editor.extraAbility"],
        "the action bar page lost its extra action button")
    local function RefreshBars() for _, fn in ipairs(contexts.suite_actionbars.refreshers) do fn() end end
    RefreshBars()
    assert(not extra.enabled, "the extra action button ignores Blizzard's Edit Mode gate")
    -- A hover while Blizzard refuses Edit Mode attaches nothing.
    local created = {}
    local createFrame = CreateFrame
    CreateFrame = function(kind, name, parent, template)
        local frame = createFrame(kind, name, parent, template)
        frame.template, frame.attributes, frame.events = template, {}, {}
        function frame:SetAttribute(key, value) self.attributes[key] = value end
        function frame:RegisterEvent(event) self.events[event] = true end
        function frame:UnregisterEvent(event) self.events[event] = nil end
        function frame:SetAllPoints(target) self.points = { { "ALL", target } } end
        created[#created + 1] = frame
        return frame
    end
    extra.scripts.OnEnter(extra)
    assert(#created == 0, "the secure overlay attached while Edit Mode was unavailable")
    EditModeManagerFrame = { CanEnterEditMode = function() return true end }
    RefreshBars()
    assert(extra.enabled, "the extra action button stayed disabled")
    local uiParent = UIParent
    UIParent = Widget("Frame")
    extra.scripts.OnEnter(extra)
    local overlay = assert(created[1], "hovering the extra action button attached no secure overlay")
    CreateFrame = createFrame
    assert(#created == 1 and overlay.template == "SecureActionButtonTemplate" and rawget(overlay, "parent") == UIParent,
        "the overlay is not one secure button in UIParent")
    UIParent = uiParent
    assert(overlay.attributes.type1 == "macro" and overlay.attributes.macrotext1 == "/editmode"
        and overlay.attributes.useOnKeyDown == false, "the overlay does not run /editmode on the click release")
    assert(overlay.shown and overlay.points[1][2] == extra and overlay.owner == extra,
        "the overlay does not cover the hovered button")
    -- The covered button keeps its hover look: the overlay forwards to it.
    local entered, left = 0, 0
    extra:HookScript("OnEnter", function() entered = entered + 1 end)
    extra:HookScript("OnLeave", function() left = left + 1 end)
    overlay.scripts.OnEnter(overlay)
    assert(entered == 1 and overlay.shown, "the overlay hides the button's hover look")
    -- Leaving releases it.
    overlay.scripts.OnLeave(overlay)
    assert(not overlay.shown and #overlay.points == 0 and rawget(overlay, "owner") == nil and left == 1,
        "leaving the button kept the secure overlay on the menu")
    -- PLAYER_REGEN_DISABLED comes before the lockdown: the overlay lets go of
    -- the menu then and no hover takes it back until combat ends.
    extra.scripts.OnEnter(extra)
    -- The client runs the overlay's OnShow and OnHide as it shows and hides; these stubs do not.
    overlay.scripts.OnShow(overlay)
    assert(overlay.shown and overlay.events.PLAYER_REGEN_DISABLED, "the overlay does not watch the combat start")
    overlay.scripts.OnEvent(overlay, "PLAYER_REGEN_DISABLED")
    assert(not overlay.shown and #overlay.points == 0, "the combat start left the secure overlay on the menu")
    overlay.scripts.OnHide(overlay)
    assert(not overlay.events.PLAYER_REGEN_DISABLED, "a hidden overlay still watches the combat start")
    extra.scripts.OnEnter(extra)
    assert(not overlay.shown, "a hover in the combat start attached the secure overlay")
    overlay.scripts.OnEvent(overlay, "PLAYER_REGEN_ENABLED")
    InCombatLockdown = function() return true end
    extra.scripts.OnEnter(extra)
    assert(not overlay.shown, "a hover in combat attached the secure overlay")
    InCombatLockdown = function() return false end
    extra.scripts.OnEnter(extra)
    assert(overlay.shown, "the overlay stayed off after combat")
    -- Closing the menu under the pointer releases it as well.
    extra.scripts.OnHide(extra)
    assert(not overlay.shown and #overlay.points == 0, "a hidden menu kept the secure overlay")
    EditModeManagerFrame = lockedEditMode
    RefreshBars()
    -- The Bags page's Open bags: the same overlay runs the macro that clicks
    -- Blizzard's bag buttons (S.OpenBagsMacro), asked for at the click, or
    -- under WoW Forever's Gamepad UI clicks the backpack button
    -- (S.PanelButton; both MSUF_Suite_Modules/MicroMenu.lua), so the bags open
    -- from secure code.
    local open = assert(registeredControls["menu2.suite_bags.bags.action.open"], "the Bags page has no Open bags action")
    local status, availability, gamepadUI, panelButton = S.Status, S.Availability, S.GamepadUI, S.PanelButton
    local bagsEnabled, openAll, previous, openMacro = S.Config("bags").enabled, OpenAllBags, current, S.OpenBagsMacro
    S.Status, S.Availability = function() return "Active" end, function() return true end
    S.Config("bags").enabled = true
    local gamepad, backpack, bagOpens = false, Widget("Button"), 0
    S.GamepadUI = function() return gamepad end
    S.PanelButton = function(panel) return panel == "bags" and backpack or nil end
    OpenAllBags = function() bagOpens = bagOpens + 1 end
    -- Keep the original action and its search identity in the header. Exercise its visible More row.
    local bagsUI = optionsNS.EditorRegistry.Module("bags").nav.ui
    local bagsHead = bagsUI.head
    assert(open.points[1][1] == "TOPRIGHT" and open.points[1][2] == bagsHead, "Open bags is not in the top bar")
    local original = open
    local function RefreshBags()
        current = contexts.suite_bags
        M.RequestRefresh()
        assert(not original:IsShown() and bagsUI.topActions.more:IsShown(), "Open bags must live under More")
        local rows = {}
        bagsUI.actionSpec.more({ CreateButton = function(_, label, click)
            local row = Widget("Button")
            row:SetScript("OnClick", click)
            function row:SetOnEnter(callback) self:SetScript("OnEnter", callback) end
            rows[label] = row
            return row
        end })
        open = assert(rows["Open bags"], "More lost Open bags")
        assert(rows["Edit categories"] and open.enabled == original.enabled, "More lost an action or its gate")
    end
    local function Hover(button)
        local enter = button.scripts.OnEnter
        if enter then enter(button) end
    end
    RefreshBags()
    assert(open.enabled, "Open bags is off outside the Gamepad UI")
    Hover(open)
    assert(overlay.shown and rawget(overlay, "owner") == open and overlay.attributes.type1 == "macro"
        and overlay.attributes.macrotext1 == nil and overlay.attributes.clickbutton1 == nil,
        "Open bags does not take the secure overlay outside the Gamepad UI")
    local macro, picks = "/click MainMenuBarBackpackButton", 0
    S.OpenBagsMacro = function() return macro end
    overlay.scripts.PreClick(overlay)
    assert(overlay.attributes.macrotext1 == macro, "the click on Open bags has no macro")
    macro = nil
    overlay.scripts.PreClick(overlay)
    assert(overlay.attributes.macrotext1 == nil, "the macro of an earlier click stayed on the overlay")
    local pick = open.scripts.OnClick
    open.scripts.OnClick = function(...) picks = picks + 1; return pick(...) end
    overlay.scripts.PostClick(overlay)
    assert(picks == 1 and bagOpens == 0, "the pick behind the overlay did not run, or it ran OpenAllBags")
    gamepad = true
    RefreshBags()
    assert(open.enabled, "Open bags stayed off although Blizzard's backpack button opens the bags")
    Hover(open)
    assert(overlay.shown and rawget(overlay, "owner") == open and overlay.attributes.type1 == "click"
        and overlay.attributes.clickbutton1 == backpack and overlay.attributes.macrotext1 == nil,
        "Open bags does not click Blizzard's backpack button from the secure overlay")
    -- The pad's A on the page button is the page's own (addon) call.
    open.scripts.OnClick(open)
    assert(bagOpens == 0, "Open bags ran OpenAllBags from the Suite's call under the Gamepad UI")
    overlay.scripts.OnLeave(overlay)
    -- The macro buttons keep their macro on the same overlay.
    EditModeManagerFrame = { CanEnterEditMode = function() return true end }
    RefreshBars()
    extra.scripts.OnEnter(extra)
    overlay.scripts.PreClick(overlay)
    assert(rawget(overlay, "owner") == extra and overlay.attributes.type1 == "macro" and overlay.attributes.clickbutton1 == nil
        and overlay.attributes.macrotext1 == "/editmode", "the click delegate stayed on the overlay of a macro button")
    overlay.scripts.OnLeave(overlay)
    EditModeManagerFrame = lockedEditMode
    RefreshBars()
    -- Without Blizzard's button Open bags stays off and takes no overlay.
    backpack = nil
    RefreshBags()
    Hover(open)
    assert(not open.enabled and not overlay.shown, "Open bags offered a click with no Blizzard button to take it")
    S.Status, S.Availability, S.GamepadUI, S.PanelButton = status, availability, gamepadUI, panelButton
    S.Config("bags").enabled, OpenAllBags, S.OpenBagsMacro = bagsEnabled, openAll, openMacro
    RefreshBags()
    current = previous
    local handle = assert(io.open(root .. "/MSUF_Suite_Options/Pages/ActionBars/ActionBars.lua", "rb"))
    local source = handle:read("*a")
    handle:close()
    assert(not source:find("ShowUIPanel", 1, true) and not source:find("SetParent", 1, true),
        "the action bar page opens Blizzard's Edit Mode from insecure code")
end
local sliderCount = 0
for pageKey, ctx in pairs(contexts) do
    for _, widget in ipairs(ctx.widgets) do
        if widget.rowKind == "slider" then
            sliderCount = sliderCount + 1
            local row = widget.row
            assert(row.step == 1 or (row.step > 0 and row.step < 1),
                pageKey .. " has a slider without a single-unit or fractional step: " .. row.id)
            if row.step < 1 then assert(row.roundStep == false, "fractional slider rounds to a whole number") end
            if pageKey == "suite_actionbars" and row.id == "iconZoom" then
                assert(row.step == 1 and row.format(3.5) == "3.50",
                    "old half-step icon zoom value must remain visible until edited")
            end
        end
    end
end
assert(sliderCount > 0, "suite pages contain no sliders")
-- Suite pages have no inline color boxes. Every visible catalog color must
-- remain in its section's three-dot picker, including selected-bar templates.
function optionsNS.MinimapColorSections(ctx)
    local out = {}
    for _, section in ipairs(ctx.sections) do out[#out + 1] = section end
    if ctx.minimapSections then
        for _, group in pairs(ctx.minimapSections.groups) do
            for source, view in pairs(group.views) do
                view.frame.sectionId = "suite_minimap_" .. source
                out[#out + 1] = view.frame
            end
        end
    end
    return out
end
local shortcutColors, shortcutColorCount = {}, 0
for pageKey, ctx in pairs(contexts) do
    current = ctx
    for _, section in ipairs(ctx.qualityOfLifeFeatureOrder or {}) do ctx.entry._msuf2ResolveMissingSection(section) end
    -- Only the Skinning palette and the Nameplates mob grid may render color rows.
    local homesMod
    for _, mod in pairs(optionsNS.EditorRegistry.Modules()) do
        if mod.page == pageKey and optionsNS.EditorHomes.Of(mod) then homesMod = mod end
    end
    for _, widget in ipairs(ctx.widgets) do
        local id = widget.row and widget.row.id
        assert(widget.rowKind ~= "color" or homesMod and id and homesMod.registry.Setting(id) ~= nil,
            pageKey .. " still renders an inline color box" .. (homesMod and ": " .. tostring(id) or ""))
    end
    for _, section in ipairs(optionsNS.MinimapColorSections(ctx)) do
        if type(section.colorShortcut) == "table" then
            local targets = section.colorShortcut.options.getTargets()
            assert(section.colorShortcut.options.maxTargets >= #targets,
                pageKey .. " color shortcut truncates its targets: " .. section.sectionId)
            for _, target in ipairs(targets) do
                assert(type(target.get) == "function" and type(target.set) == "function",
                    pageKey .. " has an unbound color shortcut target")
                shortcutColors[target.sourceSettingKey or target.settingKey] = true
                shortcutColorCount = shortcutColorCount + 1
            end
        end
    end
    if ctx.qualityOfLifeFeatureRows then
        for sectionId, record in pairs(ctx.qualityOfLifeFeatureRows or {}) do
            if record.colorShortcut then
                local targets = record.colorShortcut.options.getTargets()
                assert(record.colorShortcut.options.maxTargets >= #targets,
                    "Quality of Life color shortcut truncates its targets: " .. sectionId)
                for _, target in ipairs(targets) do
                    assert(type(target.get) == "function" and type(target.set) == "function",
                        "Quality of Life has an unbound color shortcut target")
                    shortcutColors[target.sourceSettingKey or target.settingKey] = true
                    shortcutColorCount = shortcutColorCount + 1
                end
            end
        end
    end
end
assert(shortcutColorCount > 0, "suite color shortcut audit did not cover the catalog")
-- The HUD page is one editor per tab (pattern v2; replaces the accordion section checks): its settings live
-- in the tabs' registries, the old section ids (topics, exact X search, raid encounters) resolve there, colors
-- are MSUF's ::: shortcut of the inspector (owner rule 1: no own Colors links), and the raid combat pause
-- stays an optional toggle of the tracker.
do
    local registries = optionsNS.EditorRegistry
    local function Home(id, sectionId)
        local registry = assert(registries.Get(id), "HUD registry missing: " .. id)
        return registry.LegacySection(sectionId) ~= nil
    end
    for _, id in ipairs({ "objectives", "announcements" }) do
        for _, kind in ipairs({ "content", "layout", "type" }) do
            assert(Home(id, "suite_hud_" .. id .. "_" .. kind), "old HUD topic has no home: " .. id .. "_" .. kind)
        end
        local record = registries.Get(id).Setting("x")
        assert(record and record.editMode and registries.Get(id).PartOf("x"), id .. ": the screen X lost its part")
        assert(registeredControls["menu2.suite_hud." .. id .. ".action.colors"] == nil,
            id .. " still has a Colors link of its own (owner rule 1)")
    end
    assert(Home("announcements", "suite_hud_announcements_artwork") and Home("announcements", "suite_hud_announcements_frame"),
        "the banner's artwork or frame topic has no home")
    local tracker = registries.Get("objectives")
    assert(tracker.Setting("pauseInRaidCombat") and Suite.SuiteCatalog.objectives.rules.pauseInRaidCombat.default == false
        and Home("objectives", "suite_hud_objectives_content"), "raid combat tracker pause must be an optional HUD toggle")
    assert(tracker.Setting("showRaid") and Home("objectives", "suite_hud_objectives_raid"),
        "the raid encounter option lost its part or its old section")
end
local plateSections = {}
for _, section in ipairs(contexts.suite_nameplates.sections) do
    plateSections[section.sectionId] = section
end
-- Nameplates runs on the editor (pattern v2; replaces the accordion tab, section and layer chip checks):
-- a setting's control is its row in its part's All settings (built when a hit or a click reveals it),
-- a color is in its part's MSUF ::: picker (owner rule 1), an X/Y/size is edited in the preview (rule 3).
local plateMod = optionsNS.EditorRegistry.Module("nameplates")
local plateNav, plateRegistry = plateMod.nav, plateMod.registry
local function PlateControl(key)
    for _, widget in ipairs(contexts.suite_nameplates.widgets) do
        local meta = rawget(widget, "meta")
        if meta and meta.settingKey == "msufsuite.nameplates." .. key then return widget end
    end
end
local function PlateSwitch(key)
    local record = plateRegistry.Setting(key)
    if not record then return nil end
    local item = plateRegistry.ItemOf(key)
    if item then
        local all = plateMod.allSettings.Current(plateNav.ui)
        local row = all and all.rowByKey[key]
        return row and row.spec.checklist == item and row.frame:IsVisible() and row.frame
    end
    if not plateRegistry.SwitchOnly(record, key) then return nil end
    -- A homes page: the switch in the heading of the section the reveal opened (EditorHomesList PaintHeader), or the
    -- tick of the part's picker tile.
    local part = plateRegistry.PartOf(key)
    local all = optionsNS.EditorHomes.Of(plateMod) and plateMod.allSettings.Current(plateNav.ui)
    for _, group in ipairs(all and all.order or {}) do
        local switch = group.registry and group.registry.switchKey == key and group.header and group.header.homeSwitch
        if switch and switch:IsVisible() then return switch end
        for _, row in ipairs(group.shown or {}) do
            for _, tile in ipairs(row.spec.editor == "homePicker" and row.widgets or {}) do
                if tile.part == part and tile.tick:IsVisible() then return tile.tick end
            end
        end
    end
    local switch = optionsNS.ElementList.RevealSwitch(plateNav.ui.elementPanel, part.key, plateMod.spec.global)
    return switch and switch:IsVisible() and switch
end
local function PlatePart()
    local _, partKey, tab = plateNav.Current()
    return partKey, tab
end
-- The settings MSUF's ::: of the selected part (or `chip`: a homes section's) opens (each target bound to a getter and a setter).
local function ChipColors(mod, chip)
    chip = chip or mod.nav.ui.inspector.chips.colors
    local colors, opened = {}, nil
    if not chip:IsShown() then return colors end
    local open = W.OpenContextColors
    W.OpenContextColors = function(_, opts, targets)
        opened = { opts = opts, targets = targets }
        return true
    end
    chip.scripts.OnClick(chip)
    W.OpenContextColors = open
    assert(opened and opened.opts.maxTargets >= #opened.targets, mod.id .. " color picker truncates its targets")
    for _, target in ipairs(opened.targets) do
        assert(type(target.get) == "function" and type(target.set) == "function", mod.id .. " has an unbound color target")
        colors[target.sourceSettingKey or target.settingKey] = true
    end
    return colors
end
-- A color setting is reachable: its search hit opens its part, whose ::: lists it.
local function ColorReachable(mod, key, sourceKey)
    if not mod.nav.Reveal(key, { quiet = true }) then return false end
    if optionsNS.EditorHomes.Of(mod) then
        local control, picker = HomesColorControl(mod, key)
        if not control or not control:IsVisible() then return false end
        if not picker then return true end
        -- Disabled dots must explain why. Inspect the targets behind them as well.
        local greyed = control.greyed
        if greyed and not (type(control.reason) == "string" and control.reason ~= "") then return false end
        control.greyed = nil
        local listed = ChipColors(mod, control)[sourceKey or "msufsuite." .. mod.id .. "." .. key] == true
        control.greyed = greyed
        return listed
    end
    return ChipColors(mod)["msufsuite." .. mod.id .. "." .. key] == true
end
do
    local previous = current
    current = contexts.suite_nameplates
    if optionsNS.NameplatesHostOptions.registered then
        local fonts = { key = "opt_fonts", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
            SetContentHeight = function() end }
        M.pages.opt_fonts.build(fonts)
        local section
        for _, body in ipairs(fonts.sections) do
            if body.sectionId == "opt_fonts_nameplate_colors" then section = body end
        end
        if section then
            local dots = assert(section.colorShortcut)
            local seen = {}
            for _, target in ipairs(dots.options.getTargets()) do
                local page, focus = optionsNS.NameplateFonts.TargetForSetting(target.settingKey)
                assert(page == "opt_fonts" and focus.controlId and focus.controlId == dots.registeredMeta.controlId)
                assert(not seen[target.settingKey], target.settingKey)
                seen[target.settingKey] = true
            end
            for key, rule in pairs(optionsNS.catalog.nameplates.rules) do
                if rule.color and not rule.hidden and optionsNS.NameplateFonts.OwnsColor(rule) then
                    assert(seen["msufsuite.nameplates." .. key], "Missing Fonts color " .. key)
                end
            end
        end
        current.nameplateTypography = {}
        for _, widget in ipairs(fonts.widgets) do
            local meta = rawget(widget, "meta")
            if meta and meta.settingKey and meta.sectionId == "opt_fonts_nameplate_text" then
                current.nameplateTypography[meta.settingKey] = true
            end
        end
    end
    for _, key in ipairs({ "enemyHealthGradientDirUp", "enemyPowerGradientDirRight" }) do
        assert(plateNav.Reveal(key, { quiet = true }), "missing nameplate direction " .. key)
        local row = assert(plateMod.allSettings.Current(plateNav.ui).rowByKey[key])
        assert(#row.widgets == 4 and row.widgets[1].points[1][5] > 0 and row.widgets[4].points[1][5] < 0,
            "the nameplate gradient did not open the shared direction pad")
    end
    -- Settings an earlier pass moved keep a control in the part they live in now.
    local moved = { "playerGuildNames", "personalAuras" }
    if flavor == "Forever" then moved[#moved + 1] = "levelAppearance" end
    for _, key in ipairs(moved) do
        local part = plateRegistry.PartOf(key)
        assert(part and plateNav.Reveal(key, { quiet = true }) and PlatePart() == part.key, "wrong target for " .. key)
        if key == "personalAuras" then
            local row = assert(plateMod.allSettings.Current(plateNav.ui).rowByKey[key])
            assert(row.frame:IsVisible() and #row.widgets >= 3, "personal aura choices are not visible")
        else
            assert(PlateControl(key), "nameplate setting has no control in its new section: " .. key)
        end
    end
    for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        local key = kind .. "AuraClickthrough"
        local clickthrough = plateRegistry.Setting(key)
        -- UX12 E11: the all-auras click-through has its own row per plate type.
        assert(clickthrough and not clickthrough.noControl and not clickthrough.hidden and plateNav.Reveal(key, { quiet = true })
            and PlateControl(key), "the all-auras click-through has no control: " .. key)
    end
    for feature, keys in pairs(dofile(root .. "/tools/fixtures/nameplates_eqol_features.lua")) do
        local scoped = {}
        for _, old in ipairs(keys) do
            local seen
            for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
                local stored = plateRegistry.Stored(kind, old)
                if stored then scoped[stored], seen = true, true end
            end
            assert(seen, feature .. " lost the setting " .. old)
        end
        for key in pairs(scoped) do
            local path = "msufsuite.nameplates." .. key
            local rule = assert(Suite.SuiteCatalog.nameplates.rules[key], feature .. ": " .. key)
            local page, target = optionsNS.NameplateFonts.TargetForSetting(path)
            local reached = page == "opt_fonts" and target and target.sectionId and current.nameplateTypography[path]
            -- A profile option the owner keeps off every page (catalog controlAvailable, 2026-11-24:
            -- protectImport, nativeProfileMode) is set by the profile tools, not by a control.
            local catalog = Suite.SuiteCatalog.nameplates
            reached = reached or not rule.cvar and catalog.controlAvailable(rule) == false
            if not reached and rule.color then reached = ColorReachable(plateMod, key) end
            if not reached then
                local record = plateRegistry.Setting(key)
                local revealed = plateNav.Reveal(key, { quiet = true })
                local preview = record and (record.previewOnly or plateRegistry.PreviewEdited(record))
                local switched = PlateSwitch(key)
                -- A homes page: a row of the section the reveal opened (a tiles row, a home editor) holds it.
                local all = optionsNS.EditorHomes.Of(plateMod) and plateMod.allSettings.Current(plateNav.ui)
                local row = all and all.rowByKey[key]
                reached = revealed and (PlateControl(key) ~= nil or preview or switched or row and row.frame:IsVisible())
            end
            assert(reached, "EQoL nameplate setting has no menu control: " .. feature .. " / " .. key)
        end
    end
    current = previous
end
assert(not plateSections.suite_nameplates_enemy and not plateSections.suite_nameplates_friendly,
    "Nameplates retained a separate Texture Layer accordion")
-- Status icons, layers and Blizzard's elements on the editor: a part's row selects it (and shows its
-- sample), the row's right-click reveals the setting that rules it, a click on an element selects its
-- part, the parts list's switches write, sample choices live in the Sample menu and never write.
do
    local previousContext = current
    current = contexts.suite_nameplates
    local elite = assert(registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.Classification"])
    local raid = assert(registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.RaidIcon"])
    local ui = elite.previewUI
    -- A homes page has no part rows: a part's "row" is its pick (what a home row or picker tile click does) and its
    -- switch where the homes page shows it (a section heading, a picker tick, its home's row).
    local plateHomes = optionsNS.EditorHomes.Of(plateMod)
    local function HomeRow(key)
        local presence = plateRegistry.PresenceFor(plateRegistry.Part(key), "enemy")[1]
        local switch = presence and plateNav.Reveal(presence, { quiet = true }) and PlateSwitch(presence) or nil
        local function Pick() return plateNav.SelectPart(key, { show = true, view = true }) end
        return { def = { key = key }, switch = switch, scripts = { OnClick = Pick } }
    end
    local function Row(key)
        if plateHomes then return HomeRow(key) end
        for _, row in ipairs(ui.elementPanel.rows) do
            if row.def.key == key then return row end
        end
        error("the parts list has no row: " .. key)
    end
    local reveal, revealed = optionsNS.NameplatesNav.Reveal, nil
    optionsNS.NameplatesNav.Reveal = function(key, opts)
        revealed = key
        return reveal(key, opts)
    end
    -- `want`: the setting that rules the part. A homes row has no right-click: the part's pick and then that setting
    -- shown in its home stand for it.
    local function RightClick(key, want)
        revealed = nil
        local row = Row(key)
        if not plateHomes then
            row.scripts.OnClick(row, "RightButton")
            return revealed
        end
        row.scripts.OnClick(row)
        local record = plateRegistry.Setting(want)
        local all = plateNav.Reveal(want, { quiet = true }) and plateMod.allSettings.Current(plateNav.ui)
        local held = all and all.rowByKey[want]
        local shown = PlateControl(want) or PlateSwitch(want) or held and held.frame:IsVisible()
            or record and plateRegistry.PreviewEdited(record)
        return shown and want or nil
    end
    -- The true preview shows every part that is on (owner rule, NameplatesEditor showAll): selecting a
    -- part or repainting never changes what the sample shows.
    local eliteShown, raidShown = elite:IsShown(), raid:IsShown()
    optionsNS.OpenNameplateStatusSection("enemy", "classification")
    assert(PlatePart() == "classification", "status icon selection did not switch")
    assert(elite:IsShown() == eliteShown and raid:IsShown() == raidShown,
        "opening Blizzard elements changed the normal enemy sample")
    ui:Paint()
    assert(elite:IsShown() == eliteShown and ui.previewRole == nil,
        "the inactive friendly renderer changed the normal enemy sample")
    optionsNS.OpenNameplateStatusSection("enemy", "target")
    local elements = assert(ui.elementPanel)
    assert(elements.parent == ui.body and elements.clip.clipsChildren,
        "Nameplate element list must stay beside the canvas and clip its scrolling rows")
    assert(RightClick("classification", "enemyRarityIcon") == "enemyRarityIcon" and PlatePart() == "classification",
        "elite layer did not open Blizzard elements")
    optionsNS.OpenNameplateStatusSection("enemy", "target")
    local raritySetting = assert(PlateControl("enemyRarityIcon"), "missing Blizzard element control: enemyRarityIcon")
    optionsNS.ShowNameplatesSample("enemy", "enemy")
    ui.previewRole, ui.raidMarked = nil, false
    S.Set("nameplates", "enemyPreviewRole", 3)
    ui:Paint()
    assert(elite:IsShown() and not raid:IsShown(), "rare preview did not follow Blizzard's icon conditions")
    assert(RightClick("health", "enemyHealthWidthDelta") == "enemyHealthWidthDelta" and PlatePart() == "health",
        "enemy health preview did not open its width control")
    assert(RightClick("level", "enemyLevelEnabled") == "enemyLevelEnabled" and PlatePart() == "level",
        "level preview did not open the visibility toggle")
    -- A click on the native elite icon selects its part; its exact setting shows there.
    GetCursorPosition = function() return 40, 40 end
    elite.scripts.OnMouseDown(elite, "LeftButton")
    elite.scripts.OnMouseUp(elite, "LeftButton")
    elite.scripts.OnClick(elite, "LeftButton")
    assert(PlatePart() == "classification" and ui.body._selectedHandle == elite,
        "clicking the native elite icon did not open its Blizzard settings")
    assert(raritySetting:IsShown(), "clicking the elite icon did not show its exact setting")
    optionsNS.OpenNameplateStatusSection("enemy", "target")
    -- The part's switch (Show / Hide of the rarity choice); the preview repaints on the next frame.
    raritySetting.set(false)
    RunFrames()
    assert(not elite:IsShown(), "preview elite icon did not follow its Blizzard visibility setting")
    raritySetting.set(true)
    RunFrames()
    assert(elite:IsShown(), "preview elite icon did not return after re-enabling it")
    ui.raidMarked = false
    -- The raid mark sample is a switch of the Sample menu.
    local function ToggleRaidSample()
        assert(optionsNS.NameplatesEditorTools.ToggleSample(ui, "raidSample"), "the raid mark sample did not switch")
    end
    ToggleRaidSample()
    assert(raid:IsShown() and elite:IsShown(),
        "the true preview must keep the classification icon on a raid-marked sample")
    assert(RightClick("raidIcon", "enemyRaidIcon") == "enemyRaidIcon" and PlatePart() == "raidIcon",
        "Open settings did not route the raid icon to its switch")
    local raidSetting = assert(plateHomes and Row("raidIcon").switch
        or optionsNS.ElementList.RevealSwitch(ui.elementPanel, "raidIcon", "plate"), "missing raid icon switch")
    assert(raidSetting:IsVisible())
    raidSetting:GetScript("OnClick")(raidSetting)
    RunFrames()
    assert(not raid:IsShown(), "preview raid icon did not follow its runtime switch")
    raidSetting:GetScript("OnClick")(raidSetting)
    RunFrames()
    assert(raid:IsShown(), "preview raid icon did not return after re-enabling it")
    ToggleRaidSample()
    assert(not raid:IsShown() and elite:IsShown(), "removing the raid mark did not restore the elite example")
    -- The Sample menu's Raid mark radios: no mark and Blizzard's eight marks.
    local anchored, sampleMenu = optionsNS.AnchoredContextMenu, { items = {} }
    local function Recorder(menu)
        local function Add(kind, label, get, set)
            local item = Recorder({ items = {}, kind = kind, label = label, get = get, set = set })
            function item.SetTooltip() end
            function item.SetEnabled() end
            menu.items[#menu.items + 1] = item
            return item
        end
        function menu.CreateTitle(_, label) return Add("title", label) end
        function menu.CreateCheckbox(_, label, get, set) return Add("checkbox", label, get, set) end
        function menu.CreateRadio(_, label, get, set) return Add("radio", label, get, set) end
        function menu.CreateButton(_, label, set) return Add("button", label, nil, set) end
        return menu
    end
    Recorder(sampleMenu)
    optionsNS.AnchoredContextMenu = function(owner, generator) generator(owner, sampleMenu) end
    assert(ui.previewToolbar:OpenSample())
    optionsNS.AnchoredContextMenu = anchored
    local marks
    for _, item in ipairs(sampleMenu.items) do
        if item.kind == "button" and item.label == optionsNS.Tr("Raid mark") then marks = item.items end
    end
    assert(marks and #marks == 9, "preview must offer all Blizzard raid markers")
    marks[9].set()
    assert(raid:IsShown() and raid._npTexture.texture:match("UI%-RaidTargetingIcon_8$") and marks[9].get(),
        "raid preview palette did not show Blizzard's skull marker")
    marks[7].set()
    assert(raid:IsShown() and raid._npTexture.texture:match("UI%-RaidTargetingIcon_6$") and marks[7].get(),
        "raid preview palette did not show Blizzard's blue square marker")
    marks[1].set()
    assert(not raid:IsShown() and elite:IsShown(), "raid preview palette did not restore the elite example")
    -- The enemy NPC debuffs follow their own setting (a row of the auras part); the offset stays.
    local auras = assert(registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.Auras"])
    local auraConfig = S.Config("nameplates")
    local auraOffset = auraConfig.enemyAurasOffsetX
    local auraFlag = Suite.NameplateAuraDisplay.NativeSetting("enemyNpc", "Debuffs")
    local auraRow = optionsNS.RuleRow("suite_nameplates", "nameplates", S.catalog.nameplates.rules[auraFlag])
    assert(auras:IsShown() and auraRow.set(false))
    RunFrames()
    assert(not auras:IsShown() and auraConfig.enemyAurasOffsetX == auraOffset and not auraConfig[auraFlag],
        "turning the debuffs off changed the aura offset or kept the aura sample")
    assert(auraRow.set(true))
    RunFrames()
    assert(auras:IsShown(), "enabled aura settings did not restore the aura sample")
    -- The name and the health text switch on their own.
    local nameHandle = assert(registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.Name"])
    local valueHandle = assert(registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.HealthText"])
    local nameSwitch, valueSwitch = assert(Row("name").switch), assert(Row("healthText").switch)
    nameSwitch.scripts.OnClick(nameSwitch)
    assert(not nameHandle:IsShown() and valueHandle:IsShown(), "name layer also hid Blizzard's health text")
    nameSwitch.scripts.OnClick(nameSwitch)
    valueSwitch.scripts.OnClick(valueSwitch)
    assert(nameHandle:IsShown() and not valueHandle:IsShown(), "health text layer also hid the name")
    valueSwitch.scripts.OnClick(valueSwitch)
    assert(nameHandle:IsShown() and valueHandle:IsShown(), "the name and health text switches did not turn them back on")
    do
        local plates, setup = S.Config("nameplates"), NamePlateSetupOptions
        local mode, anchor, look = plates.enemyTextMode, setup.unitNameAnchorStyle, plates.enemyLook
        local nameFont, valueFont = nameHandle.fontStrings[1], valueHandle.fontStrings[1]
        plates.enemyLook, plates.enemyTextMode, plates.enemyMirrorHeader, setup.unitNameAnchorStyle = 3, 2, true, 2
        nameHandle.previewUI:Paint()
        assert(valueHandle.points[1][1] == "BOTTOMLEFT" and valueHandle.points[1][3] == "TOPLEFT"
            and nameHandle.points[1][2] == valueHandle and nameHandle.points[2][3] == "TOPRIGHT"
            and nameFont.justifyH == "RIGHT" and valueFont.justifyH == "LEFT",
            "mirrored native header preview lost percent-left/name-right anchors")
        plates.enemyMirrorHeader = false
        nameHandle.previewUI:Paint()
        assert(nameHandle.points[1][2] ~= valueHandle and nameFont.justifyH == "LEFT"
            and valueFont.justifyH == "RIGHT", "mirrored header leaked after switching it off")
        plates.enemyTextMode, setup.unitNameAnchorStyle, plates.enemyLook = mode, anchor, look
        nameHandle.previewUI:Paint()
    end
    local spellIcon = assert(registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.CastIcon"])
    assert(not spellIcon:IsShown() and S.Config("nameplates").enemyCastSpellIcon == false)
    optionsNS.OpenNameplateStatusSection("enemy", "target")
    assert(RightClick("castIcon", "enemyCastSpellIcon") == "enemyCastSpellIcon" and PlatePart() == "castIcon"
        and S.Config("nameplates").enemyCastSpellIcon == false,
        "a disabled Blizzard cast layer should open the castbar switches without altering runtime settings")
    -- The whole nameplate selected: no part's state (the cast icon's interruptible cast) rules the sample.
    assert(plateNav.SelectPart("plate") and PlatePart() == "plate")
    S.Set("nameplates", "enemyCastSpellIcon", true)
    ui:Paint()
    assert(spellIcon:IsShown(), "enabling Blizzard's spell icon did not update the preview")
    do
        local plates = S.Config("nameplates")
        local original = Suite.CopyValue(plates)
        local setup, get, blocked = NamePlateSetupOptions, C_CVar.GetCVar, ui.uninterruptible
        NamePlateSetupOptions = { horizontalScale = 1.25, verticalScale = 1.25,
            useClassicHealthBar = false, useClassicCastBar = false, spellNameInsideCastBar = false }
        C_CVar.GetCVar = function(key) if key == "nameplateStyle" then return "5" end return get(key) end
        plates.enemyLook, plates.enemyBarGeometry, plates.nativeStyle, plates.nativeSize = 3, 2, 7, 4
        plates.enemyCastEnabled, plates.enemyCastDisplay, plates.enemyCastSpellIcon = 2, 2, true
        plates.enemyCastIconOffsetX, plates.enemyCastIconOffsetY = 260, 14
        plates.enemyCastShieldOffsetX, plates.enemyCastShieldOffsetY = 260, 14
        plates.enemyCastTextOffsetX, plates.enemyCastTextOffsetY = -13, 14
        ui.uninterruptible = false
        ui:Paint()
        local text = registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.CastText"]
        local shield = registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.CastShield"]
        assert(spellIcon.width == 15 and spellIcon.height == 15 and spellIcon.points[1][1] == "TOPLEFT"
            and spellIcon.points[1][4] == 260 and spellIcon.points[1][5] == 14,
            "Legacy preview lost effective native icon size or right-icon anchor")
        assert(text.points[1][1] == "LEFT" and text.points[1][3] == "BOTTOMLEFT"
            and text.points[1][4] == 4 and text.points[1][5] == 6.5,
            "Legacy preview spell name does not use the native icon-relative baseline")
        ui.uninterruptible = true
        ui:Paint()
        assert(not spellIcon:IsShown() and shield:IsShown(), "Legacy uninterruptible cast showed icon beside shield")
        shield.scripts.OnMouseDown(shield, "LeftButton")
        shield.scripts.OnMouseUp(shield, "LeftButton")
        shield.scripts.OnClick(shield, "LeftButton")
        assert(ui.body._selectedHandle == shield and optionsNS.NameplatesElements.ForHandle(shield).key == "castShield"
            and ui.inspector.part and (ui.inspector.part.key == "cast" or ui.inspector.part.key == "castShield"),
            "Cast shield did not open its options")
        -- Selecting the shield forces an uninterruptible sample. Release it before checking the visible icon.
        assert(not spellIcon:IsShown() and shield:IsShown(), "shield selection lost its cast state")
        assert(plateNav.SelectPart("plate") and PlatePart() == "plate")
        NamePlateSetupOptions.spellNameInsideCastBar = true
        ui.uninterruptible = false
        ui:Paint()
        assert(spellIcon:IsShown() and not shield:IsShown(), "leaving the shield did not restore the interruptible cast")
        assert(spellIcon.points[1][1] == "LEFT" and text.points[1][3] == "LEFT"
            and text.points[1][4] == 4 and text.points[1][5] == 14,
            "inside cast preview retained the outside cast baseline")
        NamePlateSetupOptions.spellNameInsideCastBar = false
        plates.enemyCastHeight, plates.enemyCastIconSize, plates.enemyCastTimeFormat = 28, 40, 2
        plates.enemyCastWidthDelta = 24
        plates.enemyCastIconOffsetX, plates.enemyCastIconOffsetY = 262, 34
        plates.enemyCastTextOffsetX, plates.enemyCastTextOffsetY = -38, 34
        ui:Paint()
        local customCast = registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.Cast"]
        local customTime = registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.CastTime"]
        assert(customCast.width == 206 * 1.25 + 24 and customCast.height == 28 and spellIcon.width == 40 and spellIcon.height == 40
            and text.points[1][4] == 4 and text.points[1][5] == 14 and customTime.width == 90,
            "reference cast dimensions, centered name or elapsed/total preview diverged")
        plates.enemyBarGeometry = 1
        NamePlateSetupOptions.castBarHeight = 16
        NamePlateSetupOptions.castIconWidth, NamePlateSetupOptions.castIconHeight = 18, 20
        ui:Paint()
        local baseWidth = (flavor == "Forever" and 166 or 206) * 1.25
        assert(customCast.width == baseWidth + 24 and customCast.height == 28 and spellIcon.height == 40,
            "client-default geometry suppressed the cast dimension overrides")
        plates.enemyCastWidthDelta, plates.enemyCastHeight, plates.enemyCastIconSize = 0, 0, 0
        ui:Paint()
        assert(customCast.width == baseWidth and customCast.height == 16 and spellIcon.width == 18 and spellIcon.height == 20,
            "cast dimensions at zero did not keep Blizzard's client-specific values")
        NamePlateSetupOptions, C_CVar.GetCVar, ui.uninterruptible = setup, get, blocked
        for key, value in pairs(original) do plates[key] = value end
        ui:Paint()
    end
    S.Set("nameplates", "enemyCastSpellIcon", false)
    S.Set("nameplates", "enemyPreviewRole", 1)
    ui:Paint()
    assert(elite:IsShown() and not raid:IsShown(), "the true preview dropped a part that is on or kept the raid sample")
    local eliteRow = Row("classification")
    eliteRow.scripts.OnClick(eliteRow, "LeftButton")
    -- A row click selects the part and its element in the sample (the true preview: no status scenario).
    assert(elite:IsShown() and PlatePart() == "classification" and ui.body._selectedHandle == elite
        and S.Config("nameplates").enemyPreviewRole == 1,
        "elite preview layer did not summon the native elite scenario: " .. tostring(elite:IsShown())
        .. "/" .. tostring(PlatePart()))
    assert(plateNav.SelectPart("plate"))
    -- The cast shield's sample (its right-click above) lasts until the plate kind changes.
    optionsNS.ShowNameplatesSample("friendly", "friendly")
    optionsNS.ShowNameplatesSample("enemy", "enemy")
    assert(not ui.castSample, "changing the plate kind kept the cast shield sample")
    local nativeGet = C_CVar.GetCVar
    C_CVar.GetCVar = function(key)
        if key == "nameplateShowCastBars" then return "0" end
        if key == "nameplateInfoDisplay" or key == "nameplateCastBarDisplay" then return string.char(1, 64) end
    end
    S.Set("nameplates", "enemyPreviewRole", 3)
    S.Set("nameplates", "enemyTextMode", 1)
    S.Set("nameplates", "enemyRarityIcon", 1)
    S.Set("nameplates", "enemyCastEnabled", 1)
    S.Set("nameplates", "enemyCastDisplay", 1)
    ui:Paint()
    local cast = assert(registeredControls["menu2.suite_nameplates.nameplates.preview.enemy.Cast"])
    assert(not elite:IsShown() and not cast:IsShown(),
        "Keep Blizzard setting preview ignored native rarity or castbar flags")
    S.Set("nameplates", "enemyRarityIcon", 2)
    S.Set("nameplates", "enemyCastEnabled", 2)
    S.Set("nameplates", "enemyCastDisplay", 2)
    ui:Paint()
    assert(elite:IsShown() and cast:IsShown(), "preview did not show forced Blizzard elements")
    C_CVar.GetCVar = nativeGet
    S.Set("nameplates", "enemyPreviewRole", 1)
    S.Set("nameplates", "enemyTextMode", 4)
    S.Set("nameplates", "enemyRarityIcon", 1)
    S.Set("nameplates", "enemyCastEnabled", 2)
    S.Set("nameplates", "enemyCastDisplay", 2)
    ui:Paint()
    -- Blizzard's own enemy elements sit in their element's part; every castbar switch sits in a part of the
    -- castbar group (the castbar and its details), with a control there.
    local Elements = optionsNS.NameplatesElements
    for key, group in pairs({ enemyTextMode = "text", enemyRarityIcon = "icons", enemyRaidIcon = "icons",
        enemyCastEnabled = "cast", enemyCastDisplay = "cast", enemyCastSpellName = "cast",
        enemyCastSpellIcon = "cast", enemyCastSpellTarget = "cast" }) do
        local part = plateRegistry.PartOf(key)
        local def = part and Elements.BY_KEY[part.key]
        assert(def and def.group == group and plateNav.Reveal(key, { quiet = true }) and PlatePart() == (part.checklistParent or part).key
            and (PlateControl(key) or PlateSwitch(key)), key .. " is not in its " .. group .. " section")
    end
    optionsNS.NameplatesNav.Reveal = reveal
    current = previousContext
end
assert(not plateSections.suite_nameplates_nameplates_module and not plateSections.suite_nameplates_profileBehavior,
    "Basics should own the plate options without standalone settings for profiles")
-- The plate's look and the friendly NPC names live where their old Basics sections now open.
for key, section in pairs({ enemyLook = "enemyBasics", neutralLook = "neutralBasics", friendlyLook = "friendlyBasics", friendlyNpcLook = "friendlyNpcBasics", friendlyNPCs = "friendlyNpcBasics" }) do
    local home = plateRegistry.LegacySection("suite_nameplates_" .. section)
    local previousContext = current
    current = contexts.suite_nameplates
    assert(home and plateRegistry.PartOf(key) == home and plateNav.Reveal(key, { quiet = true }) and PlateControl(key),
        key .. " is not in its " .. section .. " section")
    current = previousContext
end
assert(not registeredControls["menu2.suite_nameplates.nameplates.action.colors"], "standalone color button survived")
for _, key in ipairs({ "enemyTargetColor", "enemyCasterColor", "friendlyBorderColor" }) do
    assert(ColorReachable(plateMod, key), key .. " is absent from its three-dot color menu")
end
-- Every visible catalog color has its one entry: an accordion section's ::: (the colors gathered above)
-- or, on an editor page, the ::: of the part its search hit opens. A data bar on the shared style edits
-- its style colors on All bars (its own bar<N>... keys appear with its own style).
local function SharedBarStyleKey(id, key)
    local bar, rest = key:match("^bar(%d+)(%u.*)$")
    if id ~= "dataTexts" or not bar or S.Config(id)["bar" .. bar .. "StyleOverride"] then return nil end
    local shared = rest:sub(1, 1):lower() .. rest:sub(2)
    for _, styleKey in ipairs(Suite.DataTextStyleKeys) do
        if styleKey == shared then return shared end
    end
end
for _, id in ipairs(Suite.SuiteOrder) do
    local spec = Suite.SuiteCatalog[id]
    local controls = spec.getControls and spec.getControls(S.Config(id)) or spec.controls
    local mod = optionsNS.EditorRegistry.Modules()[id]
    -- A module this client cannot run (the Forever flight timer on Retail) shows no page or tab here.
    local onClient = not spec.available or spec.available() ~= false
    for _, rule in ipairs(onClient and controls or {}) do
        if rule.color and not rule.hidden and not rule.previewOnly then
            local template = rule.key:gsub("^bar%d+", "bar1"):gsub("^w%d+", "w1")
            if id == "cooldownManager" and rule.suffix then template = "c1_" .. rule.suffix end
            local shared = SharedBarStyleKey(id, rule.key)
            -- A registry's dropped setting (its reason and proof in the registry: a text that never
            -- shows on that plate kind) has no control on purpose.
            assert(shortcutColors["msufsuite." .. id .. "." .. template]
                or id == "reputationBar" and ColorReachable(optionsNS.EditorRegistry.Modules().characterPanel,
                    "reputationBar:" .. rule.key, "msufsuite.reputationBar." .. rule.key)
                or mod and (mod.registry.Dropped(rule.key) or ColorReachable(mod, shared or rule.key)),
                "Suite accordion dots omit " .. id .. "." .. rule.key)
        end
    end
end
do
    local chat = optionsNS.EditorRegistry.Modules().chat
    assert(chat.nav.SelectPart("tabs"))
    local switch = chat.allSettings.Current(chat.nav.ui).groups.Underline.header.homeSwitch
    assert(switch.motionScriptsWhileDisabled and switch.tooltip and type(switch.tooltip.body) == "function",
        "the Chat Underline switch cannot explain why it is disabled on hover")
end
-- A homes page (Menu/EditorHomes.lua) has no accordion shortcut: a bar's colors sit behind the ::: of that bar's
-- own section, so its picker writes only the bar it shows.
local cdmMod = optionsNS.EditorRegistry.Modules().cooldownManager
local cdmHomes = optionsNS.EditorHomes.Of(cdmMod)
if cdmHomes then
    assert(ColorReachable(cdmMod, "ess_borderColor"), "the Essential border color is not behind the ::: of its bar")
end
local cdmLook
for _, section in ipairs(cdmHomes and {} or contexts.suite_cooldownManager.sections) do
    if section.sectionId == "suite_cooldownManager_look" then cdmLook = section; break end
end
assert(cdmHomes or cdmLook and cdmLook.colorShortcut, "Cooldown bar colors lost their accordion shortcut")
local cdmBorder
for _, target in ipairs(cdmHomes and {} or cdmLook.colorShortcut.options.getTargets()) do
    if target.sourceSettingKey == "msufsuite.cooldownManager.c1_borderColor" then cdmBorder = target; break end
end
assert(cdmHomes or cdmBorder and cdmBorder.settingKey == "msufsuite.cooldownManager.ess_borderColor",
    "Cooldown color shortcut does not follow the selected bar")
if not cdmHomes then
    local oldEncode, oldDecode = MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString
    MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString = function() return "" end, function() return nil end
    optionsNS.ForgetAvailability()
    local c = S.Config("cooldownManager")
    local enabled, on, border, class, previous = c.enabled, c.ess_on, c.ess_showIconBorder, c.ess_borderClass, c.ess_borderColor
    c.enabled, c.ess_on, c.ess_showIconBorder, c.ess_borderClass = true, true, true, false
    assert(cdmBorder.isEnabled(), "the active bar's custom border must be editable")
    cdmBorder.set(0x12/255, 0x34/255, 0x56/255)
    assert(c.ess_borderColor == "123456", "Cooldown color shortcut wrote to the wrong bar")
    c.ess_on = false
    assert(not cdmBorder.isEnabled() and cdmBorder.set(1, 0, 0) == false and c.ess_borderColor == "123456",
        "a color shortcut opened before the bar was disabled still wrote to it")
    c.enabled, c.ess_on, c.ess_showIconBorder, c.ess_borderClass, c.ess_borderColor = enabled, on, border, class, previous
    MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString = oldEncode, oldDecode
    optionsNS.ForgetAvailability()
end
-- An unavailable module must still let users change its saved switch. The
-- runtime stays off until its client capability or AddOn is available.
-- (The action bar module switch sits in the editor's top bar.)
local actionBarsHeader = assert(optionsNS.EditorRegistry.Module("actionbars").nav.ui.enableSwitch,
    "the action bar page has no module switch")
loaded.Bartender4 = true
current = contexts.suite_actionbars
M.RequestRefresh()
assert(S.Availability("actionbars") == false and actionBarsHeader.enabled,
    "unavailable action bars locked their module switch")
M.activeKey = current.key
actionBarsHeader.set(false)
assert(#M.rebuiltViews == 1 and M.rebuiltViews[1] == "off", "disabling action bars did not show the off card once")
actionBarsHeader.set(true)
assert(#M.rebuiltViews == 2 and M.rebuiltViews[2] == "on" and not M.invalidations[current.key],
    "re-enabling action bars must restore the editor once and keep both views cached")
assert(S.Config("actionbars").enabled and not S.states.actionbars.active,
    "unavailable action bars started or failed to save their enabled preference")
M.activeKey = nil
actionBarsHeader.set(false)
assert(M.invalidations[current.key] == 1 and S.Config("actionbars").enabled == false,
    "disabling inactive action bars must save the choice and invalidate the page once")
loaded.Bartender4 = nil
M.RequestRefresh()
local qolPage = contexts.suite_qualityOfLife
function qolPage.Section(name)
    local page = contexts[optionsNS.QoLOwners.PageFor(name:match("^([^_]+)_"))] or qolPage
    local rows = page.qualityOfLifeFeatureRows or (page.entry and page.entry.qualityOfLifeFeatureRows)
    local row = rows and rows["suite_qualityOfLife_" .. name]
    assert(row and row.toggle, "missing Quality of Life feature: " .. name)
    -- The old tests exercise the same independent feature switches and color
    -- actions after the feature rows move between category tabs.
    return {
        headerSwitch = row.toggle,
        colorShortcut = row.colorShortcut or (row.body and row.body.colorShortcut),
    }
end
local qolHeader = qolPage.Section("qol_repair").headerSwitch
C_AddOns.GetAddOnEnableState = function(name)
    return name == "MSUF_Suite_QualityOfLife" and 0 or 1
end
current = contexts.suite_qualityOfLife
M.RequestRefresh()
assert(S.Availability("qol") == false and qolHeader.enabled,
    "disabled Quality of Life AddOn locked its feature switch")
qolHeader.set(true)
assert(S.Config("qol").enabled and S.Config("qol").repair and not S.states.qol.active,
    "unavailable Quality of Life feature did not save its switch")
qolHeader.set(false)
C_AddOns.GetAddOnEnableState = AllEnabled
M.RequestRefresh()
-- The Edit Mode buttons call S.OpenEditMode, an export of the load-on-demand
-- runtime: until MSUF_Suite_Modules loads they stay disabled and do nothing.
do
    local EDIT_BUTTONS = {
        { "suite_qualityOfLife", "combatMovementCue.action.edit", "combatMovementCue", "combat" },
        { "suite_qualityOfLife", "burningRushCue.action.edit", "burningRushCue", "combat" },
    }
    local status, availability = S.Status, S.Availability
    assert(S.OpenEditMode == nil, "this fixture must not load the Suite runtime")
    S.Status, S.Availability = function() return "Active" end, function() return true end
    local bagsEnabled, bar1Enabled = S.Config("bags").enabled, S.Config("dataTexts").bar1Enabled
    S.Config("bags").enabled, S.Config("dataTexts").bar1Enabled = true, true
    OpenAllBags = function() end
    -- UX12 E40: Data bars and the HUD displays move in MSUF Edit Mode (host toolbar), not from a page button.
    assert(registeredControls["menu2.suite_dataTexts.dataTexts.action.moveBar"] == nil
        and registeredControls["menu2.suite_hud.xpBar.action.edit"] == nil
        and registeredControls["menu2.suite_hud.skyriding.action.edit"] == nil,
        "a page still has its own Move in Edit Mode button")
    local function Enabled(entry, button)
        if entry.chip then return button:IsShown() and button.alpha == 0.9 end
        return button.enabled == true
    end
    local opened
    for _, entry in ipairs(EDIT_BUTTONS) do
        local button = assert(registeredControls["menu2." .. entry[1] .. "." .. entry[2]], entry[2] .. " is missing")
        current = contexts[entry[1]]
        S.OpenEditMode = nil
        M.RequestRefresh()
        assert(not Enabled(entry, button), entry[2] .. " stayed enabled without the Suite runtime")
        button.scripts.OnClick(button)
        S.OpenEditMode = function(id, element, strict, popup)
            opened = { id, element, strict, popup }
            return true
        end
        M.RequestRefresh()
        assert(Enabled(entry, button), entry[2] .. " stayed disabled with the Suite runtime")
        opened = nil
        button.scripts.OnClick(button)
        assert(opened and opened[1] == entry[3] and opened[2] == entry[4]
            and opened[3] == entry[5] and opened[4] == entry[5],
            entry[2] .. " did not open Edit Mode on its element with the requested popup behavior")
    end
    S.OpenEditMode, OpenAllBags = nil, nil
    S.Status, S.Availability = status, availability
    S.Config("bags").enabled, S.Config("dataTexts").bar1Enabled = bagsEnabled, bar1Enabled
    M.RequestRefresh()
end
-- The Minimap page runs on the editor shell (Menu/EditorShell.lua): its layout,
-- Basics view and enable switch are checked by suite_editor_shell_contract and
-- suite_minimap_basics_view_contract.
local dataPage = contexts.suite_dataTexts
-- The Buff Reminders page runs on the editor shell (homes): suite_buff_reminders_homes_contract and
-- suite_buff_reminders_page_contract check its client-specific consumables, the Choose buttons, the potion map button and
-- the composer. X and Y are typed under the preview or set in Edit Mode: the catalog help names the Edit Mode place.
for _, key in ipairs({ "x", "y" }) do
    assert(optionsNS.catalog.buffReminders.rules[key].help == "Set in Edit Mode: drag the reminders or type X and Y in their popup.",
        key .. "'s search hit does not say where the position is set")
end
assert(dataPage.dataTextShell.enableSwitch.parent == dataPage.dataTextShell.head, "Data bars lost its module switch")
for index = 1, 3 do
    local body = dataPage.entry._msuf2ResolveMissingSection("suite_dataTexts_bar" .. index)
    local shell = dataPage.dataTextShell
    -- Homes (DataTextsHomesData): the Whole bar row carries the bar's switch, as the pinned row did.
    local whole = shell.elementPanel.rowByKey.bar
    assert(body and whole and whole.switch and whole.switch:IsVisible(), "Data bar lacks a visible switch")
    assert(shell.elementPanel.model.Presence(shell, whole.def) == "bar" .. index .. "Enabled",
        "the bar's switch edits a different bar")
end

local ownStyle
for _, widget in ipairs(dataPage.widgets) do
    if widget.meta and widget.meta.settingKey == "msufsuite.dataTexts.bar1StyleOverride" then ownStyle = widget end
end
assert(ownStyle and ownStyle.rowKind == "toggle", "DataTexts own-style control is missing")
assert(Suite.Suite.Set("dataTexts", "backgroundOpacity", 55))
ownStyle.set(true)
assert(Suite.Suite.Config("dataTexts").bar1StyleOverride
    and Suite.Suite.Config("dataTexts").bar1BackgroundOpacity == 55,
    "own style did not copy the current shared settings")
ownStyle.set(false)
assert(not Suite.Suite.Config("dataTexts").bar1StyleOverride,
    "own style did not return to shared settings")
-- Source choices require a deliberate selection; opening an inspector does
-- not silently populate a place with the first unused source.
do
    local tile = assert(registeredControls["menu2.suite_dataTexts.dataTexts.bar1Slot2.preview"])
    local before = S.Config("dataTexts").bar1Slot2
    tile.scripts.OnClick(tile)
    assert(S.Config("dataTexts").bar1Slot2 == before, "preview selected an unsolicited source")
end
-- Shadow opacity and distance follow the shadow switch, in the shared text
-- style and in a bar's own style, like every other module's text settings.
do
    local config, rules = Suite.Suite.Config("dataTexts"), Suite.SuiteCatalog.dataTexts.rules
    local keys = { "enabled", "fontRendering", "fontShadow", "bar1Enabled", "bar1StyleOverride",
        "bar1FontRendering", "bar1FontShadow" }
    local saved = {}
    for _, key in ipairs(keys) do saved[key] = config[key] end
    config.enabled, config.fontRendering = true, 1
    config.bar1Enabled, config.bar1StyleOverride, config.bar1FontRendering = true, true, 1
    for _, prefix in ipairs({ "font", "bar1Font" }) do
        for _, shadow in ipairs({ false, true }) do
            config[prefix .. "Shadow"] = shadow
            for _, suffix in ipairs({ "ShadowOpacity", "ShadowDistance" }) do
                assert(optionsNS.RuleEnabled("dataTexts", rules[prefix .. suffix]) == shadow,
                    "DataTexts " .. prefix .. suffix .. " ignores the text shadow switch")
            end
        end
    end
    for _, key in ipairs(keys) do config[key] = saved[key] end
end
for _, id in ipairs({ "actionbars", "cooldownManager", "bags", "dataTexts", "skyriding", "chat" }) do
    local rules = Suite.SuiteCatalog[id].rules
    for _, key in ipairs({ "font", "fontRendering", "fontShadow", "fontShadowOpacity", "fontShadowDistance" }) do
        assert(rules[key], id .. " is missing the shared text effect " .. key)
    end
    assert(rules.fontRendering.default == 3 and S.Config(id).fontRendering == 3,
        id .. " did not start with Slug rendering")
end
assert(Suite.SuiteCatalog.damageMeter.rules.rendering.default == 3
    and Suite.SuiteCatalog.damageMeter.rules.outline.default == 2
    and S.Config("damageMeter").rendering == 3,
    "Damage Meter default is not outlined Slug")
assert(Suite.SuiteCatalog.bags.rules.fontShadow.default == false,
    "Bags default enables a shadow that Slug cannot render")
local savedChat = S.Config("chat")
assert(Suite.SuiteCatalog.chat.rules.copyMessages.default == false and savedChat.copyMessages == false,
    "chat message copying must be off by default")
-- The Chat page runs on the editor shell: its timestamp dropdown and Clear saved chat
-- history checks live in suite_chat_immersive_options_contract.lua; its font sizes are
-- preview grips and its group summaries are checked in suite_chat_preview_geometry_contract.lua.
savedChat.fontRendering = 1
S.Normalize(Suite.DB)
assert(savedChat.fontRendering == 1, "normalization overwrote an existing Smooth selection")
savedChat.fontRendering = 3
for _, name in ipairs(Suite.MinimapInfoFields) do
    for _, suffix in ipairs({ "Font", "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }) do
        assert(Suite.SuiteCatalog.minimap.rules["info" .. name .. suffix],
            "Minimap " .. name .. " is missing " .. suffix)
    end
    assert(Suite.SuiteCatalog.minimap.rules["info" .. name .. "Rendering"].default == 3
        and S.Config("minimap")["info" .. name .. "Rendering"] == 3,
        "Minimap " .. name .. " did not start with Slug")
end
for _, suffix in ipairs({ "Font", "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }) do
    assert(Suite.SuiteCatalog.minimap.rules["infoDifficulty" .. suffix],
        "Minimap difficulty text is missing " .. suffix)
end
assert(Suite.SuiteCatalog.minimap.rules.infoDifficultyRendering.default == 3,
    "Minimap difficulty text did not default to Slug")
for bar = 1, 3 do
    for _, key in ipairs({ "fontRendering", "fontShadow", "fontShadowOpacity", "fontShadowDistance" }) do
        assert(Suite.SuiteCatalog.dataTexts.rules["bar" .. bar .. key:sub(1, 1):upper() .. key:sub(2)],
            "DataText bar " .. bar .. " is missing " .. key)
    end
    assert(Suite.SuiteCatalog.dataTexts.rules["bar" .. bar .. "FontRendering"].default == 3,
        "DataText bar " .. bar .. " did not default to Slug")
end
do
local qolFeaturesByCategory = {
    character = {
        "chatProfileLinks_profile_links",  "loadoutReminder_loadout_reminder", "macroBuilder_macro_builder",
        "characterExtras_character_extras", "collectionNewMarkers_collection_markers",
        "playerAuras_player_auras", "playerAuraSkins_player_aura_skins",
        "characterUpgradeWindow_upgrade_equipment", "socketGemSuggestions_socket_gems", "durabilityAlert_durability_warning",
    },
    lootMerchants = {
        "manualRolls_manual_rolls", "merchantQuestNeeds_merchant_quest_needs",
        "lootWindow_loot_window",
        "lootRolls_loot_rolls",
         "loot_collection",  "vaultSpec_vault_spec",
        "loot_history", "merchantLevel_merchant_level", "lootContainers_open_containers",
        "qol_repair", "qol_junk",  "merchantList_merchant_list",
    },
    questsProfessions = {
        "professionHints_profession_hints", "dialogKeys_dialog_keys",
        "worldQuestTab_world_quest_tab",
        "quests_automation", "preyHelper_prey_helper", "questRewardValue_quest_reward_value", "trainerLearnAll_trainer_all",
        "fishingComfort_fishing_comfort", "professionAppearance_profession_outfits",
    },
    groups = {
        "groupFinderLocations_group_finder_locations", "keystoneReadyCheck_keystone_preparation",
        "groupRaidShortcuts_raid_shortcuts", "trustedPartyInvites_trusted_invites", "autoResponses_auto_responses",
        "releaseProtection_release_protection", "groupFinderExitReminder_group_finder_exit",
        "groupFinderDoubleClick_group_finder_double_click", "groupFinderTools_group_finder_tools",
        "groupFinderApplicantSort_group_finder_applicant_sort", "mythicKeyShare_keystone_command",
        "mythicAutoQueue_mythic_auto_queue", "mythicResetReminder_mythic_reset", "bonusRollReminder_bonus_roll_reminder", "combatLog_log_dungeons", "delveSolePower_delve_sole_power",
    },
    travel = {
        "foreverFlightPoints_forever_flight_points", "foreverPartyMap_forever_party_map",
        "navigationHUD_navigation_hud", "navigation_navigation_basics",
        "waypointLists_saved_waypoints",
        "waypoints_waypoint_command",  "glimmer_glimmer_objects", "dungeonPortals_dungeon_portals",
        "foreverWorldMap_forever_world_map", "foreverTracking_forever_tracking",
    },
    interface = {
        "bonusRollConfirm_bonus_roll", "mailReceipts_mailReceipts",
        "dailyComfort_daily_comfort", "soundProfiles_sound_volumes",
        "mailRecipients_mail_recipients", "mailTemplates_mailTemplates",
        "quietPopups_quiet_popups", "uiErrorFilter_ui_error_filter", "popupAttention_popup_attention", "notificationHistory_notice_history",
    },
    gameplay = {
        "castEnhancements_cast_extras", "targetDotEstimate_target_dot_estimate",
        "floatingCombatText_floating_combat_text", "procAlerts_proc_alerts",
        "actionTracker_action_tracker", "selfCombatText_self_combat_text", "combatStatsHUD_secondary_stats",
        "targetDistance_target_distance", "burningRushCue_burning_rush_cue",
        "combatMovementCue_movement_cue", "combatPetStatus_pet_status", "cursorEffects_cursor_effects",
        "battleRes_battle_res", "groupBloodlust_bloodlust_lockout", "groupDeathAlert_group_death_alert",
        "innervateCue_innervate_cue", "enemyCastStack_dungeon_casts",
        "igniteTracker_ignite_tracker", "powershiftPreview_powershift_preview",
        "totemSets_totem_sets", "battlegroundTimers_battleground_timers",
    },
}
local qolRows = assert(qolPage.qualityOfLifeFeatureRows
    or (qolPage.entry and qolPage.entry.qualityOfLifeFeatureRows),
    "Quality of Life feature rows were not exposed to direct navigation")
assert(qolRows.suite_qualityOfLife_partyEffects_party_effects == nil, "Celebrations row is still visible")
assert(qolRows.suite_qualityOfLife_macroBuilder_macro_builder ~= nil, "Consumable macros has no Quality of Life row")
local graphics
local qolView = qolPage.entry and qolPage.entry.qualityOfLifeView
if qolView then qolView:SelectCategory("interface") end
for _, section in ipairs(qolPage.sections) do
    if section.sectionId == "suite_qualityOfLife_graphics_performance" then graphics = section end
    assert(not (section.sectionId and section.sectionId:find("^suite_qualityOfLife_category_")),
        "QoL primary categories still render as a stack of accordions")
end
assert(graphics, "graphics actions must retain their own exact accordion")
local categoriesSeen, sourceCategories = {}, optionsNS.QoLView.GetCategories()
local categoryOrder = { "character", "lootMerchants", "questsProfessions", "groups", "travel", "interface", "gameplay" }
assert(#sourceCategories == #categoryOrder, "legacy host must expose six QoL tabs and the Gameplay fallback")
for index, category in ipairs(sourceCategories) do
    assert(category.id == categoryOrder[index] and not categoriesSeen[category.id],
        "Quality of Life categories lost their stable primary order")
    categoriesSeen[category.id] = true
end
local expectedQolFeatureCount = 0
local expectedQolFeatures = {}
for category, features in pairs(qolFeaturesByCategory) do
    assert(categoriesSeen[category], "missing Quality of Life category: " .. category)
    for _, name in ipairs(features) do
        assert(not expectedQolFeatures[name], "duplicate expected Quality of Life feature: " .. name)
        expectedQolFeatures[name] = category
        local oldSectionId = "suite_qualityOfLife_" .. name
        local row = assert(qolRows[oldSectionId], "missing Quality of Life feature row: " .. name)
        expectedQolFeatureCount = expectedQolFeatureCount + 1
        local targetSection, targetPage = oldSectionId, "suite_qualityOfLife"
        assert(row.category == category and row.toggle and row.toggle.meta
            and row.toggle.meta.sectionId == targetSection,
            "Quality of Life feature has wrong category or no independent switch: " .. name)
        local search = row.toggle.searchMeta
        local help = rawget(row.toggle, "tooltip")
        assert(search and search.pageKey == targetPage and search.kind == "toggle"
            and search.sectionId == targetSection
            and search.settingKey == row.toggle.meta.settingKey
            and help and not row.settings and type(help.title) == "string",
            "Quality of Life feature lost its direct search entry or help: " .. name)
    end
end
-- Owner decision (2026-10-03): both cinematic skips stay, off by default,
-- and their controls warn that skipping ends Blizzard's movie or cinematic
-- from addon code.
;(function()
    local record = assert(qolRows["suite_qualityOfLife_dailyComfort_daily_comfort"], "Daily UI comforts has no row")
    record.reveal(true)
    local warning = optionsNS.Tr("Can rarely cause an \"Interface action blocked\" message later.")
    local found = {}
    for _, widget in ipairs(qolPage.widgets) do
        local meta = rawget(widget, "meta")
        local key = type(meta) == "table" and meta.settingKey
        if key == "msufsuite.dailyComfort.skipCinematicConfirm" or key == "msufsuite.dailyComfort.autoSkipCinematic" then
            local tooltip = rawget(widget, "tooltip")
            assert(tooltip and tooltip.body == warning, key .. " has no cinematic warning")
            found[#found + 1] = key
        end
    end
    assert(#found == 2, "the cinematic skip controls were not built")
    local rules = S.catalog.dailyComfort.rules
    assert(rules.skipCinematicConfirm.default == false and rules.autoSkipCinematic.default == false
        and rules.autoSkipCinematic.automation and S.catalog.dailyComfort.defaultEnabled == false,
        "a cinematic skip is on by default")
end)()
local actualQolFeatureCount = 0
for name in pairs(qolRows) do
    actualQolFeatureCount = actualQolFeatureCount + 1
    assert(expectedQolFeatures[name:gsub("^suite_qualityOfLife_", "")],
        "Quality of Life feature was not assigned to the proposed categories: " .. name)
end
assert(actualQolFeatureCount == expectedQolFeatureCount,
    "Quality of Life features are missing or duplicated: expected " .. expectedQolFeatureCount .. ", rendered " .. actualQolFeatureCount)
assert(#optionsNS.QualityOfLifeCategories == 6, "Quality of Life source should define six primary categories")
local sourceSeen, sourceCount, subgroupCount, expectedRenderedOrder = {}, 0, 0, {}
local function CheckFeatureList(features, category, tab, appendRenderedOrder)
    local previousTitle
    for _, feature in ipairs(features) do
        local title = optionsNS.Tr(feature.title)
        assert(not previousTitle or previousTitle < title,
            "Quality of Life features are not alphabetic inside " .. category .. "/" .. tostring(tab))
        previousTitle = title
        local name = feature.id .. "_" .. feature.sections[1]
        assert(expectedQolFeatures[name] == category
            and feature.category == category and (tab == false or feature.tab == tab),
            "Quality of Life feature source has the wrong category or tab: " .. name)
        if appendRenderedOrder then
            assert(not sourceSeen[name], "Quality of Life feature rendered twice: " .. name)
            sourceSeen[name] = true
            sourceCount = sourceCount + 1
            expectedRenderedOrder[#expectedRenderedOrder + 1] = "suite_qualityOfLife_" .. name
        end
    end
end
for _, category in ipairs(sourceCategories) do
    assert(categoriesSeen[category.id], "unknown Quality of Life source category: " .. tostring(category.id))
    CheckFeatureList(category.features, category.id, false, false)
    assert(category.tabs == nil and #category.subgroups > 0, "QoL category retained nested tab navigation")
    for _, subgroup in ipairs(category.subgroups) do
        subgroupCount = subgroupCount + 1
        CheckFeatureList(subgroup.features, category.id, subgroup.id, true)
    end
end
assert(subgroupCount == 16 and sourceCount == expectedQolFeatureCount,
    "Quality of Life subgroups or rendered feature inventory changed")
local renderedOrder = assert(qolPage.qualityOfLifeFeatureOrder,
    "Quality of Life page did not record the rendered feature order")
assert(#renderedOrder == #expectedRenderedOrder,
    "Quality of Life rendered feature count differs from its source")
for i, sectionId in ipairs(expectedRenderedOrder) do
    assert(renderedOrder[i] == sectionId,
        "Quality of Life rendered feature order differs from its sorted source: " .. sectionId)
end
local route = {
    ["msufsuite.actionTracker.rows"] = "actionTracker_action_tracker",
    ["msufsuite.xpBar.width"] = "xpBar_xp_bar",
    ["msufsuite.skyriding.width"] = "skyriding_flight_hud",
    ["msufsuite.skyriding.font"] = "skyriding_flight_hud",
    ["msufsuite.skyriding.barTexture"] = "skyriding_flight_hud",
    ["msufsuite.skyriding.barHeight"] = "skyriding_flight_hud",
    ["msufsuite.skyriding.panelOpacity"] = "skyriding_flight_hud",
    ["msufsuite.qol.repairLimit"] = "qol_repair",
    ["msufsuite.qol.junkReport"] = "qol_junk",
    ["msufsuite.quests.onlyIDs"] = "quests_automation",
    ["msufsuite.loot.lootModifier"] = "loot_collection",
    ["msufsuite.loot.historyMode"] = "loot_history",
    ["msufsuite.combatLog.raidNormal"] = "combatLog_log_dungeons",
    ["msufsuite.durabilityAlert.threshold"] = "durabilityAlert_durability_warning",
    ["msufsuite.battleRes.point"] = "battleRes_battle_res",
}
M.RegisterSearchProvider = function() return true end
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/SearchProvider.lua"))("MSUF_Suite_Options", optionsNS)
assert(loadfile(root .. "/MSUF_Suite_Options/Menu/Search.lua"))("MSUF_Suite_Options", optionsNS)
local indexed, routed = {}, {}
for _, row in ipairs(optionsNS.SearchRows()) do
    local expected = route[row.settingKey]
    if expected then
        local id, key = row.settingKey:match("^msufsuite%.([^.]+)%.(.+)$")
        local page = optionsNS.QoLOwners.PageFor(id) or "suite_qualityOfLife"
        assert(not indexed[row.settingKey] and row.pageKey == page and row.sectionId == "suite_qualityOfLife_" .. expected,
            "cold search lost its stable setting identity: " .. row.settingKey)
        indexed[row.settingKey] = row
        if page == "suite_hud" then
            local mod = optionsNS.EditorRegistry.Module(id)
            local shell = optionsNS.HUDMenu.Choose(optionsNS.HUDMenu.ui, id)
            local part = mod.registry.PartOf(key)
            assert(mod.nav.Reveal(key, { quiet = true }) and mod.inspector.Part(shell) == part,
                "HUD search opened the wrong part: " .. row.settingKey)
            local panel = mod.allSettings.Current(shell)
            assert(mod.registry.PreviewEdited(mod.registry.Setting(key)) or panel and panel.rowByKey[key],
                "HUD exact setting has no preview or inspector control: " .. row.settingKey)
            routed[row.settingKey] = true
        end
    end
end
for _, widget in ipairs(qolPage.widgets) do
    local meta = rawget(widget, "meta")
    local row = meta and indexed[meta.settingKey]
    if row then
        local live = widget.searchMeta
        assert(live and live.pageKey == row.pageKey and live.settingKey == row.settingKey and live.sectionId == row.sectionId,
            "opened Quality of Life setting duplicates its cold search result")
        routed[row.settingKey] = true
    end
end
for key in pairs(route) do assert(indexed[key] and routed[key], "search lost " .. key) end
end
do
    local actionToggle = qolPage.Section("actionTracker_action_tracker").headerSwitch
    assert(S.Config("actionTracker").look == 6 and S.Config("actionTracker").rows == 5,
        "Action tracker must start with the Suite factory look")
    actionToggle.set(true)
    assert(actionToggle.get() and S.Config("actionTracker").enabled,
        "Action tracker header switch did not enable its module")
    local actionControls = {}
    for _, widget in ipairs(qolPage.widgets) do
        local key = widget.meta and widget.meta.settingKey
        if key and key:match("^msufsuite%.actionTracker%.") then
            actionControls[key:match("%.([^.]+)$")] = widget
        end
    end
    assert(actionControls.look and actionControls.displayPreset and actionControls.rows and actionControls.fontSize
        and not actionControls.x and not actionControls.y and not actionControls.point,
        "Action tracker styling controls are missing")
    actionControls.displayPreset.set(2)
    assert(S.Config("actionTracker").displayPreset == 2,
        "Icon-only preset was not saved")
    actionControls.look.set(2)
    assert(S.Config("actionTracker").look == 2 and S.Config("actionTracker").panelColor == "0a1220",
        "Action tracker preset did not apply its palette")
    local colorTarget
    for _, target in ipairs(qolPage.Section("actionTracker_action_tracker").colorShortcut.options.getTargets()) do
        if target.settingKey == "msufsuite.actionTracker.panelColor" then colorTarget = target; break end
    end
    assert(colorTarget, "Action tracker row color is missing from its picker")
    colorTarget.set(1, 0, 0)
    assert(S.Config("actionTracker").look == 5 and S.Config("actionTracker").panelColor == "ff0000",
        "Action tracker custom color did not retain its Custom style")
    actionToggle.set(false)
    assert(not actionToggle.get(), "Action tracker header switch did not disable its module")
end
do
    local Page = optionsNS.HUDMenu
    local function Toggle(id, enabled)
        local shell = Page.Choose(Page.ui, id)
        local panel = shell.elementPanel
        local switch = panel.globalRow and panel.globalRow.switch
        -- Homes (P.<Id>HomesData): the home row whose switch edits the module's enabled, as the pinned row did.
        for _, row in ipairs(panel.globalRow and {} or panel.rows) do
            if not switch and row.switch and row.switch:IsVisible() and panel.model.Presence(shell, row.def) == "enabled" then
                switch = row.switch
            end
        end
        local click = assert(switch and switch:GetScript("OnClick"), "HUD module lacks its global switch: " .. id)
        if S.Config(id).enabled == enabled then
            click(switch, "LeftButton")
            assert(S.Config(id).enabled ~= enabled, "HUD switch did not change: " .. id)
        end
        click(switch, "LeftButton")
        assert(S.Config(id).enabled == enabled, "HUD switch lost its setting: " .. id)
        return shell
    end
    Toggle("xpBar", true)
    Toggle("xpBar", false)
    assert(optionsNS.ChoiceGates.xpBar == nil, "the XP bar hid one of its styles")
    -- Only the preview renderer is needed. The options contract keeps the gameplay module disabled.
    assert(loadfile(root .. "/MSUF_Suite_Modules/Surfaces.lua"))("MSUF_Suite_Modules", {})
    local previousSpell = C_Spell
    C_Spell = { GetSpellTexture = function() return 134400 end }
    local previousRenderer = S.DrawSkyridingPreview
    local previewSuite = setmetatable({ Install = function() end, Text = Suite.Text,
        Public = Suite.Public, Finite = Suite.Finite }, { __index = S })
    dofile(root .. "/tools/tests/suite_test_support.lua").QoLSquareShapes(previewSuite)
    assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Skyriding.lua"))("MSUF_Suite_QualityOfLife", { NS = Suite, Suite = previewSuite })
    S.DrawSkyridingPreview = assert(previewSuite.DrawSkyridingPreview)
    local shell = Toggle("skyriding", true)
    Page.ui.indicatorPreviews.skyriding.Paint()
    local mod, skyControls = optionsNS.EditorRegistry.Module("skyriding"), {}
    for _, key in ipairs({ "font", "barTexture", "look", "panelOpacity", "panelTexture", "trackTexture" }) do
        assert(mod.nav.Reveal(key, { quiet = true }), "Skyriding control does not open: " .. key)
        skyControls[key] = assert(mod.allSettings.Current(shell).rowByKey[key].widgets[1])
    end
    assert(skyControls.font.rowKind == "dropdown" and skyControls.barTexture.rowKind == "dropdown",
        "Skyriding font and texture must offer their choices")
    assert(mod.nav.Reveal("fontSize", { quiet = true }))
    local _, fontField = optionsNS.PreviewFields.Reveal("fontSize")
    assert(fontField and fontField.box, "Skyriding font size has no editable preview field")
    assert(mod.nav.Reveal("panelColor", { quiet = true }))
    local skyPanelColor, openColors = nil, optionsNS.W.OpenContextColors
    optionsNS.W.OpenContextColors = function(_, _, targets)
        for _, target in ipairs(targets) do
            if target.settingKey == "msufsuite.skyriding.panelColor" then skyPanelColor = target end
        end
    end
    local chip = shell.inspector.chips.colors
    chip:GetScript("OnClick")(chip, "LeftButton")
    optionsNS.W.OpenContextColors = openColors
    assert(skyPanelColor, "Skyriding panel color is missing from its three-dot picker")
    assert(skyControls.font.row.values()[1].text == "MSUF global font (default)",
        "Skyriding font picker does not describe its real default")
    skyControls.font.set("Test font")
    skyControls.barTexture.set("Test bars")
    fontField.data.set(15)
    skyControls.panelOpacity.set(45)
    assert(S.Config("skyriding").font == "Test font" and S.Config("skyriding").barTexture == "Test bars"
        and S.Config("skyriding").fontSize == 15 and S.Config("skyriding").panelOpacity == 45,
        "Skyriding styling changes were not saved")
    do
        local stage, config = CreateFrame("Frame", nil, UIParent), {}
        for key, value in pairs(S.Config("skyriding")) do config[key] = value end
        config.displayStyle, config.panelTexture, config.trackTexture = 1, "Interface\\Panel", "Interface\\Track"
        config.surfaceGradient, config.surfaceDirection = 60, 9
        S.DrawSkyridingPreview(stage, config)
        local preview = stage.suiteFlightPreview
        assert(preview.panel.surfaceBits == 9 and preview.panel.surfaceEdges[1]:IsShown())
        assert(preview.panel.texture == Suite.ResolveTexture(config.panelTexture))
        local track = Suite.ResolveTexture(config.trackTexture)
        assert(preview.speed.track.texture == track and preview.vigor.pips[1].track.texture == track and preview.surgeTrack.texture == track)
    end
    -- Homes (SkyridingHomesData): the look is a tile of the Colors section, written with its preset in one step.
    local lookTile = not skyControls.look.set and skyControls.look
    for _, widget in ipairs(lookTile and mod.allSettings.Current(shell).rowByKey.look.widgets or {}) do
        if widget.values and widget.values.look == 2 then lookTile = widget end
    end
    if lookTile then
        assert(lookTile.values and lookTile.values.look == 2, "Skyriding has no Midnight Dark tile")
        lookTile:GetScript("OnClick")(lookTile)
    else
        skyControls.look.set(2)
    end
    assert(S.Config("skyriding").look == 2 and S.Config("skyriding").panelColor == "151719"
        and S.Config("skyriding").accentColor == "b9ab86",
        "Skyriding preset did not apply its colors")
    skyPanelColor.set(1, 0, 0)
    assert(S.Config("skyriding").look == 4 and S.Config("skyriding").panelColor == "ff0000",
        "Changing a Skyriding color did not keep it as Custom")
    Toggle("skyriding", false)
    C_Spell = previousSpell
    S.DrawSkyridingPreview = previousRenderer
end
local repair, junk = qolPage.Section("qol_repair").headerSwitch, qolPage.Section("qol_junk").headerSwitch
repair.set(true)
assert(repair.get() and S.Config("qol").enabled and S.Config("qol").repair)
junk.set(true)
repair.set(false)
assert(not repair.get() and junk.get() and S.Config("qol").enabled,
    "turning off repair disabled active junk selling")
junk.set(false)
assert(not S.Config("qol").enabled, "inactive merchant helpers retained their runtime gate")
local collect, history = qolPage.Section("loot_collection").headerSwitch, qolPage.Section("loot_history").headerSwitch
collect.set(true)
history.set(true)
collect.set(false)
assert(not collect.get() and history.get() and S.Config("loot").enabled,
    "turning off collection disabled active loot history")
history.set(false)
assert(not S.Config("loot").enabled, "inactive loot helpers retained their runtime gate")
local quests, combatLog = qolPage.Section("quests_automation").headerSwitch, qolPage.Section("combatLog_log_dungeons").headerSwitch
quests.set(true)
combatLog.set(true)
assert(quests.get() and combatLog.get() and S.Config("quests").enabled
    and S.Config("combatLog").enabled, "quest or combat logging header switch did not enable its module")
quests.set(false)
combatLog.set(false)
assert(not quests.get() and not combatLog.get(), "quest or combat logging header switch did not disable its module")
do
    local durability = qolPage.Section("durabilityAlert_durability_warning").headerSwitch
    durability.set(true)
    assert(durability.get() and S.Config("durabilityAlert").enabled,
        "durability warning switch did not enable its module")
    durability.set(false)
    assert(not durability.get(), "durability warning switch did not disable its module")
end
do
    local battleRes = qolPage.Section("battleRes_battle_res").headerSwitch
    assert(S.Availability("battleRes") == (flavor == "Mainline"),
        "shared battle resurrection must be Retail-only")
    battleRes.set(true)
    assert(battleRes.get() and S.Config("battleRes").enabled,
        "battle resurrection switch did not enable its module")
    battleRes.set(false)
    assert(not battleRes.get(), "battle resurrection switch did not disable its module")
end
local oldColorEncode, oldColorDecode = MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString
MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString = function() return "" end, function() return nil end
optionsNS.ForgetAvailability()
local colorContext = { key = "opt_colors", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
current = colorContext
Suite.Options.BuildColorsCategory(colorContext, W.PageBuilder(colorContext))
local colorSections = {}
for _, section in ipairs(colorContext.sections) do colorSections[section.sectionId] = true end
-- Every available Suite module exposes its live synced color pickers across the grouped Suite Colors sections.
assert(colorSections.colors_suite_skin and colorSections.colors_suite_actionbars
    and colorSections.colors_suite_minimap and colorSections.colors_suite_nameplates
    and colorSections.colors_suite_chat and colorSections.colors_suite_damageMeter
    and colorSections.colors_suite_dataTexts and colorSections.colors_suite_cooldownManager
    and colorSections.colors_suite_buffReminders and colorSections.colors_suite_hud
    and colorSections.colors_suite_qol,
    "MSUF Colors missed grouped Suite color sections")

-- Visit every lazy sub-tab inside tabbed color sections so every color control is verified.
for _, tc in ipairs(colorContext.tabControls or {}) do
    for _, item in ipairs(tc.segment.values or {}) do tc.segment:Choose(item.value) end
end

local globalColors = {}
for _, widget in ipairs(colorContext.widgets) do
    if widget.rowKind == "color" and widget.meta then globalColors[widget.meta.settingKey] = widget end
end
-- Every available module's visible color rules are directly editable and synced; unavailable-client colors stay hidden.
local expectedColorCount = 0
for _, id in ipairs(Suite.SuiteOrder) do
    local spec = Suite.SuiteCatalog[id]
    local available = optionsNS.Available(id) == true
    local controls = available and (spec.getControls and spec.getControls(S.Config(id)) or spec.controls) or spec.controls
    for _, rule in ipairs(controls) do
        if rule.color and not rule.hidden then
            local key = "msufsuite." .. id .. "." .. rule.key
            if not available then
                assert(not globalColors[key], "MSUF Colors exposed an unavailable-client color: " .. key)
            else
                assert(globalColors[key], "MSUF Colors missed live Suite color: " .. key)
                expectedColorCount = expectedColorCount + 1
            end
        end
    end
end
local actualColorCount = 0
for _ in pairs(globalColors) do actualColorCount = actualColorCount + 1 end
assert(actualColorCount == expectedColorCount, "MSUF Colors has incomplete or duplicate Suite color rows")
assert(globalColors["msufsuite.dataTexts.bar1BackgroundColor"] and globalColors["msufsuite.cooldownManager.c1_borderColor"],
    "MSUF Colors missed live Data bars or Cooldown manager colors")
-- Live two-way sync: editing in Colors updates the Suite DB, and editor DB writes reflect in Colors getters.
local annSwatch = assert(globalColors["msufsuite.announcements.zoneColor"], "missing live Announcements swatch")
local prevAnnColor, prevAnnStyle = S.Config("announcements").zoneColor, S.Config("announcements").colorStyle
annSwatch.set(0x22/255, 0x44/255, 0x66/255)
assert(S.Config("announcements").zoneColor == "224466", "Colors swatch did not sync live to Announcements config")
S.Config("announcements").zoneColor = "aa5500"
local ar, ag, ab = annSwatch.get()
assert(math.abs(ar - 0xaa/255) < 0.01 and math.abs(ag - 0x55/255) < 0.01 and ab < 0.01,
    "Announcements editor change did not reflect in MSUF Colors swatch")
S.Config("announcements").zoneColor, S.Config("announcements").colorStyle = prevAnnColor, prevAnnStyle
-- A swatch counts as changed against its look, and a right-click puts the look's color back without leaving the look.
for _, case in ipairs({ { "actionbars", "look", 1, "borderColor" }, { "chat", "look", 1, "panelColor" },
    { "minimap", "stylePreset", 3, "borderColor" }, { "damageMeter", "look", 1, "trackColor" },
    { "dataTexts", "look", 1, "borderColor", "customColors" },
    { "dataTexts", "bar1Look", 1, "bar1BorderColor", "bar1CustomColors", "bar1StyleOverride" } }) do
    local id, lookKey, look, key, ownColors, override = unpack(case)
    local config, path = S.Config(id), id .. "." .. key
    local saved = Suite.CopyValue(config)
    local function RightClick()
        for _, refresh in ipairs(colorContext.refreshers) do refresh() end
        local swatch = globalColors["msufsuite." .. path]
        assert(swatch:IsEnabled(), path .. " cannot be reset")
        swatch.scripts.OnClick(swatch, "RightButton")
        return swatch.row
    end
    config.enabled = true
    if override then config[override], config.bar1Enabled = true, true end
    assert(optionsNS.Set(id, lookKey, look))
    local color, dormant = optionsNS.Get(id, key), config[key]
    assert(not globalColors["msufsuite." .. path].row.isModified(), path .. " looks changed right after choosing a look")
    RightClick()
    assert(optionsNS.Get(id, key) == color and optionsNS.Get(id, lookKey) == look, path .. " lost its look on a right-click")
    if ownColors then
        assert(config[ownColors] == false and config[key] == dormant, path .. " turned on its own colors on a right-click")
        globalColors["msufsuite." .. path].row.set(1, 0, 0)
        assert(config[ownColors] == true and globalColors["msufsuite." .. path].row.isModified(), path .. " kept no own color")
        assert(not RightClick().isModified() and optionsNS.Get(id, key) == color and config[ownColors] == true,
            path .. " did not return to its look's color")
    end
    for name in pairs(config) do config[name] = saved[name] end
    for name, value in pairs(saved) do config[name] = value end
end
-- The host's picker keeps a swatch's state as it opens and gives it back on Cancel, with everything a pick also writes:
-- the look, the color source, a Data Bars style's own colors and the changed marks.
do
    local function Same(a, b)
        for key, value in pairs(a) do if b[key] ~= value then return false, key end end
        for key in pairs(b) do if a[key] == nil then return false, key end end
        return true
    end
    local function Swatch(id, key)
        local swatch = globalColors["msufsuite." .. id .. "." .. key]
        assert(rawget(swatch, "_msuf2CaptureColorState"), id .. "." .. key .. " has no state for the picker's Cancel")
        return swatch
    end
    for _, case in ipairs({ { "actionbars", "borderColor", "look" }, { "objectives", "backgroundColor", "colorStyle" },
        { "announcements", "frameColor", "frameColorSource" }, { "dataTexts", "borderColor", "customColors", "labelColor" } }) do
        local id, key, companion, second = unpack(case)
        local config, state = S.Config(id), S.ModuleState(id)
        local swatch, other = Swatch(id, key), Swatch(id, second or key)
        config[companion] = Suite.SuiteCatalog[id].rules[companion].default
        if second then config[second], state.edited = "123456", { [second] = true } end
        local before, marks = Suite.CopyValue(config), Suite.CopyValue(state.edited or {})
        local captured, otherCaptured = swatch:_msuf2CaptureColorState(), other:_msuf2CaptureColorState()
        swatch.row.set(0.97, 0.03, 0.19)
        other.row.set(0.03, 0.97, 0.19)
        assert(config[companion] ~= before[companion], id .. " changed only its color")
        swatch:_msuf2RestoreColorState(captured)
        other:_msuf2RestoreColorState(otherCaptured)
        local same, changed = Same(before, config)
        assert(same, "Cancel left " .. id .. "." .. tostring(changed) .. " changed")
        assert(Same(marks, state.edited or {}), "Cancel left changed marks on " .. id)
    end
    -- The three-dot shortcuts open the same state.
    local open, chat, targets = W.OpenContextColors, S.Config("chat"), nil
    W.OpenContextColors = function(_, _, list) targets = list end
    optionsNS.OpenRuleColors(nil, "Colors", "chat", { Suite.SuiteCatalog.chat.rules.panelColor })
    W.OpenContextColors = open
    chat.look = Suite.SuiteCatalog.chat.rules.look.default
    local before = Suite.CopyValue(chat)
    local shortcutState = targets[1].captureState()
    targets[1].set(0.97, 0.03, 0.19)
    assert(chat.look == Suite.SuiteCatalog.chat.look.custom)
    targets[1].restoreState(shortcutState)
    assert(Same(before, chat), "Cancel in a color shortcut left the chat look changed")
    -- A profile switched behind the open picker keeps its own colors.
    local swatch, profile = Swatch("objectives", "backgroundColor"), Suite.DB
    local captured = swatch:_msuf2CaptureColorState()
    Suite.DB = Suite.CopyValue(profile)
    S.Config("objectives").backgroundColor = "123456"
    swatch:_msuf2RestoreColorState(captured)
    assert(S.Config("objectives").backgroundColor == "123456", "Cancel wrote into another profile")
    Suite.DB = profile
end

local barColor = globalColors["msufsuite.cooldownManager.c1_borderColor"]
local previousBarColor = S.Config("cooldownManager").c1_borderColor
barColor.set(0x12/255, 0x34/255, 0x56/255)
assert(S.Config("cooldownManager").c1_borderColor == "123456",
    "MSUF Colors did not write the individual cooldown bar color")
S.Config("cooldownManager").c1_borderColor = previousBarColor
MSUF_EncodeCompactTable, MSUF_TryDecodeCompactString = oldColorEncode, oldColorDecode
optionsNS.ForgetAvailability()
local skinColor = { 0.4, 0.5, 0.6, 0.7 }
MapkoSkin = {
    GetAPI = function() return nil end,
    addonName = "MSUF_Suite_Skin", DB = {}, ColorOrder = { { "accent", "ACCENT" } }, L = { ACCENT = "Accent" },
    Geometry = { SetSuiteShapes = function() return false end },
    SourceText = function(key) return key == "ACCENT" and "Accent" or key end,
    Theme = {
        GetColorTable = function() return skinColor end,
        SetColor = function(_, r, g, blue, alpha) skinColor = { r, g, blue, alpha }; return true end,
    },
}
local skinColorContext = { key = "opt_colors", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
current = skinColorContext
Suite.Options.BuildColorsCategory(skinColorContext, W.PageBuilder(skinColorContext))
-- Suite skin exposes live RGBA color pickers synced directly with MapkoSkin.Theme.
local skinAccent
for _, widget in ipairs(skinColorContext.widgets) do
    if widget.meta and widget.meta.settingKey == "msufsuite.skin.accent" then skinAccent = widget; break end
end
assert(skinAccent, "MSUF Colors did not expose live Suite skin color pickers")
local sr, sg, sb, sa = skinAccent.get()
assert(sr == 0.4 and sg == 0.5 and sb == 0.6 and sa == 0.7, "Suite skin swatch did not read live Theme color")
skinAccent.set(0.2, 0.3, 0.8, 0.9)
assert(skinColor[1] == 0.2 and skinColor[2] == 0.3 and skinColor[3] == 0.8 and skinColor[4] == 0.9,
    "Suite skin swatch did not sync live to MapkoSkin.Theme")
MapkoSkin = nil
-- The primary Skinning page owns native MSUF controls and a fixed preview;
-- it must not mount the old second navigation rail or require its options addon.
-- Core/Client.lua loads before Core/Defaults.lua in the skin's TOC.
local skin = { GetAPI = function() return nil end, addonName = "MSUF_Suite_Skin", Client = { isMainline = true, isForever = false },
    L = setmetatable({}, { __index = function(_, key) return key end }), SourceText = function(key) return key end }
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Defaults.lua"))("MSUF_Suite_Skin", skin)
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/DefaultsLooks.lua"))("MSUF_Suite_Skin", skin)
assert(skin.Defaults.theme.look == "cleanModern" and skin.Defaults.theme.preset == "cleanModern")
skin.DB = skin.CopyValue(skin.Defaults)
-- Use the skin's real window radii and shape revisions for the menu and its previews.
skin.path = "Interface\\AddOns\\MSUF_Suite_Skin\\"
assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/Geometry.lua"))("MSUF_Suite_Skin", skin)
skin.Geometry.ConfigureShape = function() end
local previewSurfaces = {}
skin.Surface = { Attach = function(frame, spec) previewSurfaces[#previewSurfaces + 1] = spec.role; return frame end }
skin.Surface.SkinOwnedButton = skin.Surface.Attach
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Theme.lua"))("MSUF_Suite_Skin", skin)
local ScrollTheme = skin.Theme
skin.Theme = {
    StyleProfile = ScrollTheme.StyleProfile,
    IsAllSolidSurfaces = ScrollTheme.IsAllSolidSurfaces,
    GetWindowAnimationMode = ScrollTheme.GetWindowAnimationMode,
    GetScrollBehavior = ScrollTheme.GetScrollBehavior,
    SetScrollBehavior = ScrollTheme.SetScrollBehavior,
    GetColor = function(key) return unpack(skin.DB.theme.colors[key]) end,
    GetColorTable = function(key) return skin.DB.theme.colors[key] end,
    ApplyLook = function(key) skin.DB.theme.look = key; return true end,
    SetAppearance = function(key, value) skin.DB.theme[key] = value; skin.DB.theme.look = "custom"; return true end,
    SetGeometry = function(key, value) skin.DB.geometry[key] = value; return true end,
    SetColor = function(key, r, g, b, a) skin.DB.theme.colors[key] = { r, g, b, a }; return true end,
}
skin.Adapters = {
    GetStatus = function(key) return skin.DB.skins[key] == false and "disabled" or "applied" end,
    SetBlizzardWindowsEnabled = function(value) skin.DB.blizzardWindowsEnabled = value; return true end,
    SetMasterEnabled = function(value) skin.DB.enabled = value; return true end,
    SetEnabled = function(key, value) skin.DB.skins[key] = value; return true end,
    GetDefinitions = function() return { "settings" }, { settings = { labelKey = "SETTINGS" } } end,
    Refresh = function() return true end,
}
skin.GenericWindows = {
    GetCategories = function() return { { id = "character" } } end,
    SetCategoryEnabled = function(key, value) skin.DB.skinCategories[key] = value; return true end,
}
skin.Typography = {
    GetSelectionValues = function() return { "friz" } end,
    GetSelectionLabel = function(key) return key end,
    GetSelection = function() return skin.DB.typography.face end,
    GetSelectionPath = function() return "Fonts\\FRIZQT__.TTF" end,
    SetEnabled = function(value) skin.DB.typography.enabled = value; return true end,
    SetSelection = function(value) skin.DB.typography.face = value; return true end,
    SetApplyChat = function(value) skin.DB.typography.applyChat = value; return true end,
    SetIncludeSpecial = function(value) skin.DB.typography.includeSpecial = value; return true end,
    SetCustomPath = function(value) skin.DB.typography.customPath = value; return true end,
    GetStatus = function() return {} end,
}
skin.WindowActionSkin = { SetOption = function(key, value) skin.DB.icons.windowActions[key] = value; return true end }
skin.MicroMenuSkin = {
    SetOption = function(key, value) skin.DB.icons.microMenu[key] = value; return true end,
    ApplyPreset = function(value)
        local preset = skin.MicroMenuPresetValues[value]
        if not preset then return false end
        for key, item in pairs(preset) do skin.DB.icons.microMenu[key] = item end
        skin.DB.icons.microMenu.preset = value
        return true
    end,
    SetPositionPreset = function(value) skin.DB.icons.microMenu.positionPreset = value; return true end,
    BUTTON_NAMES = { "CharacterMicroButton", "MainMenuMicroButton" },
}
-- The Micro Bar sample is laid out with the owned bar's own code.
Enum.GameRule = Enum.GameRule or { MicrobarScale = 1 }
assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", skin)
assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/OwnedMicroBarLayout.lua"))("MSUF_Suite_Skin", skin)
skin.CharacterDetails = {
    SetView = function(value) skin.DB.characterDetails.view = value; return true end,
    SetOption = function(key, value) skin.DB.characterDetails[key] = value; return true end,
}
skin.CharacterStats = { SetOption = function(key, value) skin.DB.characterStats[key] = value; return true end }
skin.IsCombatLocked = function() return false end
skin.Registry = { NotifyListeners = function() end, QueueRefresh = function() end,
    AddListener = function() end, RemoveListener = function() end }
skin.Database = {
    CreateFactoryProfile = function() return skin.CopyValue(skin.Defaults) end,
    GetProfileNames = function() return { "Default" } end,
    GetActiveProfileName = function() return "Default" end,
    CreateProfile = function(name) return true, name end,
    SetActiveProfile = function() return true end,
    DeleteProfile = function() return true end,
}
do
    -- This fixed-profile fixture uses the real Skin epoch provider; profile
    -- replacement and ABA behavior are exercised by longterm_skin_colors.lua.
    local provider = { Database = {} }
    assert(loadfile(root .. "/MSUF_Suite_Skin/Core/DatabaseProfiles.lua"))("MSUF_Suite_Skin", provider)
    skin.Database.GetHistoryEpoch = provider.Database.GetHistoryEpoch
end
skin.ProfileIO = {
    maxEncodedBytes = 1024 * 1024,
    ExportProfile = function() return "MSKIN1:profile" end,
    ExportAll = function() return "MSKIN1:all" end,
    ImportProfile = function() return true end,
    ImportAll = function() return true end,
}
MapkoSkin = skin
-- This harness cannot load the meter runtime; a failed module owns nothing.
-- Skinning is checked with the meter running as in the client.
local meterLoadError = S.states.damageMeter.error
S.states.damageMeter.error = nil
local skinContext = { key = "suite_skin", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
    entry = { sections = {} } }
current = skinContext
M.pages.suite_skin.build(skinContext)
for _, fn in ipairs(skinContext.refreshers) do fn() end
-- Skinning's look column builds its rows when it first shows: its Windows and menus and Buttons and switches Shape
-- rows are the controls of shapes.windowsShape and shapes.controlsShape.
do
    local looks = optionsNS.EditorRegistry.Module("skinning").nav.ui.skinLooks
    looks.frame.clip:SetWidth(700)
    looks.frame.scripts.OnShow()
end
for _, widget in ipairs(skinContext.widgets) do
    assert(widget.rowKind ~= "color", "Skinning still renders an inline color box")
end
do
    local mod = optionsNS.EditorRegistry.Module("skinning")
    local registry, store, ui = mod.registry, optionsNS.SkinningStore, mod.nav.ui
    assert(ui and ui.ctx == skinContext and ui.skinPreview == skinContext.skinPreview
        and ui.elementPanel and ui.inspector, "Skinning did not open its shared editor and preview")
    local painted = {}
    for _, role in ipairs(previewSurfaces) do painted[role] = true end
    for _, role in ipairs({ "shell", "panel", "card", "button", "buttonPrimary", "input", "popup" }) do
        assert(painted[role], "Skinning preview lost engine surface " .. role)
    end
    assert(table.concat(registry.Scopes(), ",") == "style,windows,addons", "Skinning tabs changed")
    assert(S.Config("damageMeter").enabled and S.OwnsBlizzardSurface("damageMeter"),
        "the enabled Suite meter did not own Blizzard's damage meter")
    local function Reveal(path)
        local key = "skin:" .. path
        assert(mod.nav.Reveal(key, { quiet = true }), "Skinning could not reveal " .. path)
        local part = registry.PartOf(key)
        assert(select(2, mod.nav.Current()) == part.key, "Skinning showed the wrong part for " .. path)
        return assert(store.Row(key), "missing Skinning control " .. path)
    end
    local search = {}
    local createFrame = CreateFrame
    CreateFrame = function() error("cold Skinning search created widgets") end
    local rows = optionsNS.SkinSearchRows()
    CreateFrame = createFrame
    local count = 0
    for _, row in ipairs(rows) do
        if row.pageKey == "suite_skin" then
            if row.settingKey then search[row.settingKey] = row; count = count + 1 end
            if row.controlId then search[row.controlId] = row end
        end
    end
    assert(count > 90, "Skinning search indexed only " .. count .. " settings")
    for _, path in ipairs({ "theme.look", "theme.preset", "theme.materialDepth", "icons.windowActions.style",
        "icons.windowActions.closeStyle", "icons.microMenu.layoutMode", "icons.microMenu.loadHideMounted",
        "icons.microMenu.loadShowWhenInjured", "enabled" }) do
        assert(search["msufsuite.skin." .. path], "Skinning search missed " .. path)
        if path ~= "enabled" then Reveal(path) end
    end
    for _, path in ipairs({ "theme.shellOpacity", "theme.panelOpacity", "theme.controlOpacity", "theme.borderOpacity" }) do
        assert(search["msufsuite.skin." .. path] and registry.Setting("skin:" .. path), "missing opacity control " .. path)
    end
    for _, path in ipairs({ "hud.objectiveTrackerStyle", "skins.objectiveTracker" }) do
        assert(not search["msufsuite.skin." .. path], "Skinning search offered a retired control " .. path)
    end
    for _, path in ipairs({ "icons.microMenu.layoutX", "icons.microMenu.layoutY" }) do
        local key = "skin:" .. path
        local record = registry.Setting(key)
        assert(search["msufsuite.skin." .. path] and record.editMode and not registry.RowId(record, key),
            "Micro Bar position must remain searchable without duplicating the Edit Mode mover")
    end
    local micro = skin.DB.icons.microMenu
    local firstScale = micro.scale
    Reveal("icons.microMenu.loadHideMounted")
    Reveal("icons.microMenu.layoutMode")
    assert(micro.scale == firstScale, "opening a Micro Bar setting changed its scale")
    assert(mod.nav.Reveal("skin:icons.microMenu.preset", { quiet = true }), "Micro Bar presets are not reachable")
    local function Preset(id)
        local name = "menu2.suite_skin.skin.micro.preset." .. id
        assert(search[name] and registeredControls[name], "Micro Bar preset is missing from search or editor: " .. id)
        registeredControls[name]:GetScript("OnClick")(registeredControls[name], "LeftButton")
    end
    Preset("blizzard")
    assert(micro.layoutMode == "blizzard" and micro.iconStyle == "blizzard", "Blizzard Micro Bar preset lost its layout or icons")
    Preset("modern")
    assert(micro.layoutMode == "owned", "Suite Micro Bar preset did not restore its movable layout")
    local changes = { "skin:icons.microMenu.spacing", "skin:icons.microMenu.loadHideMounted" }
    for _, key in ipairs(changes) do
        local row = store.Row(key)
        row.set(type(row.get()) == "number" and 8 or not row.get())
        assert(store.Changed(key), "Micro Bar setting was not marked as changed: " .. key)
    end
    assert(mod.rows.Reset(changes), "Micro Bar settings could not be reset")
    for _, key in ipairs(changes) do assert(not store.Changed(key), "Micro Bar reset missed " .. key) end
    Reveal("enabled.windows").set(false)
    assert(not skin.DB.blizzardWindowsEnabled and skin.DB.enabled and optionsNS.SkinningEnabled(),
        "Blizzard windows switch disabled the standalone skin engine")
    local whole = registry.Part(mod.spec.global)
    assert(mod.rows.SetPresence(whole, "style", false) and not skin.DB.enabled and not Suite.Skin.WindowsEnabled(),
        "the master switch left skinned windows active")
    assert(mod.rows.SetPresence(whole, "style", true) and skin.DB.enabled and not skin.DB.blizzardWindowsEnabled,
        "the master switch did not restore the engine while preserving the Blizzard preference")
    Reveal("enabled.windows").set(true)
    Reveal("icons.windowActions.style").set("soft")
    Reveal("icons.windowActions.closeStyle").set("outline")
    Reveal("theme.materialDepth").set(0.7)
    Reveal("skins.settings").set(false)
    assert(skin.DB.icons.windowActions.style == "soft" and skin.DB.icons.windowActions.closeStyle == "outline"
        and skin.DB.theme.materialDepth == 0.7 and not skin.DB.skins.settings,
        "a Skinning editor setting did not reach its own nested value")
    local palette = {}
    -- Every skin color's part (windowOutline is no palette color but has a part of its own).
    for name in pairs(skin.Defaults.theme.colors) do
        local key = "skin:color." .. name
        local part = assert(registry.PartOf(key), "palette color has no editor part: " .. key)
        local ownerScope = registry.HasScope(part.applies, "style") and "style" or "windows"
        local _, _, targets = optionsNS.EditorChips.DefaultColors(mod, part, ownerScope)
        for _, target in ipairs(targets and targets() or {}) do palette[target.settingKey] = target end
    end
    for key in pairs(skin.Defaults.theme.colors) do
        assert(palette["msufsuite.skin.color." .. key], "Skinning editor omitted color " .. key)
    end
    palette["msufsuite.skin.color.microIconHover"].set(0.1, 0.2, 0.3, 0.4)
    assert(skin.DB.theme.colors.microIconHover[1] == 0.1 and skin.DB.theme.colors.microIconHover[4] == 0.4,
        "the Micro Bar color did not reach the engine")
    local fullColors = { key = "opt_colors", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
    current = fullColors
    Suite.Options.BuildColorsCategory(fullColors, W.PageBuilder(fullColors))
    for _, widget in ipairs(fullColors.widgets) do
        assert(not (widget.meta and palette[widget.meta.settingKey]), "MSUF Colors duplicates a Skinning editor color")
    end
    S.states.damageMeter.error = nil
    assert(not mod.adapter.HostAvailable("skin:skins.damageMeter"), "Skinning offers the Suite-owned meter")
    S.Config("damageMeter").enabled = false
    assert(not S.OwnsBlizzardSurface("damageMeter") and mod.adapter.HostAvailable("skin:skins.damageMeter"),
        "Skinning did not release its Blizzard meter settings")
    current = skinContext
    Reveal("skins.damageMeter")
    S.Config("damageMeter").enabled = true
    assert(not mod.adapter.HostAvailable("skin:skins.damageMeter"), "Skinning retained the Suite-owned meter")
end
S.states.damageMeter.error = meterLoadError
current = skinContext
MapkoSkin = nil
-- The label editor exists only for a slot whose source is the micro menu.
do
    local ctx, config = contexts.suite_dataTexts, S.Config("dataTexts")
    local oldCurrent = current
    current = ctx
    for slot = 1, 6 do
        local key = "bar1Slot" .. slot
        local saved = config[key]
        config[key] = Suite.DataTextSourceIndex.microMenu
        ctx.entry._msuf2ResolveMissingSection("suite_dataTexts_bar1_slot" .. slot)
        for _, refresh in ipairs(ctx.refreshers) do refresh() end
        config[key] = saved
    end
    current = oldCurrent
end

local covered = {}
for key in pairs(contexts.suite_nameplates.nameplateTypography or {}) do covered[key] = true end
local statusOffsets = {}
for _, section in ipairs(optionsNS.NameplateSections) do
    for key, offset in pairs(section.statusOffsets or {}) do
        if offset.element and offset.sample then statusOffsets[key] = true end
    end
end
for _, ctx in pairs(contexts) do
    for _, widget in ipairs(ctx.widgets) do
        local meta = widget.meta
        local path = meta and meta.settingKey
        if path then covered[path] = true end
    end
end
for _, page in ipairs({ "opt_bars", "opt_castbar" }) do
    local ctx = { key = page, width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
        SetContentHeight = function() end, entry = { sections = {} } }
    current = ctx
    M.pages[page].build(ctx)
    for _, widget in ipairs(ctx.widgets) do
        local meta = rawget(widget, "meta")
        if meta and meta.settingKey then covered[meta.settingKey] = true end
    end
    for _, shortcut in ipairs(ctx.colorShortcuts or {}) do
        for _, target in ipairs(shortcut.options.getTargets()) do
            covered[target.sourceSettingKey or target.settingKey] = true
        end
    end
end
for key in pairs(shortcutColors) do covered[key] = true end
for key in pairs(globalColors) do covered[key] = true end
for _, widget in pairs(registeredControls) do
    local meta = widget.registeredMeta
    if meta and meta.settingKey then covered[meta.settingKey] = true end
end
covered._nameplatePreviewPositions = {}
for _, widget in pairs(registeredControls) do
    if widget.previewUI and widget.keyX and widget.keyY then
        covered._nameplatePreviewPositions[widget.keyX] = true
        covered._nameplatePreviewPositions[widget.keyY] = true
    end
end
-- Lazy editors register a setting through their canonical search row before its
-- part opens. Keep these separate from built widgets to catch stray sliders.
local coldSettings = {}
for _, row in ipairs(optionsNS.SearchRows()) do
    if row.kind ~= "section" and row.pageKey and row.sectionId and row.label and row.settingKey then
        coldSettings[row.settingKey] = row
    end
end
local function RegistryControl(id, key)
    local editors = optionsNS.EditorRegistry.Modules()
    local mod = editors[id]
    local ownerKey = key
    if optionsNS.ChatEditor.Split(id .. ":" .. key) then
        mod, ownerKey = editors.chat, id .. ":" .. key
    end
    -- A module without its own page whose setting a homes page holds as "module:key" (Blizzard's cooldown bars).
    for _, other in pairs(mod and {} or editors) do
        if other.registry.Setting(id .. ":" .. key) then mod, ownerKey = other, id .. ":" .. key end
    end
    if not mod then return end
    local record = mod.registry.Setting(ownerKey)
    if record then
        local part, group = mod.registry.PartOf(ownerKey)
        return part and group and mod.registry.SectionId(part, group)
    end

end
local checked = 0
do
local data, prior = S.Config("dataTexts"), {}
-- Personal-style rows are materialized only for bars which use their own style.
for _, bar in ipairs(optionsNS.DataTextsRegistry.Bars()) do
    local flag = "bar" .. bar .. "StyleOverride"
    prior[#prior + 1] = { key = flag, value = data[flag] }
    data[flag] = true
end
optionsNS.DataTextsRegistry.Sync()
for _, id in ipairs(Suite.SuiteOrder) do
    local absent = not optionsNS.Available(id)
    for key, rule in pairs(Suite.SuiteCatalog[id].rules) do
        local template = key:gsub("^bar%d+", "bar1"):gsub("^w%d+", "w1")
        if id == "cooldownManager" and rule.suffix then template = "c1_" .. rule.suffix end
        local availableRule = Suite.SuiteCatalog[id].controlAvailable
        local retiredBorder = id == "nameplates" and optionsNS.NameplateBarTextures.LegacyRule(key)
        -- The Bars scope holds a note and a button; its settings are controls of the Nameplates page.
        local barsTarget = id == "nameplates" and optionsNS.NameplateBarTextures.Target(key)
        local onPage = barsTarget and barsTarget.page == "opt_bars" and optionsNS.NameplatesRegistry.PartOf(key)
        local clientRequirement = rule.requires and optionsNS.Requires[rule.requires]
        local retired = id == "nameplates" and optionsNS.NameplatesRegistry.Dropped(key)
        if not absent and not retired and not rule.hidden and not rule.previewOnly and not retiredBorder
            and (not clientRequirement or clientRequirement()) and (not availableRule or availableRule(rule, S.Config(id))) then
            if id == "nameplates" and optionsNS.NameplatesStatus.IsOffset(key) then
                local legacyPairBase = key == "enemyTargetOffsetX" or key == "enemyTargetOffsetY"
                local previewRoute = optionsNS.NameplateSearchTarget(rule)
                local record = optionsNS.NameplatesRegistry.Setting(key)
                local lazyPreview = previewRoute and (previewRoute:match("^suite_nameplates_preview_")
                    or record and optionsNS.NameplatesRegistry.PreviewEdited(record))
                assert(legacyPairBase or covered._nameplatePreviewPositions[key] or statusOffsets[key] or lazyPreview,
                    "nameplate position has no preview handle or status route: " .. key)
                assert(not covered["msufsuite.nameplates." .. key],
                    "nameplate X/Y slider survived outside the preview: " .. key)
            else
                local identity = "msufsuite." .. id .. "."
                assert(covered[identity .. template] or coldSettings[identity .. key] or coldSettings[identity .. template]
                    or onPage or RegistryControl(id, key), "no menu control for " .. id .. "." .. key)
            end
            checked = checked + 1
        end
    end
end
for _, flag in ipairs(prior) do data[flag.key] = flag.value end
optionsNS.DataTextsRegistry.Sync()
end
assert(checked > 500 and not covered["msufsuite.actionbars.bar2Size"], "coverage check is vacuous")
-- Options that cannot apply on this client are hidden there: the gamepad
-- bar rule outside Forever, the assisted-combat recommendation on Forever
-- (no assisted combat there); the recommendation look needs a Suite style.
do
    local abRules = Suite.SuiteCatalog.actionbars.rules
    local forever = flavor == "Forever"
    assert((abRules.bar1HideGamepad.hidden == true) == not forever, "the gamepad bar rule shows on the wrong client")
    for _, key in ipairs({ "assistStyle", "assistColor", "assistAlpha", "assistExpansion", "assistX", "assistY" }) do
        assert((abRules[key].hidden == true) == forever, "the recommendation option shows on the wrong client: " .. key)
    end
    assert(abRules.assistColor.requiresChoice and abRules.assistColor.requiresChoice.key == "assistStyle"
        and not abRules.assistColor.requiresChoice.values[1], "the recommendation color ignores the Blizzard style")
end
-- Settings that only act below a parent switch or choice are gated by it,
-- and the stance and pet bars hide the macro name settings they cannot use.
do
    local ab, dm = Suite.SuiteCatalog.actionbars.rules, Suite.SuiteCatalog.damageMeter.rules
    for _, suffix in ipairs({ "BackgroundPaddingX", "BackgroundPaddingY", "BackgroundX", "BackgroundY", "BackgroundBorder" }) do
        assert(ab["bar1" .. suffix].enableKey == "bar1Background", "bar background setting without its switch: " .. suffix)
    end
    for _, key in ipairs({ "bar1LeftEndcapSize", "bar1LeftEndcapX", "bar3RightEndcapY" }) do
        local choice = ab[key].requiresChoice
        assert(choice and choice.key == key:gsub("Size$", ""):gsub("[XY]$", "") and not choice.values[1],
            "endcap setting without its shape: " .. key)
    end
    assert(ab.pageArrowSide.enableKey == "pageArrows", "the page arrow side ignores the page arrows switch")
    assert(ab.bar11MacroPoint.hidden and ab.bar12MacroX.hidden and ab.bar12MacroY.hidden and not ab.bar1MacroPoint.hidden,
        "stance or pet bars offer macro name anchors")
    for _, key in ipairs({ "timerDecimals", "timerDesaturate", "timerTextColor", "timerBackground", "timerBackgroundAlpha",
        "timerBorderSize", "timerBorderColor" }) do
        assert(dm[key].enableKey == "timer", "floating timer setting without its switch: " .. key)
    end
    local choice = dm.rowBorderIcon.requiresChoice
    assert(choice and choice.key == "rowBorderMode" and not choice.values[1], "the icon joins a row border that is off")
    -- The separate icon border draws with the row border thickness and
    -- color, so both stay editable while Row border is None.
    for _, key in ipairs({ "rowBorderSize", "rowBorderColor" }) do
        assert(not dm[key].requiresChoice and not dm[key].enableKey,
            "the icon border look is locked behind the row border: " .. key)
    end
end
assert(not covered["msufsuite.minimap.buttonTrackingX"]
    and not covered["msufsuite.minimap.infoClockY"]
    and not covered["msufsuite.minimap.styleX"],
    "minimap preview position values leaked back into the accordion")

-- Per-bar controls follow the selected bar.
local function Find(ctx, predicate)
    for _, widget in ipairs(ctx.widgets) do if predicate(widget) then return widget end end
end
local bars = contexts.suite_actionbars
current = bars
do
    local modules = optionsNS.EditorRegistry.Modules()
    local ab, meter = modules.actionbars, modules.damageMeter
    local barsDB, meterDB = S.Config("actionbars"), S.Config("damageMeter")
    local function Scope(mod, scope)
        mod.adapter.SetScope(scope)
        assert(optionsNS.EditorRegistry.Scope(mod) == scope, "the selector did not open " .. scope)
    end
    local function Reveal(mod, key)
        assert(mod.nav.Reveal(key, { quiet = true }), key .. " has no editor target")
        local part = assert(mod.registry.PartOf(key), key .. " has no owning part")
        assert(select(2, mod.nav.Current()) == part.key, key .. " opened a different part")
    end
    local function Row(mod, key)
        Reveal(mod, key)
        local rule = assert(mod.rows.Rule(key), "missing rule " .. key)
        return assert(optionsNS.RuleRow(mod.page, mod.id, rule, nil, mod.registry.SectionId(mod.registry.PartOf(key))), key)
    end
    local function Color(mod, key)
        Reveal(mod, key)
        local captured, open = nil, W.OpenContextColors
        W.OpenContextColors = function(_, _, targets)
            for _, target in ipairs(targets) do
                if target.settingKey == "msufsuite." .. mod.id .. "." .. key then captured = target end
            end
        end
        local chip = assert(mod.nav.ui.inspector.chips.colors)
        chip:GetScript("OnClick")(chip, "LeftButton")
        W.OpenContextColors = open
        return assert(captured, "missing editor color " .. key)
    end
    local function WithoutWrite(config, action)
        local before, writes = {}, historyWrites
        for key, value in pairs(config) do before[key] = value end
        action()
        for key, value in pairs(before) do assert(config[key] == value, "search changed " .. key) end
        for key in pairs(config) do assert(before[key] ~= nil, "search added " .. key) end
        assert(historyWrites == writes, "search created history")
    end
    -- Stable quick-switch actions open each bar's switch and preserve its last visibility mode.
    barsDB.enabled = true
    for _, pair in ipairs({ { 2, 2 }, { 3, 4 }, { 6, 4 } }) do
        local index, mode = unpack(pair)
        local scope = "bar" .. index
        local key = scope .. "Visibility"
        barsDB[key] = mode
        local meta = optionsNS.Meta(ab.page, ab.id, "quick." .. scope, "action", "suite_actionbars_actionbars_module")
        assert(meta.classification == "action" and not meta.settingKey and ab.adapter.TargetKey(meta) == key)
        WithoutWrite(barsDB, function() Reveal(ab, key) end)
        local part = assert(ab.registry.Part("actionBar"))
        assert(ab.adapter.SetPresence(part, scope, false) and ab.adapter.BarOff(index))
        assert(barsDB[key] == 6 and barsDB[scope .. "ResumeVisibility"] == mode)
        assert(ab.adapter.SetPresence(part, scope, true) and barsDB[key] == mode)
    end
    Scope(ab, "bar12")
    local previous = barsDB.bar12BackgroundColor
    local color = Color(ab, "bar12BackgroundColor")
    color.set(0x12/255, 0x34/255, 0x56/255)
    assert(barsDB.bar12BackgroundColor == "123456", "the bar color wrote another bar")
    barsDB.bar12BackgroundColor = previous
    local size = Row(ab, "bar12Size")
    assert(size.get() == barsDB.bar12Size and optionsNS.RuleEnabled(ab.id, ab.rows.Rule("bar12Size")))
    size.set(44)
    assert(barsDB.bar12Size == 44 and barsDB.bar1Size ~= 44, "the bar size wrote another bar")
    assert(not ab.registry.PartOf("bar12Macro"), "the pet bar offers a macro setting")
    WithoutWrite(barsDB, function() Reveal(ab, "bar1Macro") end)
    assert(optionsNS.EditorRegistry.Scope(ab) == "bar1" and optionsNS.RuleEnabled(ab.id, ab.rows.Rule("bar1Macro")))
    local before, template = barsDB.bar2Size, barsDB.bar1Size
    WithoutWrite(barsDB, function() Reveal(ab, "bar2Size") end)
    assert(optionsNS.EditorRegistry.Scope(ab) == "bar2", "search reset the requested bar")
    Row(ab, "bar2Size").set(before + 1)
    assert(barsDB.bar2Size == before + 1 and barsDB.bar1Size == template, "bar 2 search wrote the template")
    barsDB.bar2Size = before
    Scope(ab, "bar1")

    current = contexts.suite_damageMeter
    local window, priorCount = optionsNS.DamageMeterWindow, meterDB.windowCount
    meterDB.windowCount = 3
    Scope(meter, "w3")
    WithoutWrite(meterDB, function() Reveal(meter, "w3Type") end)
    assert(window.Selected() == 3 and Row(meter, "w3Type").get() == meterDB.w3Type)
    meterDB.windowCount = 1
    assert(window.Selected() == 1 and not window.Select(3) and window.Selected() == 1,
        "a removed window remained selectable")
    Scope(meter, "w1")
    meterDB.windowCount = priorCount
    local function Prepare(widget, config)
        assert(type(widget._msuf2PrepareExactSearchTarget) == "function", "shared editor lacks search preparation")
        WithoutWrite(config, function() widget:_msuf2PrepareExactSearchTarget() end)
    end
    -- A homes page searches each bar's own keys, no c1_ template to map onto the selected bar: every reveal
    -- opening its own bar's tab is suite_cdm_homes_contract.lua (CheckReveals).
    if not cdmHomes then
        current = contexts.suite_cooldownManager
        local page, config = optionsNS.CDMPage, S.Config("cooldownManager")
        local function Control(key)
            return assert(Find(current, function(widget)
                return widget.meta and widget.meta.settingKey == "msufsuite.cooldownManager." .. key
            end), key)
        end
        local name, iconSize, timerWidth = Control("c1_name"), Control("c1_size"), Control("c1_barWidth")
        page.Select("ess")
        Prepare(iconSize, config)
        assert(page.selected == "ess", "cooldown search changed a compatible built-in selection")
        local oldSize, customSize = config.ess_size, config.c1_size
        iconSize.set(oldSize + 1)
        assert(config.ess_size == oldSize + 1 and config.c1_size == customSize,
            "searched cooldown control wrote the custom template instead of the selected bar")
        config.ess_size = oldSize
        Prepare(name, config)
        assert(page.SlotInfo(page.selected).custom and page.Relevant(page.selected, "name"),
            "bar name search stayed on an unrenameable built-in bar")
        local custom = page.selected
        Prepare(name, config)
        assert(page.selected == custom, "bar name search changed an already compatible custom bar")
        page.Select("ess")
        Prepare(timerWidth, config)
        assert(page.selected ~= "ess" and page.Relevant(page.selected, "barWidth"),
            "timer bar search stayed on an incompatible icon bar")
        page.Select("ess")
    end
    current = contexts.suite_damageMeter
    local dmConfig = meterDB
    do
        local tracker, data = S.Config("objectives"), S.Config("dataTexts")
        local oldAccent, oldTint = tracker.headerAccentColor, tracker.headerTint
        tracker.headerAccentColor, tracker.headerTint = "336699", ""
        optionsNS.Set("objectives", "headerAccentColor", "ff4400")
        assert(tracker.headerTint == "336699" and tracker.headerAccentColor == "ff4400", "editing the accent recolored a legacy gradient")
        tracker.headerAccentColor, tracker.headerTint = oldAccent, oldTint
        local function Pad(mod, key)
            current = contexts[mod.page]
            Reveal(mod, key)
            local panel = mod.allSettings.Current(mod.nav.ui)
            local widgets = assert(panel and panel.rowByKey[key], "no pad for " .. key).widgets
            assert(#widgets == 6 and widgets[1].scripts.OnClick and widgets[6].scripts.OnClick)
            return widgets
        end
        local saved, previous = Suite.CopyValue(dmConfig), Suite.CopyValue(data)
        data.backgroundEnabled, data.backgroundOpacity, data.backgroundGradient = true, 76, true
        data.surfaceGradient, data.surfaceDirection, data.customColors = 43, 8, true
        data.backgroundFadeColor, data.accentColor, data.accentClassColor = "bb1177", "bbcc77", false
        local source = Pad(modules.dataTexts, "surfaceDirection")
        assert(source[1].points[1][5] > 0 and source[4].points[1][5] < 0, "direction buttons point at the wrong edges")
        local host, fill = CreateFrame("Frame"), Widget("Texture")
        function fill:SetGradient(axis, a, b) self.axis, self.a, self.b = axis, a, b end
        local style = Suite.DataTextEffectiveStyle(data)
        style.backgroundColor, style.backgroundFadeColor, style.surfaceGradient = "000000", "ff0000", 100
        Suite.PaintDataTextGradient(host, fill, style, nil, true)
        assert(fill.axis == "VERTICAL" and fill.a[1] == 1 and fill.b[1] == 0 and fill.a[4] == .76 and not fill.surfaceEdges)
        style.surfaceDirection, style.surfaceGradient = 3, 35
        Suite.PaintDataTextGradient(host, fill, style, nil, true)
        assert(fill.surfaceBits == 3 and fill.surfaceEdges[1]:IsShown() and fill.surfaceEdges[2]:IsShown())
        style.surfaceDirection = 2
        Suite.PaintDataTextGradient(host, fill, style, nil, true)
        assert(fill.axis == "HORIZONTAL" and fill.b[1] == .35 and not fill.surfaceEdges[1]:IsShown())
        source[4].scripts.OnClick()
        assert(data.surfaceDirection == 8, "pad cleared the last active direction")
        source[1].scripts.OnClick()
        assert(data.surfaceDirection == 12, "second edge did not join the existing one")
        source[5].scripts.OnClick()
        local dest = Pad(meter, "headerDirection")
        local writes = historyWrites
        dest[6].scripts.OnClick()
        assert(dmConfig.headerGradient == 43 and dmConfig.headerDirection == 12 and dmConfig.headerAlpha == 76)
        assert(dmConfig.headerTint == "bb1177" and dmConfig.headerAccentColor == "bbcc77")
        assert(historyWrites == writes + 1 and dmConfig.gradientStrength == saved.gradientStrength, "paste disturbed the bar style or undo")
        dest[5].scripts.OnClick()
        -- The host rebuilds this page when a bar starts using its own style.
        data.bar1StyleOverride, data.bar1BackgroundGradient, data.surfaceDirection = true, false, 8
        optionsNS.DataTextsRegistry.Sync()
        local mod = modules.dataTexts
        mod.allSettings.Discard(mod.nav.ui)
        local own = Pad(mod, "bar1SurfaceDirection")
        own[6].scripts.OnClick()
        assert(data.bar1SurfaceDirection == 12 and data.bar1SurfaceGradient == 43 and data.bar1BackgroundGradient
            and data.bar1BackgroundFadeColor == "bb1177" and data.surfaceDirection == 8, "paste escaped the selected bar")
        current = contexts.suite_damageMeter
        for key, value in pairs(saved) do dmConfig[key] = value end
        for key, value in pairs(previous) do data[key] = value end
        optionsNS.DataTextsRegistry.Sync()
        M.RequestRefresh()
    end
    local meterLook = Row(meter, "look")
    local meterBorder = Color(meter, "borderColor")
    assert(dmConfig.look == 5 and dmConfig.borderColor == "333333", "the Clean Modern factory look is missing")
    meterLook.set(2)
    assert(dmConfig.look == 2 and dmConfig.bgColor == "151719" and dmConfig.borderColor == "575b58")
    meterLook.set(3)
    assert(dmConfig.look == 3 and dmConfig.bgColor == "14181b" and dmConfig.borderColor == "9f8960")
    meterBorder.set(0x12/255, 0x34/255, 0x56/255)
    assert(dmConfig.look == 4 and dmConfig.borderColor == "123456", "editing the color did not mark the look Custom")
    meterLook.set(1)
    assert(dmConfig.look == 1 and dmConfig.borderColor == "41627a", "the Midnight palette was not restored")
    for _, key in ipairs({ "combatTime", "headerTimer", "timer", "timerSize", "rendering", "showRealm",
        "shadowOpacity", "nameEllipsis", "gradientEnabled", "gradientStrength" }) do Reveal(meter, key) end
    local function Enabled(key) return optionsNS.RuleEnabled(meter.id, meter.rows.Rule(key)) end
    local gradientSwitch = Row(meter, "gradientEnabled")
    local gradientColor = Color(meter, "gradientColor")
    Reveal(meter, "gradientDirRight")
    local gradientButtons = {}
    for _, key in ipairs({ "gradientDirLeft", "gradientDirRight", "gradientDirUp", "gradientDirDown" }) do
        gradientButtons[key] = registeredControls["menu2.suite_damageMeter.damageMeter." .. key]
        assert(gradientButtons[key] and gradientButtons[key].scripts.OnClick, "missing gradient direction " .. key)
    end
    assert(gradientSwitch and gradientColor and dmConfig.gradientEnabled==false
        and dmConfig.gradientDirRight==true,"gradient controls or defaults missing")
    assert(dmConfig.showRealm==false,"server-name toggle must default to hidden")
    dmConfig.enabled = true
    M.RequestRefresh()
    assert(not Enabled("gradientStrength")
        and not gradientButtons.gradientDirRight.enabled,"disabled gradient still editable")
    gradientSwitch.set(true)
    assert(Enabled("gradientStrength") and gradientColor
        and gradientButtons.gradientDirRight.enabled and gradientButtons.gradientDirRight.active,
        "enabled gradient did not activate strength, color and D-pad")
    gradientButtons.gradientDirRight.scripts.OnClick()
    assert(dmConfig.gradientDirRight,"D-pad removed its last active direction")
    gradientButtons.gradientDirLeft.scripts.OnClick()
    assert(dmConfig.gradientDirLeft and dmConfig.gradientDirRight,"D-pad did not support multiple directions")
    gradientButtons.gradientDirRight.scripts.OnClick()
    assert(dmConfig.gradientDirLeft and not dmConfig.gradientDirRight,"D-pad failed to turn off one of several directions")
    gradientSwitch.set(false)
    assert(not gradientButtons.gradientDirLeft.enabled and dmConfig.gradientDirLeft,
        "disabling the gradient lost the chosen direction")
    dmConfig.combatTime = false
    M.RequestRefresh()
    local headerPart, floatingPart = meter.registry.Part("headerTimer"), meter.registry.Part("floatingTimer")
    assert(not meter.adapter.Presence(headerPart) and not meter.adapter.Presence(floatingPart) and not Enabled("timerSize"),
        "the timers report active with combat time switched off")
    assert(meter.rows.SetPresence(floatingPart, "all", true) and dmConfig.combatTime and dmConfig.timer,
        "enabling the floating timer did not turn on its master switch")
    assert(meter.adapter.Presence(floatingPart) and Enabled("timerSize"), "enabling the timer left its size locked")
    assert(meter.rows.SetPresence(floatingPart, "all", false) and not dmConfig.timer)
    dmConfig.combatTime = true
    dmConfig.rendering = 3
    dmConfig.nameMaxChars = 0
    M.RequestRefresh()
    assert(Enabled("headerTimer") and Enabled("timer") and not Enabled("shadowOpacity") and not Enabled("nameEllipsis"),
        "Slug shadow or name shortening dependencies are wrong")
    dmConfig.rendering = 1
    dmConfig.outline = 1
    dmConfig.nameMaxChars = 8
    M.RequestRefresh()
    assert(Enabled("shadowOpacity") and Enabled("nameEllipsis"), "text controls did not re-enable")

end
-- The Minimap page runs on the editor shell: its enable gating, look tiles, preview
-- fonts, handles, drag, arrow keys, drawer and layers are checked by
-- suite_minimap_sections_contract, suite_minimap_basics_view_contract and
-- suite_minimap_preview_handles/preview_layers_contract.
do
    -- Open Bags on a client with combined bags for these preset writes.
    local previous = C_CVar.GetCVar
    C_CVar.GetCVar = function(key) return key == "combinedBags" and "1" or previous(key) end
    for _, series in ipairs({
        { "actionbars", { 2, "borderColor", "575b58" }, { 1, "borderColor", "41627a" } },
        { "bags", { 2, "backgroundColor", "151719" }, { 3, "accentColor", "9f8960" } },
    }) do
        local id = series[1]
        local mod = optionsNS.EditorRegistry.Module(id)
        current = contexts[mod.page]
        if not mod.nav.ui then M.pages[mod.page].build(current) end
        assert(mod.nav.Reveal("look", { quiet = true }), id .. " has no look selector")
        local row = optionsNS.RuleRow(mod.page, id, mod.rows.Rule("look"))
        for step = 2, #series do
            local choice = series[step]
            row.set(choice[1])
            local config = S.Config(id)
            assert(config.look == choice[1] and config[choice[2]] == choice[3],
                id .. " did not apply the selected palette")
        end
    end
    C_CVar.GetCVar = previous
end
GameTooltip = neutralTooltip
GetZoneText = function() return "" end
for _, id in ipairs({ "minimap", "actionbars", "damageMeter", "bags", "dataTexts", "xpBar", "skyriding", "chat" }) do
    S.Config(id).enabled = true
end
-- History uses the Core provider's canonical settings/layout/skin payload;
-- other profiles and runtime logs are neither copied nor rolled back.
Suite.RootDB.profiles.Other = { suite = { schema = 1, modules = {} } }
Suite.RootDB.suiteChat = { lines = { "kept" } }
local beforeStyle = historyProvider.capture()
assert(beforeStyle.root == nil and beforeStyle.profiles == nil and beforeStyle.suiteChat == nil
    and beforeStyle.activeProfile == Suite.RootDB.activeProfile and beforeStyle.suite,
    "Suite history copied more than the active profile")
Suite.RootDB.profiles.Other.marker = true
local clockVisible, barVisibility, meterType = S.Config("minimap").infoClock,
    S.Config("actionbars").bar1Visibility, S.Config("damageMeter").w1Type
assert(Suite.Options.ApplyForeverStyle(), "Suite Forever style did not apply")
assert(S.Config("minimap").stylePreset == 7 and S.Config("minimap").styleGlowColor == "d8b66a"
    and S.Config("actionbars").borderColor == "9f8960"
    and S.Config("damageMeter").bgColor == "14181b"
    and S.Config("bags").backgroundColor == "14181b"
    and S.Config("dataTexts").look == 3 and S.Config("xpBar").look == 3
    and S.Config("skyriding").look == 3
    and S.Config("skyriding").panelColor == "14181b",
    "Forever style missed a core module")
assert(S.Config("minimap").infoClock == clockVisible
    and S.Config("actionbars").bar1Visibility == barVisibility
    and S.Config("damageMeter").w1Type == meterType, "Forever style changed behavior or layout")
assert(historyWrites > 0 and historyProvider.restore(beforeStyle), "Suite history restore failed")
assert(S.Config("minimap").stylePreset == beforeStyle.suite.modules.minimap.stylePreset,
    "Suite history did not restore the minimap style")
assert(Suite.RootDB.profiles.Other.marker and Suite.RootDB.suiteChat.lines[1] == "kept",
    "Suite history restore touched another profile or the chat log")
Suite.RootDB.profiles.Other, Suite.RootDB.suiteChat = nil, nil
-- Runtime data never rides undo. Data that existed at the snapshot, changed
-- afterwards or was created afterwards (saved chat lines, gold ledgers, bag
-- gold, run and XP history, module state) survives a restore unchanged.
;(function()
    local root = Suite.RootDB
    root.chatHistory = { Player = { lines = { "first" } } }
    root.goldLedger = { Player = 100 }
    root.suiteBagRecent = { guid = "Player", items = { [5] = true }, order = { 5 }, dismissed = {} }
    root.suiteBagSort = { Player = { before = false, applied = true } }
    root.suiteCharacters = { ["Player-1"] = { runSummary = { history = { { historyID = 1 } } } } }
    -- Detached minimap addon buttons are Edit Mode layout and ride undo.
    local placed = { LibDBIcon10_Test = { x = 10, y = 20 } }
    Suite.DB.suite.moduleState = { runSummary = { history = { "run 1" } },
        minimap = { detachedButtons = placed } }
    local size = S.Config("minimap").size
    local snapshot = historyProvider.capture()
    local captured = snapshot.suite
    assert(snapshot.root == nil and snapshot.chatHistory == nil and snapshot.goldLedger == nil
        and snapshot.suiteBagRecent == nil and snapshot.suiteBagSort == nil
        and snapshot.suiteCharacters == nil and captured.moduleState == nil
        and captured.modules.minimap.size == size,
        "Suite history copied runtime data or missed the settings")
    root.chatHistory.Player.lines[2] = "second"
    root.goldLedger.Player = 250
    root.suiteBagRecent.items[6], root.suiteBagSort.Player.applied = true, false
    table.insert(root.suiteCharacters["Player-1"].runSummary.history, 1, { historyID = 2 })
    root.suiteBagGold, root.suiteRuns, root.suiteXP = { Player = 7 }, { { map = 1 } }, { session = 5 }
    Suite.DB.suite.moduleState.runSummary.history[2] = "run 2"
    placed.LibDBIcon10_Test.x, placed.LibDBIcon10_Other = 99, { x = 1, y = 1 }
    S.Config("minimap").size = size + 10
    assert(historyProvider.restore(snapshot) and S.Config("minimap").size == size,
        "Suite history did not restore a setting")
    assert(root.chatHistory.Player.lines[2] == "second" and root.goldLedger.Player == 250
        and root.suiteBagGold.Player == 7 and root.suiteRuns[1].map == 1 and root.suiteXP.session == 5
        and root.suiteBagRecent.items[6] and root.suiteBagSort.Player.applied == false
        and Suite.DB.suite.moduleState.runSummary.history[2] == "run 2"
        and #root.suiteCharacters["Player-1"].runSummary.history == 2,
        "Suite history restore rolled back or deleted runtime data")
    local restored = Suite.DB.suite.moduleState.minimap.detachedButtons
    assert(restored ~= placed and restored.LibDBIcon10_Test.x == 10 and restored.LibDBIcon10_Test.y == 20
        and restored.LibDBIcon10_Other == nil and snapshot.layout.minimap.detachedButtons.LibDBIcon10_Test.x == 10, "undo did not restore the detached minimap buttons")
    root.chatHistory, root.goldLedger, root.suiteBagGold, root.suiteRuns, root.suiteXP = nil, nil, nil, nil, nil
    root.suiteBagRecent, root.suiteBagSort = nil, nil
    root.suiteCharacters = nil
    Suite.DB.suite.moduleState = nil
end)()
local skinRoot = { activeProfile = "Default", profiles = { Default = { theme = { look = "dark" } } },
    optionsUI = { lastPage = "colors" } }
MapkoSkin = {
    addonName = "MSUF_Suite_Skin",
    -- A ready skin store exposes the same profile/epoch protocol as
    -- Core/DatabaseProfiles.lua; the canonical Core history provider uses it.
    ProfileIO = {},
    Database = {
        GetRoot = function() return skinRoot end,
        GetActiveProfileName = function() return skinRoot.activeProfile end,
        GetHistoryEpoch = function() return 0 end,
        SetProfile = function(name, profile) skinRoot.profiles[name] = Suite.CopyValue(profile); return true end,
        SetActiveProfile = function(name) skinRoot.activeProfile = name; return true end,
    },
    Theme = { ApplyLook = function(look) skinRoot.profiles.Default.theme.look = look; return true end },
}
local beforeSkinStyle = historyProvider.capture()
assert(Suite.Options.ApplyForeverStyle() and skinRoot.profiles.Default.theme.look == "foreverGlass",
    "Forever suite look did not style the embedded Skinning engine")
assert(historyProvider.restore(beforeSkinStyle)
    and skinRoot.profiles.Default.theme.look == "dark"
    and skinRoot.optionsUI.lastPage == "colors", "Skinning undo lost the palette or editor state")
MapkoSkin = nil
-- A Skinning preset updates enabled visual modules and follows a module
-- enabled afterwards, without changing placement or visibility.
local globalModules = { "actionbars", "minimap", "damageMeter", "bags", "dataTexts", "chat", "buffReminders", "cooldownManager" }
for _, id in ipairs(globalModules) do S.Config(id).enabled = true end
local xp = S.Config("xpBar")
xp.enabled, xp.look = false, 3
local data = S.Config("dataTexts")
data.customColors = true
data.bar1StyleOverride, data.bar1CustomColors = true, true
local cooldowns = S.Config("cooldownManager")
cooldowns.ess_borderColor, cooldowns.ess_glowColor, cooldowns.bar_barColor = "ffffff", "ffffff", "ffffff"
local savedVisibility = S.Config("actionbars").bar1Visibility
local savedPosition = S.Config("minimap").x
assert(S.ApplyGlobalLook("midnightDark"), "Dark global look was rejected")
assert(S.Config("actionbars").look == 2 and S.Config("actionbars").borderColor == "575b58"
    and S.Config("minimap").stylePreset == 9
    and S.Config("damageMeter").look == 2 and S.Config("damageMeter").bgColor == "151719"
    and S.Config("bags").look == 2 and S.Config("bags").backgroundColor == "151719"
    and S.Config("chat").look == 2 and S.Config("chat").panelColor == "151719"
    and S.Config("actionbars").bar1BackgroundColor == "151719"
    and S.Config("buffReminders").borderColor == "575b58"
    and cooldowns.cdColor == "e9e9e4" and cooldowns.ess_borderColor == "575b58"
    and cooldowns.ess_glowColor == "b9ab86" and cooldowns.bar_barColor == "b9ab86"
    and S.Config("skyriding").look == 2
    and S.Config("skyriding").panelColor == "151719"
    and data.look == 2 and not data.customColors
    and data.bar1Look == 2 and not data.bar1CustomColors,
    "Dark global look missed an enabled Suite module or retained overriding colors")
assert(not xp.enabled and xp.look == 3 and S.Config("actionbars").bar1Visibility == savedVisibility
    and S.Config("minimap").x == savedPosition,
    "Global look enabled a module or changed layout and visibility")
assert(S.Set("xpBar", "enabled", true) and xp.look == 2,
    "newly enabled XP bar did not adopt the selected global look")

assert(S.ApplyGlobalLook("cleanModern"), "Clean Modern global look was rejected")
assert(S.Config("actionbars").look == 5 and S.Config("actionbars").interactionColor == "e6ecf2"
    and S.Config("minimap").stylePreset == 11
    and S.Config("damageMeter").look == 5 and S.Config("damageMeter").bgColor == "101010"
    and S.Config("bags").look == 5 and S.Config("bags").accentColor == "e6ecf2"
    and S.Config("chat").look == 5 and S.Config("chat").accentColor == "e6ecf2"
    and S.Config("dataTexts").look == 5 and S.Config("xpBar").look == 5
    and S.Config("skyriding").look == 5
    and cooldowns.ess_glowColor == "e6ecf2"
    and S.Config("actionbars").bar1Visibility == savedVisibility
    and S.Config("minimap").x == savedPosition,
    "Clean Modern did not style Suite modules or changed layout/visibility")

assert(S.ApplyGlobalLook("midnight"), "Blue global look was rejected")
assert(S.Config("minimap").stylePreset == 8 and S.Config("actionbars").look == 1
    and S.Config("xpBar").look == 1 and S.Config("skyriding").look == 1
    and S.Config("dataTexts").look == 1
    and S.Config("buffReminders").borderColor == "41627a"
    and cooldowns.bar_barColor == "57c7df",
    "Midnight Blue did not update Suite modules")

-- Suite pages join Menu2's Reset page toolbar; section resets touch only the
-- keys of that accordion, including dynamic bar keys.
assert(M.PageHasReset("suite_dataTexts") and M.PageHasReset("suite_hud")
    and M.PageHasReset("suite_skin") and not M.PageHasReset("unknown-suite-page"),
    "Suite page reset was not registered precisely")
local bar1X = S.catalog.dataTexts.rules.bar1X
assert(bar1X and optionsNS and optionsNS.ResetRules)
assert(S.SetMany("dataTexts", { bar1X = 47, bar2X = 58 }))
assert(optionsNS.ResetRules("dataTexts", { bar1X })
    and S.Config("dataTexts").bar1X == bar1X.default
    and S.Config("dataTexts").bar2X == 58,
    "section reset changed another bar")
assert(M.ResetPageToDefaults("suite_dataTexts")
    and S.Config("dataTexts").bar2X == S.catalog.dataTexts.rules.bar2X.default,
    "Reset page did not restore the module defaults")
-- The toolbar's Reset page asks first, in Blizzard's generic confirmation,
-- without an entry in Blizzard's StaticPopupDialogs.
do
    local previousGeneric, previousDialogs = _G.StaticPopup_ShowCustomGenericConfirmation, _G.StaticPopupDialogs
    local asked
    _G.StaticPopupDialogs = {}
    _G.StaticPopup_ShowCustomGenericConfirmation = function(data) asked = data end
    assert(S.SetMany("dataTexts", { bar2X = 58 }))
    assert(M.ShowPageResetConfirm("suite_dataTexts") and asked and asked.text == "%s"
        and asked.text_arg1 == M.BuildPageResetWarning("suite_dataTexts") and S.Config("dataTexts").bar2X == 58,
        "Reset page did not ask first")
    asked.callback()
    assert(S.Config("dataTexts").bar2X == S.catalog.dataTexts.rules.bar2X.default,
        "confirming Reset page did not reset the page")
    assert(next(_G.StaticPopupDialogs) == nil, "Reset page wrote into Blizzard's StaticPopupDialogs")
    _G.StaticPopup_ShowCustomGenericConfirmation, _G.StaticPopupDialogs = previousGeneric, previousDialogs
end
-- One question per key: a repeated question closes the earlier one (the
-- generic dialog allows several, and an earlier destructive Yes would stay
-- live), also when the Modules runtime loads between two questions.
do
    local shown = {}
    local previousGeneric, previousHide, previousConfirm =
        _G.StaticPopup_ShowCustomGenericConfirmation, _G.StaticPopup_Hide, S.Confirm
    S.Confirm = nil
    _G.StaticPopup_ShowCustomGenericConfirmation = function(data) shown[#shown + 1] = data end
    _G.StaticPopup_Hide = function(which, data)
        assert(which == "GENERIC_CONFIRMATION", "closed another dialog type")
        for i = #shown, 1, -1 do if shown[i] == data then table.remove(shown, i) end end
    end
    local resets = 0
    local reset = M.ResetPageToDefaults
    M.ResetPageToDefaults = function() resets = resets + 1; return true end
    assert(M.ShowPageResetConfirm("suite_dataTexts") and M.ShowPageResetConfirm("suite_dataTexts"))
    assert(#shown == 1, "a repeated Reset page question left the earlier one open")
    table.remove(shown) -- the player cancels the question on screen
    assert(#shown == 0 and resets == 0, "a cancelled Reset page question left a live Yes")
    optionsNS.Confirm("contract-a", "A", function() end)
    optionsNS.Confirm("contract-b", "B", function() end)
    assert(#shown == 2, "questions under different keys replaced each other")
    local runtimeKey
    S.Confirm = function(key) runtimeKey = key end
    optionsNS.Confirm("contract-a", "A again", function() end)
    assert(runtimeKey == "options:contract-a" and #shown == 1 and shown[1].text_arg1 == "B",
        "the runtime's question left the page's earlier one open")
    M.ResetPageToDefaults = reset
    -- Blizzard's StaticPopup_Hide exists on every client.
    _G.StaticPopup_ShowCustomGenericConfirmation, _G.StaticPopup_Hide, S.Confirm =
        previousGeneric, previousHide or function() end, previousConfirm
end
-- Text settings count bytes (Suite.lua ValidText): every bound text input of
-- a rule with a length limit takes as many bytes as the setter accepts, so a
-- CJK or Cyrillic text it takes is never refused afterwards.
;(function()
    local inputs = 0
    for _, ctx in pairs(contexts) do
        for _, widget in ipairs(ctx.widgets) do
            local meta = rawget(widget, "meta")
            local key = type(meta) == "table" and meta.settingKey
            local id, ruleKey
            if type(key) == "string" then id, ruleKey = key:match("^msufsuite%.([^.]+)%.(.+)$") end
            local spec = id and S.catalog[id]
            local rule = spec and spec.rules[ruleKey]
            if rawget(widget, "kind") == "EditBox" and rule and type(rule.default) == "string" and rule.maxLength then
                inputs = inputs + 1
                assert(rawget(widget, "maxBytes") == rule.maxLength + 1 and rawget(widget, "maxLetters") == nil,
                    key .. ": the text input is limited in letters, not in the bytes the setter counts")
            end
        end
    end
    assert(inputs > 0, "no rule text input was checked")
end)()
-- "Save setup as..." asks for a name in Blizzard's generic input box and
-- saves the MSUF frames, the Suite and the skin under it; refused in combat.
do
    local previousShow, previousSaveAs = _G.StaticPopup_Show, Suite.SuiteProfiles.SaveAs
    local asked, saved
    -- Blizzard's shared dialog edit box: its own code sets no byte limit.
    local edit = { maxBytes = 0 }
    function edit:SetMaxBytes(value) self.maxBytes = value end
    function edit:GetMaxBytes() return self.maxBytes end
    local dialog = { GetEditBox = function() return edit end }
    _G.StaticPopup_Show = function(which, _, _, data, _, onHide)
        asked = { which = which, data = data, onHide = onHide }
        return dialog
    end
    Suite.SuiteProfiles.SaveAs = function(name) saved = name; return true end
    assert(optionsNS.SaveSetupAs() and asked and asked.which == "GENERIC_INPUT_BOX"
        and asked.data.maxLetters == Suite.Database.MAX_PROFILE_NAME_BYTES, "Save setup as did not ask for a name")
    -- The name rule counts bytes: the box takes no more (the limit counts the
    -- terminating zero byte), and gives the shared box its own limit back.
    assert(edit.maxBytes == Suite.Database.MAX_PROFILE_NAME_BYTES + 1 and asked.onHide,
        "the name box takes a name in bytes the profile name rule refuses")
    asked.onHide(dialog)
    assert(edit.maxBytes == 0, "the shared dialog edit box kept the Suite's byte limit")
    asked.data.callback("Raid setup")
    assert(saved == "Raid setup", "Save setup as did not save the setup under the name")
    local appearance = assert(io.open(root .. "/MSUF_Suite_Options/Pages/Appearance/Appearance.lua", "rb"))
    local source = appearance:read("*a")
    appearance:close()
    assert(source:find("P.SaveSetupAs", 1, true), "the Skinning page lost the Save setup as button")
    local lockdown = InCombatLockdown
    InCombatLockdown = function() return true end
    asked, saved = nil, nil
    assert(not optionsNS.SaveSetupAs() and not asked, "Save setup as asked in combat")
    InCombatLockdown = lockdown
    _G.StaticPopup_Show, Suite.SuiteProfiles.SaveAs = previousShow, previousSaveAs
end
-- "Restore chat colors" asks in Blizzard's generic confirmation (no
-- StaticPopupDialogs entry), naming every chat category it changes and
-- how, then puts exactly those back through the Suite core and reports what
-- failed; with nothing to restore it only says so; refused in combat. (One
-- state table: this chunk is near Lua's 200-local limit.)
do
    local rc = { previous = { _G.StaticPopup_ShowCustomGenericConfirmation, _G.StaticPopupDialogs,
        Suite.Skin.RestoreChatColors, S.Confirm, M.ShowStatusFeedback, InCombatLockdown,
        Suite.Skin.ChatColorRestorePlan },
        restores = 0, result = { true, 3, 0 } }
    M.ShowStatusFeedback = function(text, kind) rc.feedback = { text = text, kind = kind } end
    S.Confirm = nil
    _G.StaticPopupDialogs = {}
    _G.StaticPopup_ShowCustomGenericConfirmation = function(data) rc.asked = data end
    rc.plan = { { chatType = "SYSTEM", color = { 1, 1, 0 }, recorded = true },
        { chatType = "MONSTER_PARTY", color = { 0.6, 0.6, 1 } } }
    Suite.Skin.ChatColorRestorePlan = function() return rc.plan end
    Suite.Skin.RestoreChatColors = function(asked)
        rc.restores, rc.restoredTypes = rc.restores + 1, asked
        return rc.result[1], rc.result[2], rc.result[3]
    end
    assert(optionsNS.RestoreChatColors() and rc.asked and rc.restores == 0, "Restore chat colors did not ask first")
    rc.text = rc.asked.text_arg1
    assert(rc.text:find(M.Tr("Restore these chat colors?"), 1, true)
        and rc.text:find(M.Tr("%s: back to the color it had before the skin"):format(M.Tr("System messages")), 1, true)
        and rc.text:find(M.Tr("%s: back to Blizzard's default color"):format(M.Tr("NPC party chat")), 1, true)
        and not rc.text:find(M.Tr("NPC speech"), 1, true)
        and rc.text:find(M.Tr("Your other chat colors stay as they are."), 1, true),
        "the question does not say exactly what Restore chat colors changes: " .. rc.text)
    rc.asked.callback()
    assert(rc.restores == 1 and next(_G.StaticPopupDialogs) == nil, "Restore chat colors did not restore through the core")
    assert(rc.restoredTypes and rc.restoredTypes.SYSTEM and rc.restoredTypes.MONSTER_PARTY
        and not rc.restoredTypes.MONSTER_SAY, "Yes may change a category the question did not name")
    assert(rc.feedback and rc.feedback.kind == "ok", "a full restore did not report success")
    -- Every write failed, then some: the feedback says so.
    rc.result = { false, 0, 3 }
    optionsNS.RestoreChatColors()
    rc.asked.callback()
    assert(rc.feedback.kind == "warning" and rc.feedback.text == M.Tr("Chat colors could not be restored"),
        "a restore where every write failed reported success")
    rc.result = { false, 2, 1 }
    optionsNS.RestoreChatColors()
    rc.asked.callback()
    assert(rc.feedback.kind == "warning" and rc.feedback.text == M.Tr("Some chat colors could not be restored"),
        "a partly failed restore was not reported")
    -- Combat began between the question and Yes: the core refuses before
    -- any write (false, "combat"), which is not a partial restore.
    rc.result = { false, "combat" }
    optionsNS.RestoreChatColors()
    rc.asked.callback()
    assert(rc.feedback.kind == "warning" and rc.feedback.text == M.Tr("Finish combat first."),
        "a restore refused in combat was reported as a partial restore")
    -- Nothing shows the skin's colour and nothing was recorded: no question.
    rc.plan, rc.asked, rc.restores = {}, nil, 0
    assert(optionsNS.RestoreChatColors() and not rc.asked and rc.restores == 0 and rc.feedback.text
        == M.Tr("No chat color needs restoring: none shows the skin's color, and none was recorded."),
        "Restore chat colors asked although nothing would change")
    rc.plan = { { chatType = "SYSTEM", color = { 1, 1, 0 } } }
    InCombatLockdown = function() return true end
    rc.asked = nil
    assert(not optionsNS.RestoreChatColors() and not rc.asked, "Restore chat colors asked in combat")
    -- The running editor and both engine-unavailable states expose these actions with their original search IDs.
    InCombatLockdown = function() return false end
    local mod, savedSkin, getState = optionsNS.EditorRegistry.Module("skinning"), MapkoSkin, C_AddOns.GetAddOnEnableState
    local previousActions = {}
    local function CheckActions()
        for _, key in ipairs({ "maintenance.saveSetup", "maintenance.restoreChatColors" }) do
            local id = optionsNS.Meta("suite_skin", "skin", key, "action").controlId
            local widget = registeredControls[id]
            assert(widget and widget.registeredMeta.suiteAlways and widget ~= previousActions[id], "Skinning hides " .. key)
            previousActions[id] = widget
        end
    end
    MapkoSkin, current = skin, skinContext
    mod.adapter.SetScope("style")
    mod.nav.SelectPart("skin", { tab = "basics" })
    CheckActions()
    MapkoSkin = nil
    for _, enabled in ipairs({ true, false }) do
        C_AddOns.GetAddOnEnableState = function(name, ...)
            if name == "MSUF_Suite_Skin" then return enabled and 1 or 0 end
            return getState(name, ...)
        end
        local ctx = { key = "suite_skin", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
            SetContentHeight = function() end, entry = { sections = {} } }
        current = ctx
        M.pages.suite_skin.build(ctx)
        CheckActions()
    end
    MapkoSkin, C_AddOns.GetAddOnEnableState = savedSkin, getState
    _G.StaticPopup_ShowCustomGenericConfirmation, _G.StaticPopupDialogs, Suite.Skin.RestoreChatColors,
        S.Confirm, M.ShowStatusFeedback, InCombatLockdown, Suite.Skin.ChatColorRestorePlan = unpack(rc.previous, 1, 7)
end
-- The combat start: inside PLAYER_REGEN_DISABLED, before the lockdown, the
-- pages refuse like in combat (P.Combat is Suite.InCombat), and so do an
-- older menu's wrapped page reset and its confirmation.
do
    local edge = { flag = UnitAffectingCombat, previousGeneric = _G.StaticPopup_ShowCustomGenericConfirmation,
        previousShow = _G.StaticPopup_Show }
    _G.StaticPopup_ShowCustomGenericConfirmation = function(data) edge.asked = data end
    _G.StaticPopup_Show = function(_, _, _, data) edge.asked = data; return {} end
    assert(S.SetMany("dataTexts", { bar2X = 58 }))
    UnitAffectingCombat = function(unit) return unit == "player" end
    local watcher = { events = { PLAYER_REGEN_DISABLED = true } }
    local function OnEvent(_, event)
        assert(event == "PLAYER_REGEN_DISABLED" and not InCombatLockdown())
        edge.combat = optionsNS.Combat()
        edge.reset = M.ResetPageToDefaults("suite_dataTexts")
        edge.confirm = M.ShowPageResetConfirm("suite_dataTexts")
        edge.saveSetup = optionsNS.SaveSetupAs()
        edge.restore = optionsNS.RestoreChatColors()
    end
    OnEvent(watcher, "PLAYER_REGEN_DISABLED")
    UnitAffectingCombat = edge.flag
    assert(edge.combat == true and edge.reset == false and edge.confirm == false and not edge.saveSetup
        and not edge.restore and edge.asked == nil and S.Config("dataTexts").bar2X == 58,
        "a Suite page action went through at the combat start")
    _G.StaticPopup_ShowCustomGenericConfirmation, _G.StaticPopup_Show = edge.previousGeneric, edge.previousShow
end
-- Register.lua's real canReset handler (here through the legacy wrap, the
-- same handler a v1 provider gets) allocates nothing per call.
do
    assert(optionsNS.pageResetMode == "legacy", "this host took the v1 provider path")
    M.PageHasReset("suite_dataTexts")
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 100 do M.PageHasReset("suite_dataTexts") end
    local grown = collectgarbage("count") - before
    collectgarbage("restart")
    assert(grown < 0.1, ("the page reset canReset handler allocated %.2f KB in 100 calls"):format(grown))
end
-- The cooldown manager page resets like every Suite page: the standard
-- confirmation, then this client's factory profile. Other modules keep theirs.
do
    local previousGeneric = _G.StaticPopup_ShowCustomGenericConfirmation
    local asked
    _G.StaticPopup_ShowCustomGenericConfirmation = function(data) asked = data end
    assert(M.PageHasReset("suite_cooldownManager"), "the cooldown manager page offers no Reset page")
    assert(S.SetMany("cooldownManager", { ess_size = 50 }) and S.SetMany("dataTexts", { bar2X = 58 }))
    -- Another profile keeps its own cooldown manager settings.
    assert(Suite.Database.Create("CDM reset witness", false))
    local witness = Suite.Database.GetProfile("CDM reset witness")
    witness.suite.modules.cooldownManager = witness.suite.modules.cooldownManager or {}
    witness.suite.modules.cooldownManager.ess_size = 51
    assert(not Suite.DB.suite.resetPreset, "this reset fixture requires the factory profile")
    local expected = Suite.Database.CreateFactoryProfile().suite.modules.cooldownManager
    for key, rule in pairs(S.catalog.cooldownManager.rules) do
        if key == "enabled" or rule.otherClient then expected[key] = S.Config("cooldownManager")[key] end
    end
    assert(M.ShowPageResetConfirm("suite_cooldownManager") and asked
        and asked.text_arg1 == M.BuildPageResetWarning("suite_cooldownManager")
        and S.Config("cooldownManager").ess_size == 50, "the cooldown manager Reset page did not ask first")
    asked.callback()
    -- With no installer preset, the factory profile owns the colors and
    -- settings. Reset preserves the master switch and parked client data.
    expected.defaultsVersion = Suite.CDM.DEFAULTS_VERSION
    for key in pairs(S.catalog.cooldownManager.rules) do
        assert(S.Config("cooldownManager")[key] == expected[key], "the cooldown manager Reset page left " .. key)
    end
    assert(S.Config("dataTexts").bar2X == 58, "the cooldown manager Reset page changed another module")
    assert(Suite.Database.GetProfile("CDM reset witness").suite.modules.cooldownManager.ess_size == 51,
        "the cooldown manager Reset page changed another profile")
    Suite.Database.Delete("CDM reset witness")
    assert(S.SetMany("dataTexts", { bar2X = S.catalog.dataTexts.rules.bar2X.default }))
    _G.StaticPopup_ShowCustomGenericConfirmation = previousGeneric
end
assert(S.Config("actionbars").look == 1,
    "Suite page reset changed another page")
;(function()
    -- A page reset restores the settings of its modules, not whether they run
    -- (suite_skin_resets_contract.lua also covers the factory reset).
    local changed, probes = {}, {}
    for _, id in ipairs(Suite.SuiteOrder) do
        if S.catalog[id].page == "suite_qualityOfLife" then
            local config = S.Config(id)
            config.enabled = not S.catalog[id].rules.enabled.default
            for key, rule in pairs(S.catalog[id].rules) do
                if key ~= "enabled" and type(rule.default) == "boolean" and not probes[id] then
                    probes[id], config[key] = key, not rule.default
                end
            end
            changed[#changed + 1] = id
        end
    end
    assert(#changed > 9 and M.ResetPageToDefaults("suite_qualityOfLife"), "Quality of Life page reset failed")
    for _, id in ipairs(changed) do
        assert(S.Config(id).enabled == not S.catalog[id].rules.enabled.default,
            "Quality of Life page reset switched a module back: " .. id)
        local key = probes[id]
        if key then
            local expected = S.catalog[id].rules[key].default
            if optionsNS.QoLOwners.PageFor(id) then expected = not expected end
            assert(S.Config(id)[key] == expected, "Quality of Life reset crossed a menu owner: " .. id)
        end
    end
end)()
local actionRules = S.catalog.actionbars.rules
assert(actionRules.bar1X and actionRules.bar10X)
assert(S.SetMany("actionbars", { bar1X = 17, bar10X = 18 }))
assert(optionsNS.ResetPrefix("actionbars", "bar1")
    and S.Config("actionbars").bar1X == actionRules.bar1X.default
    and S.Config("actionbars").bar10X == 18,
    "bar 1 reset also changed bar 10")
local defaultLook = actionRules.look.default
assert(S.SetMany("actionbars", { look = 4, borderColor = "ffffff" }))
assert(optionsNS.ResetRules("actionbars", { actionRules.look })
    and S.Config("actionbars").look == defaultLook
    and S.Config("actionbars").borderColor == S.catalog.actionbars.look.presets[defaultLook].borderColor,
    "look section reset left custom visuals under a preset label")
-- The bar's Copy To picker copies the selected categories and omits the bar's screen position.
;(function()
local mod = optionsNS.EditorRegistry.Module("actionbars")
mod.adapter.SetScope("bar1")
local copyTo
for _, api in ipairs(copyPopups) do if api.opts.controlPath == "actionbars.copy" then copyTo = api end end
assert(copyTo, "the current bar has no Copy To")
local o = copyTo.opts
local source = o.sourceKey()
local target = source == 3 and 4 or 3
local p, q = "bar" .. source, "bar" .. target
assert(not o.isTargetVisible(source, source) and o.isTargetVisible(target, source),
    "the source is offered as a copy target or another bar is missing")
assert(S.SetMany("actionbars", { [p .. "Size"] = 52, [p .. "X"] = 21, [q .. "X"] = 33,
    [p .. "Background"] = true, [q .. "Background"] = false }))
for index = 1, Suite.ActionBarCount do if o.selectedTarget(source)[index] then o.onTargetClick(index) end end
for key in pairs(o.scopes) do o.scopes[key] = key == "layout" end
o.onTargetClick(target)
local copied = false
o.onRun(nil, { Hide = function() copied = true end })
local copiedConfig = S.Config("actionbars")
assert(copied and copiedConfig[q .. "Size"] == 52, "layout copy missed the button size")
assert(copiedConfig[q .. "X"] == 33, "layout copy moved the target bar")
assert(copiedConfig[q .. "Background"] == false, "layout copy changed another category")
assert(S.SetMany("actionbars", { [q .. "Visibility"] = 6 }))
assert(mod.adapter.BarOff(target) and not mod.adapter.BarOff(source), "a switched-off bar reports itself active")
assert(S.SetMany("actionbars", { [q .. "Visibility"] = S.catalog.actionbars.rules[q .. "Visibility"].default }))
assert(o.runLabel == "Copy selected" and o.sourceKey() == source, "Copy To does not copy from the selected bar")
local categoryKeys = {}
for _, category in ipairs(o.categories) do categoryKeys[#categoryKeys + 1] = category.key end
assert(table.concat(categoryKeys, " ") == "visibility layout text ornaments background", "Copy To categories: " .. table.concat(categoryKeys, " "))
assert(o.isTargetVisible(source, source) == false and o.isTargetVisible(target, source) == true
    and o.isTargetVisible("all", source) == true, "Copy To destinations are wrong")
local choices = o.selectedTarget(source)
for index = 1, Suite.ActionBarCount do if choices[index] then o.onTargetClick(index) end end
local another = target == 3 and 4 or 3
if another == source then another = 5 end
o.onTargetClick(target);o.onTargetClick(another)
assert(o.selectedTarget(source)[target] and o.selectedTarget(source)[another], "Copy To lost multiple chosen destinations")
for key in pairs(o.scopes) do o.scopes[key] = key == "background" end
assert(S.SetMany("actionbars", { [p .. "Background"] = true, [q .. "Background"] = false, [q .. "Size"] = 40,
    ["bar" .. another .. "Background"] = false }))
local popupHidden
local popupStub = { Hide = function() popupHidden = true end }
o.onRun(nil, popupStub)
copiedConfig = S.Config("actionbars")
assert(popupHidden and copiedConfig[q .. "Background"] == true and copiedConfig["bar" .. another .. "Background"] == true,
    "Copy Selected missed one of the chosen destination bars")
assert(copiedConfig[q .. "Size"] == 40 and copiedConfig[q .. "X"] == 33, "Copy Selected copied an unchosen section or the position")
for key in pairs(o.scopes) do o.scopes[key] = false end
popupHidden = false
o.onRun(nil, popupStub)
assert(not popupHidden, "Copy Selected ran without a category")
o.onTargetClick(target);o.onTargetClick(another)
for key in pairs(o.scopes) do o.scopes[key] = true end
o.onRun(nil, popupStub)
assert(not popupHidden, "Copy Selected ran without a destination")
for key in pairs(o.scopes) do o.scopes[key] = true end
-- Copy to All asks in Blizzard's generic confirmation and adds no entry to
-- Blizzard's StaticPopupDialogs.
local previousGeneric, previousDialogs = _G.StaticPopup_ShowCustomGenericConfirmation, _G.StaticPopupDialogs
local confirmed
_G.StaticPopupDialogs = {}
_G.StaticPopup_ShowCustomGenericConfirmation = function(data) confirmed = data; data.callback() end
o.onTargetClick("all")
assert(S.SetMany("actionbars", { [p .. "Size"] = 44 }))
o.onRun(nil, popupStub)
assert(next(_G.StaticPopupDialogs) == nil, "Copy to All wrote into Blizzard's StaticPopupDialogs")
_G.StaticPopup_ShowCustomGenericConfirmation, _G.StaticPopupDialogs = previousGeneric, previousDialogs
assert(confirmed and confirmed.text == "%s" and confirmed.text_arg1:find("ALL action bars", 1, true),
    "Copy to All did not ask first")
for index = 1, Suite.ActionBarCount do
    if index ~= source and (not S.ActionBarAvailable or S.ActionBarAvailable(index)) then
        assert(S.Config("actionbars")["bar" .. index .. "Size"] == 44, "Copy to All missed bar " .. index)
    end
end
o.onTargetClick(target)
end)()
local sectionButtons = {}
W.TopButton = function(_, text)
    local button = Widget("SectionAction")
    button.text = text
    sectionButtons[#sectionButtons + 1] = button
    return button
end
-- The newest section button with this text.
local function SectionButton(text)
    for i = #sectionButtons, 1, -1 do
        if sectionButtons[i].text == text then return sectionButtons[i] end
    end
end
M.CreateMenuPopupPanel = function() return Widget("SectionPopup") end
local header, outer = Widget("SectionHeader"), Widget("SectionOuter")
header.GetFrameLevel = function() return 1 end
local sectionBody = { _msuf2CollapsibleEntry = { header = header, outer = outer,
    _msuf2RefreshLayout = function() end } }
local resetCalls = 0
local sectionContext = { refreshers = {} }
local more = optionsNS.AttachSectionReset(sectionContext, sectionBody, "Test section", function()
    resetCalls = resetCalls + 1
    return true
end)
assert(more and sectionButtons[1] == more and sectionBody._msuf2CollapsibleEntry._msuf2SectionActions == more,
    "accordion reset action was not attached to its header")
more.scripts.OnClick()
local resetButton = SectionButton(optionsNS.Tr("Reset section"))
assert(resetButton and resetButton.scripts.OnClick, "Reset section menu is missing")
assert(SectionButton("x"), "the section menu has no close button like the Unit and Group menus")
local confirmBefore, resetAsked = optionsNS.Confirm, nil
optionsNS.Confirm = function(_, _, onAccept, accept) resetAsked = accept; onAccept() end
resetButton.scripts.OnClick()
optionsNS.Confirm = confirmBefore
assert(resetAsked == optionsNS.Tr("Reset"), "Reset section ran without asking first")
assert(resetCalls == 1, "Reset section action did not run")
-- With a copy spec the popup preselects the first target that is switched on,
-- lists a switched-off one as locked, copies to the chosen one, and refuses
-- once the source changed after it opened.
;(function()
local dropdowns = {}
local previousDropdown, previousMove = W.Dropdown, W.MoveWidget
W.Dropdown = function(_, label)
    local dropdown = Widget("Dropdown")
    dropdown.label = label
    function dropdown:SetValues(values) self.values = values end
    function dropdown:SetValue(value) self.value = value end
    function dropdown:SetOnValueChanged(fn) self.onChange = fn end
    dropdowns[#dropdowns + 1] = dropdown
    return dropdown
end
W.MoveWidget = function() end
local copySource, copied = 1, {}
local copyBody = { _msuf2CollapsibleEntry = { header = header, outer = outer,
    _msuf2RefreshLayout = function() end } }
local copyMore = optionsNS.AttachSectionReset(sectionContext, copyBody, "Copy test", function() return true end, {
    source = function() return copySource end,
    sourceLabel = function(index) return "Bar " .. index end,
    targets = function(from)
        return { { value = from + 1, text = "next" }, { value = from + 2, text = "after" }, { value = from + 3, text = "last" } }
    end,
    targetOff = function(value) return value == 2 end,
    offLabel = "Bar disabled",
    run = function(from, to) copied[#copied + 1] = from .. ">" .. to; return true end,
})
copyMore.scripts.OnClick()
local targetSelect = assert(dropdowns[1], "Copy section has no target dropdown")
assert(targetSelect.value == 3 and #targetSelect.values == 3, "the first switched-on target was not preselected")
assert(targetSelect.values[1].disabled == true and targetSelect.values[1].text:find("Bar disabled", 1, true),
    "a switched-off target is not listed as locked")
local copyButton = assert(SectionButton(optionsNS.Tr("Copy section")), "Copy section button is missing")
targetSelect.onChange(2)
copyButton.scripts.OnClick()
assert(#copied == 0, "Copy section copied onto a switched-off target")
copyMore.scripts.OnClick()
targetSelect.onChange(4)
copyButton.scripts.OnClick()
assert(copied[1] == "1>4", "Copy section did not copy to the chosen target")
copyMore.scripts.OnClick()
copySource = 2
copyButton.scripts.OnClick()
assert(#copied == 1, "Copy section used a source that changed after the popup opened")
W.Dropdown, W.MoveWidget = previousDropdown, previousMove
end)()

-- Undo applies the restored settings to the modules once, also when it
-- switches the Suite profile back (the controller's profile listener applies
-- them then). Functions keep the main chunk under Lua's local limit.
;(function()
    local applies, applyAll = 0, S.ApplyAll
    S.ApplyAll = function(...)
        applies = applies + 1
        return applyAll(...)
    end
    local original = Suite.RootDB.activeProfile
    assert(Suite.Skin.SetEnabled(true, true))
    Suite.RootDB.skinEnabled = nil -- A profile made before the explicit switch uses the enabled default.
    local snapshot = assert(historyProvider.capture())
    assert(historyProvider.restore(snapshot) and applies == 1, "undo applied the modules more than once")
    assert(Suite.Database.Create("Undo test", true) and Suite.Database.Activate("Undo test"))
    applies = 0
    assert(historyProvider.restore(snapshot) and Suite.RootDB.activeProfile == original,
        "undo did not switch the profile back")
    assert(applies == 1, "undoing a profile switch applied the modules more than once")
    -- An undo that also switches the skin (on in this snapshot) still applies
    -- the modules once.
    assert(snapshot.skinEnabled == nil and Suite.Skin.enabled, "undo disabled the implicit skin default")
    assert(Suite.Database.Activate("Undo test") and Suite.Skin.SetEnabled(false) and not Suite.Skin.enabled)
    applies = 0
    assert(historyProvider.restore(snapshot) and Suite.RootDB.activeProfile == original
        and Suite.Skin.enabled, "undo did not restore the profile and the skin switch")
    assert(applies == 1, "undoing a profile and skin switch applied the modules more than once")
    assert(Suite.Skin.SetEnabled(false))
    applies = 0
    assert(historyProvider.restore(snapshot) and Suite.Skin.enabled and Suite.RootDB.skinEnabled == nil and applies == 1,
        "undo changed the implicit skin default or applied the modules more than once")
    assert(Suite.Skin.SetEnabled(false, true))
    local disabled = historyProvider.capture()
    assert(disabled.skinEnabled == false and Suite.Skin.SetEnabled(true, true))
    assert(historyProvider.restore(disabled) and not Suite.Skin.enabled and Suite.RootDB.skinEnabled == false,
        "undo lost an explicit disabled skin switch")
    S.ApplyAll = applyAll
end)()

-- Statuses are English source text; the menu translates them when it shows
-- them, exactly once.
;(function()
    local shown
    for _, id in ipairs(S.order) do
        if not shown and S.Availability(id) then shown = id end
    end
    assert(shown, "no module is available in this fixture")
    local state = S.states[shown]
    local error = state.error
    state.error = "Stopped after an error"
    rawset(L, "Stopped after an error", "Nach einem Fehler gestoppt")
    assert(optionsNS.StatusText(shown) == "Nach einem Fehler gestoppt", "the menu did not translate the status")
    rawset(L, "Stopped after an error", nil)
    state.error = error
end)()

;(function()
    -- The DataTexts page's gold clear asks first too, like the Bags page's.
    local goldClear = assert(registeredControls["menu2.suite_dataTexts.dataTexts.action.clearGold"],
        "the DataTexts page has no Clear saved character gold action")
    local goldAsked
    local previousGeneric, previousConfirm, previousClear =
        _G.StaticPopup_ShowCustomGenericConfirmation, S.Confirm, Suite.ClearCharacterGold
    local goldCleared = 0
    S.Confirm, Suite.ClearCharacterGold = nil, function() goldCleared = goldCleared + 1 end
    _G.StaticPopup_ShowCustomGenericConfirmation = function(data) goldAsked = data end
    goldClear.scripts.OnClick(goldClear)
    assert(goldAsked and goldCleared == 0, "the DataTexts gold clear did not ask first")
    goldAsked.callback()
    assert(goldCleared == 1, "the DataTexts gold clear did not clear after Yes")
    _G.StaticPopup_ShowCustomGenericConfirmation, S.Confirm, Suite.ClearCharacterGold =
        previousGeneric, previousConfirm, previousClear
    -- The profile-switch undo rebuilt the live options. Reopen this page as the host does.
    current = { key = "suite_dataTexts", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
        SetContentHeight = function() end, entry = { sections = {} } }
    M.pages.suite_dataTexts.build(current)
    local mod = optionsNS.EditorRegistry.Module("dataTexts")
    mod.adapter.SetScope("bar2")
    local style = "bar2StyleOverride"
    assert(mod.nav.Reveal(style, { quiet = true }), "a bar cannot switch between shared and personal style")
    assert(mod.nav.SelectPart("bar", { kind = "bar2", tab = "basics" }))
    local button = assert(registeredControls["menu2.suite_dataTexts.dataTexts.bar2.manage"])
    local duplicate = assert(registeredControls["menu2.suite_dataTexts.dataTexts.bar2.duplicate"])
    assert(button:IsVisible() and duplicate:IsVisible(), "preset and duplicate actions are hidden on bar 2")
    button:GetScript("OnClick")(button, "LeftButton")
    local preset = assert(registeredControls["menu2.suite_dataTexts.dataTexts.bar2.preset.antique"],
        "Antique Footer preset preview is missing")
    local apply = function() preset.scripts.OnClick(preset) end
    local c = S.Config("dataTexts")
    local untouchedWidth = c.bar1Width
    apply()
    assert(c.bar2Enabled and c.bar2StyleOverride and c.bar2BagBadge
        and c.bar2BagsPercent and not c.bar2ClockLabel and c.bar2Width == 380
        and c.bar2Height == 36 and c.bar2BagBadgeSize == 38
        and c.bar2Slot1 == 3 and c.bar2Slot2 == 4 and c.bar2Slot3 == 5
        and c.bar1Width == untouchedWidth,
        "Antique Footer menu action changed the wrong bar or missed its settings")
end)()

-- The chat font picker check moved to suite_chat_preview_geometry_contract.lua (editor shell row).

;(function()
    local original = M.Tr
    local cues = optionsNS.QoLView.GameplayCategory.subgroups[2]
    local first = cues.features[1]
    M.Tr = function(text)
        if text == "Interface" or text == "Pet status warning" then return "!" .. text end
        if text == "Character" or text == "Burning Rush cue (Retail Warlock)" then return "~" .. text end
        return original(text)
    end
    local ctx = { key = "suite_qualityOfLife", width = 720, refreshers = {}, widgets = {},
        sections = {}, pageItems = {}, entry = { sections = {} } }
    M.pages.suite_qualityOfLife.build(ctx)
    local categories = optionsNS.QoLView.GetCategories()
    assert(categories[1].id == "character" and categories[6].id == "interface",
        "Quality of Life primary categories moved after a locale change")
    -- A language change needs a reload, so a page build keeps the session's order and does not sort again.
    assert(cues.id == "combatCues" and cues.features[1] == first and first.id ~= "combatPetStatus",
        "Quality of Life subgroup features re-sorted inside one session")
    M.Tr = original
end)()

-- The action and catalog providers must be independent of visiting a page.
-- Build lazy QoL details only for the separate, authoritative widget inventory.
-- With every module and Quality of Life feature on, the cold inventory is the
-- whole catalog: more than the 1200 targets the committed contract required
-- (34f2ede). The catalog only grows, so a smaller count means lost recall.
;(function()
    local saved, previousSkin = {}, MapkoSkin
    MapkoSkin = skin
    for _, id in ipairs(Suite.SuiteOrder) do
        saved[id] = { enabled = S.Config(id).enabled }
        S.Config(id).enabled = true
    end
    for _, feature in ipairs(optionsNS.QualityOfLifeSearchFeatures) do
        local config = S.Config(feature.id)
        saved[feature.id][feature.switch] = config[feature.switch]
        config[feature.switch] = true
    end
    local searchRows = optionsNS.SearchRows()
    local qol = contexts.suite_qualityOfLife
    assert(qol.entry._msuf2ResolveMissingSection(optionsNS.GraphicsPerformanceSection), "graphics search target")
    for _, sectionId in ipairs(qol.qualityOfLifeFeatureOrder) do
        qol.entry._msuf2ResolveMissingSection(sectionId)
    end
    local pageContexts = {}
    for key, ctx in pairs(contexts) do
        if key ~= "suite_skin" then pageContexts[key] = ctx end
    end
    local spell = C_Spell
    C_Spell = C_Spell or { GetSpellTexture = function() return 134400 end }
    local expectedTargets = 0
    for _, row in ipairs(searchRows) do
        if pageContexts[row.pageKey] and (row.controlId or row.settingKey) then
            expectedTargets = expectedTargets + 1
        end
        assert(optionsNS.SearchRowAvailable(row.pageKey, row.settingKey, row),
            "cold search retained an inactive catalog setting or editor action")
    end
    -- The catalog now opens the matching More menu while resolving a moved action.
    local anchored = optionsNS.AnchoredContextMenu
    optionsNS.AnchoredContextMenu = function(owner, build)
        assert(owner:IsVisible(), "search opened a menu on a hidden control")
        local entries = {}
        local function Entry(_, label)
            entries[label] = true
            return { SetEnabled = function(_, value) entries[label] = value end }
        end
        build(owner, { CreateButton = Entry, CreateCheckbox = Entry })
        assert(next(entries), "search opened an empty menu")
    end
    assert(expectedTargets > 1200 and CheckSearchTargets(searchRows, pageContexts) == expectedTargets,
        "cold Suite search omitted catalog settings or editor actions: " .. expectedTargets)
    optionsNS.AnchoredContextMenu = anchored
    C_Spell, MapkoSkin = spell, previousSkin
    local controls = {}
    for _, row in ipairs(searchRows) do if row.controlId then controls[row.controlId] = true end end
    -- The Battle.net toast's Edit Mode button is gone (its X/Y rows carry the Edit Mode words; an old favourite
    -- still lands: suite_menu_ux12_contract.lua). The HUD and Tooltips pages list no mover (UX12 D2): no entry there.
    local noEntry = { suite_hud = true, suite_tooltips = true }
    for _, feature in ipairs(optionsNS.QualityOfLifeSearchFeatures) do
        if optionsNS.QualityOfLifeEditElements[feature.id] and optionsNS.Available(feature.id) and feature.id ~= "bnetToast" then
            local sectionId = "suite_qualityOfLife_" .. feature.id .. "_" .. feature.sections[1]
            local page = optionsNS.QoLView.GetFeaturePage(feature)
            local wanted = optionsNS.Meta(page, feature.id, "action.edit", "action", sectionId).controlId
            assert((controls[wanted] == true) == not noEntry[page],
                "the Edit Mode entry of " .. feature.id .. " is " .. (noEntry[page] and "still searchable" or "not searchable"))
        end
    end
    for id, values in pairs(saved) do
        for key, value in pairs(values) do S.Config(id)[key] = value end
    end
end)()

-- Summary content follows useful settings, never declaration order or offsets.
;(function()
    local ctx = { refreshers = {} }
    local body = { _msuf2CollapsibleEntry = {} }
    local value, enabled = 240, true
    local rows = {
        { id = "w1X", label = "Offset", kind = "slider", get = function() return 999 end },
        { id = "w1Session", label = "Fight", kind = "dropdown", values = {{ value = 1, text = "Current fight" }}, get = function() return 1 end },
        { id = "w1Type", label = "Meter", kind = "dropdown", values = {{ value = 1, text = "Damage" }}, get = function() return 1 end },
    }
    for _, row in ipairs(rows) do row.summary = optionsNS.SummaryPriority("damageMeter", row.id) end
    optionsNS.AttachRowsSummary(ctx, body, rows)
    for _, refresh in ipairs(ctx.refreshers) do refresh() end
    assert(body.summary == "Meter: Damage - Fight: Current fight", "summary depends on grid order or displays a raw enum/offset")
    ctx, body = { refreshers = {} }, { _msuf2CollapsibleEntry = {} }
    local row = { id = "bar2Width", label = "Width", kind = "slider", get = function() return value end,
        summary = optionsNS.SummaryPriority("dataTexts", "bar2Width"), summaryEnabled = function() return enabled end }
    optionsNS.AttachRowsSummary(ctx, body, { row })
    ctx.refreshers[1]()
    assert(body.summary == "Width: 240", "numbered bar loses its summary")
    value = 380
    ctx.refreshers[1]()
    assert(body.summary == "Width: 380", "summary reads a stale selected scope")
    enabled = false
    ctx.refreshers[1]()
    assert(body.summary == "", "inactive setting remains in summary")
end)()

-- Concise help and disabled reasons are available on demand on the real bridge.
;(function()
    local oldDetails, oldDescription = W.DescriptionDetails, W.Description
    local visible, details
    W.DescriptionDetails = true
    W.Description = function(_, text, _, _, _, _, full) visible, details = text, full; return Widget("FontString") end
    optionsNS.Description({}, optionsNS.Help("Short summary", "Complete instructions"), 0, 0, 300)
    assert(visible == "Short summary" and details == "Complete instructions", "concise help lost its details")
    W.DescriptionDetails = nil
    optionsNS.Description({}, optionsNS.Help("Short summary", "Complete instructions"), 0, 0, 300)
    assert(visible == "Complete instructions", "older host loses help instructions")
    W.DescriptionDetails, W.Description = oldDetails, oldDescription

    local config = S.Config("chat")
    local wasEnabled, wasPanel, wasRendering = config.enabled, config.inputPanel, config.fontRendering
    config.enabled, config.inputPanel, config.fontRendering = true, false, 3
    optionsNS.ForgetAvailability()
    local rule = { key = "fontSize", enableKey = "inputPanel" }
    local enabled, why = optionsNS.RuleEnabled("chat", rule, nil, true)
    assert(not enabled and why:find("Show input background", 1, true), "disabled field does not name its prerequisite")
    local _, quiet = optionsNS.RuleEnabled("chat", rule)
    assert(quiet == nil, "normal refresh formats help nobody requested")
    config.inputPanel = true
    assert(optionsNS.RuleEnabled("chat", rule), "dependent field stays disabled after enabling its prerequisite")
    rule = { key = "fontSize", requiresChoice = { key = "fontRendering", values = { [1] = true } } }
    enabled, why = optionsNS.RuleEnabled("chat", rule, nil, true)
    assert(not enabled and why:find("Smooth", 1, true) and why:find("Font rendering", 1, true),
        "choice-dependent field does not explain its available choice")
    local context, widget = { refreshers = {} }, Widget("Slider")
    optionsNS.GateControls(context, "chat", { { rule = rule, widget = widget } })
    assert(type(widget.disabledReason) == "function" and widget.disabledReason():find("Smooth", 1, true),
        "disabled reason did not reach the control")
    config.fontRendering = 1
    assert(widget.disabledReason() == nil, "tooltip kept a stale disabled reason")
    config.enabled = false
    assert(widget.disabledReason():find(optionsNS.Tr(optionsNS.catalog.chat.title), 1, true),
        "disabled module reason does not name the module")
    config.enabled, config.inputPanel, config.fontRendering = wasEnabled, wasPanel, wasRendering

    -- A cold native false result is not a reason to discard the selected face.
    local previousOwner, previousStyled = MSUF_SetFontChecked, S.SetStyledFont
    S.SetStyledFont = nil
    MSUF_SetFontChecked = function(font, path, size, flags) font:SetFont(path, size, flags); return true end
    local font = { calls = 0, SetShadowColor = function() end, SetShadowOffset = function() end }
    function font:SetFont(path) self.path, self.calls = path, self.calls + 1; return false end
    optionsNS.StylePreviewFont(font, "Selected.ttf", 14, "", 1, false)
    assert(font.path == "Selected.ttf" and font.calls == 1, "preview replaced a pending custom font")
    -- The host setter on Retail and Forever (Kernel/MSUF_Libs.lua of the
    -- Classic host) answers the client's false for a font file it cannot
    -- load; the client keeps the label without a font, so the preview falls
    -- back to the standard font. A false answer while the label shows the
    -- requested file anyway keeps the face.
    MSUF_SetFontChecked = function(label, path, size, flags) return label:SetFont(path, size, flags or "") ~= false end
    local label = { calls = 0, SetShadowColor = function() end, SetShadowOffset = function() end }
    function label:SetFont(path, size, flags)
        self.calls = self.calls + 1
        if path ~= STANDARD_TEXT_FONT and path ~= "Fonts\\FRIZQT__.TTF" then return false end
        self.font = { path, size, flags }
        return true
    end
    function label:GetFont() if self.font then return unpack(self.font) end end
    optionsNS.StylePreviewFont(label, "Interface\\AddOns\\Gone\\gone.ttf", 13, "OUTLINE", 1, false)
    assert(label.font and label.font[2] == 13 and label.calls == 2,
        "preview kept no font after the host reported the chosen font as refused")
    local shown = { font = { "interface/addons/media/selected.ttf", 14, "" }, calls = 0,
        SetShadowColor = function() end, SetShadowOffset = function() end }
    function shown:SetFont() self.calls = self.calls + 1; return false end
    function shown:GetFont() return unpack(self.font) end
    optionsNS.StylePreviewFont(shown, "Interface\\AddOns\\Media\\Selected.ttf", 14, "", 1, false)
    assert(shown.calls == 1 and shown.font[1] == "interface/addons/media/selected.ttf",
        "preview replaced a face that applied despite a false answer")
    MSUF_SetFontChecked, S.SetStyledFont = previousOwner, previousStyled
end)()

-- The maximum import remains bounded at one selected bar and one inspector.
;(function()
    local config = S.Config("dataTexts")
    local savedIds, previousCurrent, previousTimer = config.barIds, current, C_Timer
    local oldLowStyle, oldMiddleStyle, oldHighStyle = config.bar1StyleOverride, config.bar53StyleOverride, config.bar256StyleOverride
    config.bar1StyleOverride, config.bar53StyleOverride, config.bar256StyleOverride = true, false, true
    local ids = {}
    for id = 1, Suite.DataTextBarLimit do ids[id] = tostring(id) end
    config.barIds = table.concat(ids, ",")
    for _, width in ipairs({ 430, 720 }) do
    local ctx = { key = "suite_dataTexts", width = width, refreshers = {}, widgets = {},
        sections = {}, pageItems = {}, entry = { sections = {} } }
    current = ctx
    C_Timer = { After = function() error("maximum-bar menu scheduled a bulk build") end }
    M.pages.suite_dataTexts.build(ctx)
    local ui = assert(ctx.dataTextShell)
    local mod = optionsNS.EditorRegistry.Module("dataTexts")
    local selector = assert(ui.selector)
    assert(#mod.registry.Scopes() == Suite.DataTextBarLimit + 1 and selector.parent == ui.head
        and #selector.values == Suite.DataTextBarLimit + 1 and selector.values[#selector.values].value == "bar256"
        and not selector.buttons and ui.topActions.addBar.parent == ui.head,
        "maximum-bar profile lost its compact scope selector")
    -- Shared styles apply to All bars. Each overridden bar has its own stored copy.
    local _, high = mod.registry.Setting("bar256BackgroundOpacity")
    local _, low = mod.registry.Setting("bar1BackgroundOpacity")
    assert(high and low and mod.registry.HasScope(high, "bar256") and not mod.registry.HasScope(high, "bar1")
        and mod.registry.HasScope(low, "bar1") and not mod.registry.HasScope(low, "bar256")
        and not mod.registry.Setting("bar53BackgroundOpacity"), "large imports mixed own style settings between bars")
    local cold = #ctx.widgets
    assert(cold < 90, "maximum-bar profile eagerly built hidden bar controls: " .. cold)
    local last = "suite_dataTexts_bar" .. Suite.DataTextBarLimit .. "_slot12"
    local key = "bar" .. Suite.DataTextBarLimit .. "Slot12"
    local body = assert(ctx.entry._msuf2ResolveMissingSection(last))
    local scope, part = mod.nav.Current()
    assert(scope == "bar" .. Suite.DataTextBarLimit and part == "place12", "exact search missed the last imported place")
    local panel = mod.allSettings.Current(ui)
    local row = assert(panel and panel.rowByKey[key], "the last bar's data source row was not materialized")
    assert(row.widgets[1].registeredMeta.settingKey == "msufsuite.dataTexts." .. key and row.widgets[1]:IsVisible(),
        "the last bar's data source control is not visible")
    local exactSection = "suite_dataTexts_place12_data"
    local target = { sectionId = exactSection, settingKey = "msufsuite.dataTexts." .. key }
    mod.searchState.index = nil
    mod.searchHost.ResolveTarget("suite_dataTexts", target)
    assert(ctx.entry._msuf2ResolveMissingSection(exactSection) and not mod.searchState.index
        and mod.allSettings.Current(ui).rowByKey[key] == row and row.widgets[1]:IsVisible(),
        "a known exact favorite built the search index for every imported bar")
    local warm = #ctx.widgets
    assert(warm < cold + 90 and ctx.entry._msuf2ResolveMissingSection(last) == body
        and mod.allSettings.Current(ui) == panel and panel.rowByKey[key] == row and #ctx.widgets == warm,
        "warm dynamic navigation rebuilt controls")
    end
    config.barIds, current, C_Timer = savedIds, previousCurrent, previousTimer
    config.bar1StyleOverride, config.bar53StyleOverride, config.bar256StyleOverride = oldLowStyle, oldMiddleStyle, oldHighStyle
end)()

-- Both direct and section-menu deletion remain scoped; search opens the menu.
;(function()
    for _, useDirect in ipairs({ false, true }) do
    local saved, previous = Suite.CopyValue(S.Config("dataTexts")), current
    assert(S.SetMany("dataTexts", Suite.DataTextBarCreationValues(S.Config("dataTexts"), 42)))
    local ctx = { key = "suite_dataTexts", width = 720, refreshers = {}, widgets = {},
        sections = {}, pageItems = {}, entry = { sections = {} } }
    current = ctx
    M.pages.suite_dataTexts.build(ctx)
    local mod = optionsNS.EditorRegistry.Module("dataTexts")
    local direct = assert(ctx.dataTextShell.topActions.more, "missing More button")
    local action
    if useDirect then
        mod.adapter.SetScope("bar42")
        action = direct
    else
        local section = "suite_dataTexts_bar42"
        local id = optionsNS.Meta("suite_dataTexts", "dataTexts", "bar42.remove", "action", section).controlId
        local destination, exact = mod.adapter.Redirect({ sectionId = section, controlId = id })
        assert(destination == "suite_dataTexts" and exact.sectionId == section, "old Remove bar target lost its scope")
        assert(ctx.entry._msuf2ResolveMissingSection(exact.sectionId))
        action = assert(registeredControls[exact.controlId], "old Remove bar target did not reveal the toolbar action")
        assert(action == direct, "the two deletion paths do not share the picker")
    end
    assert(mod.nav.Current() == "bar42" and action:IsVisible(), "deletion action did not land on bar 42")
    local open, dialog = optionsNS.OpenDeletePicker, optionsNS.Confirm
    local picker, accept
    optionsNS.OpenDeletePicker = function(...) picker = open(...) end
    optionsNS.Confirm = function(_, text, callback)
        assert(text:find("#42", 1, true), "the confirmation missed the selected bar")
        accept = callback
    end
    local anchored, remove = optionsNS.AnchoredContextMenu
    optionsNS.AnchoredContextMenu = function(owner, build)
        assert(owner == direct)
        build(nil, { CreateCheckbox = function() end, CreateButton = function(_, name, click)
            if name == "Delete bars" then remove = click end
        end })
    end
    action.scripts.OnClick(action)
    optionsNS.AnchoredContextMenu = anchored
    assert(remove and not picker, "More did not offer deletion")
    remove()
    assert(picker and picker.count == 1 and not accept, "old Remove bar action bypassed the shared picker")
    picker.apply.scripts.OnClick(picker.apply)
    assert(accept and S.Config("dataTexts").bar42Enabled, "the selected bar was deleted before confirmation")
    accept()
    optionsNS.OpenDeletePicker, optionsNS.Confirm = open, dialog
    for _, id in ipairs(Suite.DataTextBarIDs(S.Config("dataTexts"))) do assert(id ~= 42, "deleted bar remained in navigation") end
    assert(S.Config("dataTexts").bar1Width == saved.bar1Width, "deleting a bar changed another bar")
    Suite.DB.suite.modules.dataTexts, current = saved, previous
    end
end)()

-- Shell-first runs: a host with b:LazyCollapsibleSection (MSUF Menu2
-- InstallLazySection) whose sections build their content only when
-- W.EnsureSectionContent asks, open or not. Every page first shows each
-- accordion header as the eager build does (switch, "...", its place, the
-- collapsed summary, the title), then, once every section is ensured, holds
-- the same controls, bodies and refreshers. CDM's card stays eager.
;(function()
    local eager, previousEnsure, previous = W.PageBuilder, W.EnsureSectionContent, current
    local pending, lazy
    -- Every section gets a header, so its "..." takes its place there.
    local function Builder(ctx)
        local b = eager(ctx)
        local section = b.CollapsibleSection
        function b:CollapsibleSection(...)
            local body = section(self, ...)
            local entry = body._msuf2CollapsibleEntry
            entry.header = entry.header or Widget("SectionHeader")
            return body
        end
        if not lazy then return b end
        function b:LazyCollapsibleSection(id, title, height, defaultOpen, build, opts)
            opts = opts or {}
            local body = self:CollapsibleSection(id, title, height, defaultOpen)
            local entry = body._msuf2CollapsibleEntry
            if opts.shell then opts.shell(body, entry) end
            local built = false
            entry._msuf2EnsureContent = function()
                if not built then
                    built = true
                    build(body, entry)
                    if opts.onBuilt then opts.onBuilt(body) end
                end
                return true
            end
            if opts.eager then entry._msuf2EnsureContent() else pending[#pending + 1] = entry end
            return body
        end
        return b
    end
    W.EnsureSectionContent = function(section)
        local entry = section and (section._msuf2CollapsibleEntry or section)
        return not (entry and entry._msuf2EnsureContent) or entry._msuf2EnsureContent()
    end
    local function Headers(ctx)
        local parts = {}
        for _, body in ipairs(ctx.sections) do
            local entry = body._msuf2CollapsibleEntry
            -- Fixture widgets answer unknown fields with a function: read raw.
            parts[#parts + 1] = table.concat({ body.sectionId, tostring(rawget(body, "summary")),
                tostring(rawget(body, "headerSwitch") ~= nil),
                tostring(body._msufSuiteSectionReset ~= nil), tostring(entry._msuf2ColorSwatchReserve),
                tostring(entry.label and entry.label.text) }, "|")
        end
        table.sort(parts)
        return table.concat(parts, "\n")
    end
    local function Shape(ctx)
        local parts = { Headers(ctx) }
        for _, widget in ipairs(ctx.widgets) do
            local meta = rawget(widget, "meta") or {}
            parts[#parts + 1] = "w|" .. tostring(meta.controlId or meta.settingKey or rawget(widget, "label")) .. "|"
                .. tostring(rawget(widget, "rowKind"))
        end
        for _, body in ipairs(ctx.sections) do
            parts[#parts + 1] = "b|" .. body.sectionId .. "|" .. tostring(rawget(body, "finished")) .. "|"
                .. tostring(body:GetHeight()) .. "|" .. tostring(rawget(body, "colorShortcut") ~= nil)
        end
        table.sort(parts)
        return table.concat(parts, "\n")
    end
    local function Run(key, lazyHost)
        pending, lazy = {}, lazyHost
        W.PageBuilder = Builder
        local ctx = { key = key, width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
        ctx.entry = { sections = {} }
        current = ctx
        if key == "suite_dataTexts" then
            local state = optionsNS.DataTextPage.WorkspaceState()
            state.key, state.part = 2, "bar"
        end
        M.pages[key].build(ctx)
        W.ActivateFixedPreviews(ctx)
        for _, fn in ipairs(ctx.refreshers) do fn() end
        -- A shell is unfinished until its content is built (FinishBody).
        local headers, built = Headers(ctx), 0
        for _, entry in ipairs(pending) do
            if rawget(entry.body, "finished") then built = built + 1 end
        end
        if lazyHost and key == "suite_actionbars" then
            -- More resets all bar switches before a closed body has been built.
            local config, rule = S.Config("actionbars"), optionsNS.catalog.actionbars.rules.bar3Visibility
            local saved, anchored, reset = config.bar3Visibility, optionsNS.AnchoredContextMenu, nil
            config.bar3Visibility = rule.default == 1 and 2 or 1
            optionsNS.AnchoredContextMenu = function(owner, populate)
                populate(owner, { CreateButton = function(_, label, run)
                    if label == optionsNS.Tr("Reset bar switches") then reset = run end
                end })
            end
            local more = assert(optionsNS.EditorShell.Module("actionbars").nav.ui.topActions.more)
            more:GetScript("OnClick")(more)
            optionsNS.AnchoredContextMenu = anchored
            -- UX12 E5: the reset asks first, with a verb button (N10).
            local confirm, asked = optionsNS.Confirm, nil
            optionsNS.Confirm = function(_, _, onAccept, accept) asked = accept; onAccept() end
            assert(reset, "the Action Bars More menu lost its bar-switch reset")()
            optionsNS.Confirm = confirm
            assert(asked == optionsNS.Tr("Reset"), "Reset bar switches ran without asking first")
            assert(config.bar3Visibility == rule.default, "the Action Bars More menu did not reset visibility")
            config.bar3Visibility = saved
        end
        local i = 1
        while i <= #pending do
            pending[i]._msuf2EnsureContent()
            i = i + 1
        end
        -- Nested QoL category builders stay lazy in both fixture modes.
        for _, record in pairs(ctx.qualityOfLifeFeatureRows or {}) do
            if record.body then W.EnsureSectionContent(record.body) end
        end
        for _, fn in ipairs(ctx.refreshers) do fn() end
        return ctx, headers, #pending, built
    end
    -- The client as the first page build saw it (later steps narrowed C_CVar).
    local meterLoadError, cvar = S.states.damageMeter.error, C_CVar
    S.states.damageMeter.error, MapkoSkin, C_CVar = nil, skin, { GetCVar = function() return nil end }
    for _, key in ipairs(expected) do
        local eagerCtx, eagerHeaders = Run(key, false)
        local lazyCtx, headers, closed, built = Run(key, true)
        assert(headers == eagerHeaders, key .. ": a section shell lost a header part:\n" .. headers .. "\n--- eager\n" .. eagerHeaders)
        assert(Shape(lazyCtx) == Shape(eagerCtx), key .. ": ensured lazy sections differ from the eager build")
        assert(#lazyCtx.refreshers == #eagerCtx.refreshers, key .. ": lazy sections changed the page refreshers")
        -- (The CDM homes page is a direct editor: only the docked page has outer accordions.)
        if key == "suite_qualityOfLife" or key == "suite_cooldownManager" and not cdmHomes then
            assert(closed > 0 and built == 0, key .. ": a closed accordion built its section content")
        else
            assert(closed == 0, key .. ": the direct editor unexpectedly built outer accordions")
        end
    end
    S.states.damageMeter.error, MapkoSkin, C_CVar = meterLoadError, nil, cvar
    W.PageBuilder, W.EnsureSectionContent, current = eager, previousEnsure, previous
end)()

-- The new focus switch remains independent of dropdown dimming and uses the
-- same dynamic one-column height path in a narrow host menu.
;(function()
    local previous, previousSkin, rows = current, MapkoSkin, W.SettingsRows
    local captured
    local ctx = { key = "suite_skin", width = 360, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
    W.SettingsRows = function(context, parent, spec)
        local grid = rows(context, parent, spec)
        for _, row in ipairs(spec.rows) do
            if row.id == "theme.windowFocusDimming" then
                captured = { parent = parent, spec = spec, grid = grid, row = row }
            end
        end
        return grid
    end
    current, MapkoSkin = ctx, skin
    M.pages.suite_skin.build(ctx)
    local nav = optionsNS.EditorRegistry.Module("skinning").nav
    assert(nav.Reveal("skin:theme.windowFocusDimming", { quiet = true }), "Skinning cannot open its focus switch")
    W.SettingsRows = rows
    assert(captured and captured.spec.columns == 1 and captured.spec.width < 520,
        "narrow Skinning menu omitted the focus switch or retained a two-column grid")
    assert(captured.parent:IsVisible() and captured.grid.bottomY < 0
        and captured.parent:GetHeight() >= -captured.grid.bottomY,
        "the narrow Skinning inspector clipped the focus switch")
    local saved, dropdown = skin.DB.theme.windowFocusDimming, skin.DB.theme.dropdownDimming
    skin.DB.theme.windowFocusDimming = nil
    assert(captured.row.get(), "old profiles did not default to window focus dimming")
    captured.row.set(false)
    assert(captured.row.get() == false and skin.DB.theme.dropdownDimming == dropdown,
        "window focus switch did not disable independently of dropdown dimming")
    assert(optionsNS.EditorRegistry.Module("skinning").rows.Reset({ "skin:theme.windowFocusDimming" }),
        "window focus switch did not participate in section reset")
    assert(captured.row.get() and skin.DB.theme.windowFocusDimming == true
        and skin.DB.theme.dropdownDimming == dropdown, "window focus reset did not restore its default")
    skin.DB.theme.windowFocusDimming = saved
    current, MapkoSkin = previous, previousSkin
end)()

print("Suite options menu: navigation, page and section reset, no inline Suite colors, color shortcuts and global Colors, per-bar/window keys, gating and locale isolation passed")
