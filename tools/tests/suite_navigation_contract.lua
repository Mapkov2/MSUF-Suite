-- Suite navigation availability, dashboard overview, first-run order and
-- /msuite routing after the redundant Suite Modules page was removed.
local root = assert(arg[1], "repository root required")
local hostRoot = arg[2] ~= "-" and arg[2] or nil
local flavor = arg[3] or "Mainline"
securecallfunction = function(callback, ...) return callback(...) end
hooksecurefunc = function(target, name, callback)
    local original = assert(target[name])
    target[name] = function(...)
        local results = { original(...) }
        callback(...)
        return unpack(results)
    end
end

local function Frame(kind)
    local f = { kind = kind, shown = true, scripts = {}, points = {}, text = "", width = 100, height = 20, enabled = true }
    return setmetatable(f, { __index = function(_, key)
        if key == "mirror" or type(key) == "string" and key:sub(1, 1) == "_" then return nil end
        return function() end
    end })
end
local fonts, buttons = {}, {}
local function Widget(kind)
    local w = Frame(kind)
    function w:SetShown(v) self.shown = v and true or false end
    function w:Show() self.shown = true end
    function w:Hide()
        local shown = self.shown
        self.shown = false
        if shown and self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function w:IsShown() return self.shown end
    function w:GetParent() return self.parent end
    function w:SetText(t) self.text = t end
    function w:GetText() return self.text end
    function w:SetWidth(v) self.width = v end
    function w:GetWidth() return self.width end
    function w:SetHeight(v) self.height = v end
    function w:GetHeight() return self.height end
    function w:SetScrollChild(child) self.child = child end
    function w:GetScrollChild() return self.child end
    function w:SetSize(a, b) self.width, self.height = a, b end
    function w:ClearAllPoints() self.points = {} end
    function w:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function w:GetStringHeight() return 14 end
    function w:GetStringWidth() return 0 end
    function w:SetScale(value) self.scale = value end
    function w:GetScale() return rawget(self, "scale") or 1 end
    function w:GetEffectiveScale() return 1 end
    function w:GetFrameLevel() return rawget(self, "level") or 1 end
    function w:SetFrameLevel(value) self.level = value end
    function w:SetScript(name, fn) self.scripts[name] = fn end
    function w:HookScript(name, fn)
        local prev = self.scripts[name]
        self.scripts[name] = function(...)
            if prev then prev(...) end
            fn(...)
        end
    end
    function w:GetScript(name) return self.scripts[name] end
    function w:SetEnabled(v) self.enabled = v and true or false end
    function w:SetAlpha(v) self.alpha = v end
    function w:SetValue(v) self.value = v end
    function w:GetValue() return self.value end
    function w:CreateTexture() return Widget("Texture") end
    function w:CreateFontString()
        local fs = Widget("FontString")
        fs.parent = self
        return fs
    end
    function w:CreateMaskTexture() return Widget("MaskTexture") end
    function w:CreateLine() return Widget("Line") end
    return w
end
CreateFrame = function(kind, name, parent, template)
    local widget = Widget(kind)
    widget.parent = parent
    if template == "OptionsSliderTemplate" then widget.Low, widget.High, widget.Text = Widget("F"), Widget("F"), Widget("F") end
    if template == "ScrollFrameTemplate" then widget.ScrollBar = Widget("EventFrame") end
    if name then _G[name] = widget end
    return widget
end

GameTooltip = setmetatable({}, { __index = function() return function() end end })
EditModeManagerFrame = { CanEnterEditMode = function() return false end }
UnitClass = function() return nil end
UnitIsPlayer = function() return false end
GetZoneText = function() return "" end
GetGameTime = function() return 12, 34 end
GetCVarBool = function() return false end
IsInInstance = function() return false, "none" end
C_Texture = { GetAtlasInfo = function() return nil end }
C_Map = { GetBestMapForUnit = function() return nil end }
C_EventUtils = { IsEventValid = function(event)
    return event == "UNIT_COMBAT" or event == "COMBAT_TEXT_UPDATE" or event == "PLAYER_XP_UPDATE"
end }
IsShiftKeyDown, IsControlKeyDown = function() return false end, function() return false end
GetCurrentKeyBoardFocus = function() return nil end
time = os.time
TimeUtil = { BetterDate = function(format) return format end }
SlashCmdList = {}
local loggedIn, combat = false, false
IsLoggedIn = function() return loggedIn end
InCombatLockdown = function() return combat end
do local now = 0 GetTimePreciseSec = function() now = now + 1 return now end end
UnitAffectingCombat = function() return combat end
LoggingCombat = function() return false end
GetInstanceInfo = function() return "outside", "none", 0 end
GetLocale = function() return "enUS" end
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
IsMacClient = function() return false end
C_SpecializationInfo = { GetSpecialization = function() return nil end }
WOW_PROJECT_ID, WOW_PROJECT_MAINLINE = 1, 1
GameEvent = flavor == "Forever" and { RegisterCamelotEvents = function() end } or nil
EventRegistry = { RegisterCallback = function() end, TriggerEvent = function() end }
GameFontHighlightSmall = {}
UIParent = Widget("UIParent")
UISpecialFrames = {}
ReloadUI = function() end
YES, NO = "Yes", "No"
C_CVar = { GetCVar = function() return nil end }
SecureHandlerExecute, SecureHandlerSetFrameRef, RegisterStateDriver = function() end, function() end, function() end
C_DamageMeter = { GetCombatSessionFromType = function() end }
C_SpellBook = {}
Enum = { DamageMeterType = { DamageDone = 0 } }
Minimap = { SetMaskTexture = function() end }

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
-- AddOns a step marks missing do not exist; disabled ones exist but are off.
local missing, disabled, metadataReads = { MapkoSkin = true }, {}, 0
UnitGUID = function() return "Player-Test" end
C_AddOns = {
    IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
    DoesAddOnExist = function(name) return not missing[name] end,
    GetAddOnEnableState = function(name) return disabled[name] and 0 or 2 end,
    GetAddOnMetadata = function(name, field)
        metadataReads = metadataReads + 1
        return name == "MSUF_Suite" and field == "Version" and "1.0-test" or nil
    end,
    LoadAddOn = function(name)
        if name == "MSUF_Suite_Options" then
            loaded[name] = true
            optionsNS = {}
            LoadTOC(name, optionsNS)
            return true
        end
        return false, "MISSING"
    end,
}

-- Main MSUF host shape (no MSUF.Client); the locale table returns English.
local L = setmetatable({}, { __index = function(_, k) return k end })
MSUF_NS = { L = L, GetEffectiveLocale = function() return "enUS" end }
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
Support.InstallEditorLoader(C_AddOns, LoadTOC)
Support.LoadBossTargetIndicator(root, MSUF_NS)
local dialogs = Support.StaticPopups()

-- Menu2 public surface
local M, W, T = {}, {}, {}
MSUF2 = M
local historyWrites, opened = 0, {}
MSUF2_Open = function(page) opened[#opened + 1] = page end
M.RegisterHistoryProvider = function() return true end
M.RunWithHistory = function(_, _, fn) historyWrites = historyWrites + 1; return fn() end
M.Widgets, M.Theme = W, T
T.ApplyMenuFont = function(label, _, role) label.fontRole = role end
T.StyleFontString = function(label, color, _, role) label.fontColor, label.fontRole = color, role end
T.ApplyButtonRole = function(button, role) button.role = role end
T.SkinSuccessButton = function(button) return T.ApplyButtonRole(button, "success") end
M.pages = {}
M.Tr = function(text) return L[text] end
T.colors = { muted = { .6, .7, .8 }, text = { .9, .9, .9 }, dim = {}, accent = { .23, .51, .96 }, title = { 1, 1, 1 } }
T.navIconGrid = { home = { 0, 0 }, gameplay = { 7, 1 } }
T.navIconColors = { home = { 1 }, gameplay = { 2 }, profiles = { 3 } }
T.Font = function(parent, _, text)
    local fs = Widget("FontString")
    fs.text, fs.parent = text, parent
    fonts[#fonts + 1] = fs
    return fs
end
T.Button = function(parent, text)
    local b = Widget("Button")
    b.text, b.label, b.parent = text, text, parent
    -- Public buttons expose their FontString through the Menu2 adapter.
    b._msuf2Label = Widget("FontString")
    b._msuf2Label:SetText(text)
    function b:SetActive(active) self._msuf2Active = active == true end
    buttons[#buttons + 1] = b
    return b
end
T.Panel = function() return Widget("Panel") end
M.navItems = {
    { key = "home", label = "Dashboard" },
    { title = "Frames", id = "frames" }, { key = "uf_player", label = "Unitframes", group = "frames" },
    { title = "Combat", id = "combat" }, { title = "Interface", id = "interface" },
    { title = "Style", id = "style" }, { key = "opt_colors", label = "Colors", group = "style" },
    { title = "General", id = "general" }, { key = "gameplay", label = "Gameplay", group = "general" },
    { key = "opt_misc", label = "Miscellaneous", group = "general" },
    { key = "profiles", label = "Profiles", group = "general" },
}
M.navPrimaryForKey = { home = "home" }
M.ALIASES = {}
M.RegisterPage = function(key, spec) M.pages[key] = spec end
M.ControlMeta = function(page, _, path, classification, exact)
    local meta = { controlId = "menu2." .. page .. "." .. path, classification = classification }
    for k, v in pairs(exact or {}) do meta[k] = v end
    return meta
end
local controls = {}
M.RegisterControlMetadata = function(widget, meta) if meta and meta.controlId then controls[meta.controlId] = widget end end
M.SelectPage = function(key) M.selectedPage = key end
M.AddTooltip = function() end
local current
M.TrackRefresh = function(ctx, fn) ctx.refreshers[#ctx.refreshers + 1] = fn end
M.RequestRefresh = function()
    if current then for _, fn in ipairs(current.refreshers) do fn() end end
end
local function Bind(ctx, widget, get, set, meta, label)
    widget.get, widget.set, widget.meta, widget.label = get, set, meta, label
    ctx.widgets[#ctx.widgets + 1] = widget
    return widget
end
M.BindBoolWidget = function(ctx, widget, get, set, meta) return Bind(ctx, widget, get, set, meta, widget.label) end
M.BindDropdownAt = function(ctx, _, label, _, _, _, _, get, set, meta)
    return Bind(ctx, Widget("Dropdown"), get, set, meta, label)
end
W.SwitchAt = function(parent, label)
    local switch = CreateFrame("CheckButton", nil, parent)
    switch.text = T.Font(switch, nil, label)
    return switch
end
M.BindSwitchAt = function(ctx, _, label, _, _, _, get, set, meta) return Bind(ctx, Widget("Switch"), get, set, meta, label) end
M.BindSliderAt = function(ctx, _, label, _, _, _, _, _, _, get, set) return Bind(ctx, Widget("Slider"), get, set, nil, label) end
M.BindTextInputAt = function(ctx, _, label, _, _, _, get, set, _, meta) return Bind(ctx, Widget("EditBox"), get, set, meta, label) end
W.SectionSwitch = function(section, label) local s = Widget("Switch"); s.label = label; section.headerSwitch = s; return s end
W.SetControlEnabled = function(widget, enabled) widget.enabled = enabled and true or false end
W.SettingsRows = function(ctx, parent, spec)
    local list, y = {}, spec.y
    for _, row in ipairs(spec.rows) do
        local widget = Bind(ctx, Widget(row.kind), row.get, row.set, row, row.label)
        widget.parent = parent
        list[row.id] = widget
        y = y - 40
    end
    return { controls = list, bottomY = y }
end
W.PageBuilder = function(ctx, opts)
    local b = { width = ctx.width, y = -12 - (opts and opts.topInset or 0) }
    function b:Header() ctx.headers = (ctx.headers or 0) + 1 end
    function b:CollapsibleSection(id, title, _, open)
        local body = Widget("Section")
        body.sectionId, body.title, body.open = id, title, open
        body._msuf2Width = ctx.width
        body._msuf2CollapsibleEntry = {}
        ctx.sections[#ctx.sections + 1] = body
        b.y = b.y - 40
        return body
    end
    function b:FinishSection(body) body.finished = true end
    return b
end

-- Use the actual Menu2 reset dispatcher and provider on the current host.
local function LoadHostResets()
    local menuPath, profile = hostRoot .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/", {}
    function M.EnsureDB() return profile end
    function M.WordList(words)
        local list = {}
        for word in words:gmatch("%S+") do list[#list + 1] = word end
        return list
    end
    function M.KeySet(...)
        local keys = {}
        for i = 1, select("#", ...) do keys[select(i, ...)] = true end
        return keys
    end
    function M.KeySetFromWords(words) return M.KeySet(unpack(M.WordList(words))) end
    M.ApplyService = {}
    M.BlockCombatAction = InCombatLockdown
    M.ShowConfigCombatLockMessage = function() end
    M.SyncExternalHistoryState = function() end
    M.TranslatedHistoryLabel = function(label) return label end
    MSUF_NS.MSUF2 = M
    MSUF_NS.HostAPIPlayerInCombat = InCombatLockdown
    MSUF_NS.RunHostAPIStep = function(_, step, ...) return true, step(...) end
    assert(loadfile(menuPath .. "MSUF_Menu2_Bindings_Reset.lua"))("MidnightSimpleUnitFrames_Options", MSUF_NS)
    assert(loadfile(menuPath .. "MSUF_Menu2_PageResetProviders.lua"))("MidnightSimpleUnitFrames_Options", MSUF_NS)
end
if hostRoot then LoadHostResets() end

-- Boot the core as the client would, then attach the menu.
LoadTOC("MSUF_Suite", {})
local Suite = assert(MSUFSuite)
local S = Suite.Suite
Suite.Database.Initialize(nil)
S.Start()
assert(Suite.Menu.Attach() and Suite.Menu.attached == true, "suite menu did not attach")
local P = assert(optionsNS)

------------------------------------------------------------------ navigation
local function NavShape()
    local out = {}
    for _, item in ipairs(M.navItems) do
        out[#out + 1] = item.key and (item.key .. "@" .. tostring(item.group)) or ("#" .. tostring(item.id))
    end
    return table.concat(out, " ")
end
assert(not NavShape():find("suite_planningTools", 1, true) and M.pages.suite_planningTools == nil
    and M.ALIASES.suite_planningTools == "suite_hud",
    "Adventure planner must resolve to HUD without its own navigation row")
assert(NavShape():find("#general gameplay@general suite_qualityOfLife@general"
    .. " suite_devMode@general opt_misc@general", 1, true),
    "Quality of Life order differs in General: " .. NavShape())
-- The Macros page was cut (owner, 2026-12-19); consumable macros live in Quality of Life.
assert(not NavShape():find("suite_macros", 1, true) and M.pages.suite_macros == nil,
    "the removed Macros page is still reachable")
local rows = {}
for _, item in ipairs(M.navItems) do if item.key then rows[item.key] = item end end
assert(rows.suite_modules == nil and M.pages.suite_modules == nil and M.ALIASES.suite_modules == nil,
    "the removed Suite Modules page is still reachable")
assert(M.PageHasReset("suite_bags") == true and M.PageHasReset("suite_skin") == true,
    "module pages lost Reset page")

------------------------------------------------------------------ availability and unavailable pages
do
    local notice = "Turned off in the game's AddOns list."
    local pageNotice = "%s is turned off in the game's AddOns list.\nTurn it on there: game menu \226\128\186 AddOns."
    local addonForPage = {
        suite_bags = "MSUF_Suite_Bags", suite_qualityOfLife = "MSUF_Suite_QualityOfLife",
        suite_hud = "MSUF_Suite_HUD", suite_skin = "MSUF_Suite_Skin",
        suite_nameplates = "MSUF_Suite_Nameplates", suite_minimap = "MSUF_Suite_Minimap",
        suite_actionbars = "MSUF_Suite_ActionBars", suite_chat = "MSUF_Suite_Chat",
        suite_dataTexts = "MSUF_Suite_DataTexts", suite_damageMeter = "MSUF_Suite_DamageMeter",
        suite_cooldownManager = "MSUF_Suite_CooldownManager", suite_buffReminders = "MSUF_Suite_BuffReminders",
    }
    for key, addon in pairs(addonForPage) do
        local owners = { [addon] = true }
        for _, id in ipairs(Suite.SuiteOrder) do
            local spec = P.catalog[id]
            if (P.QoLOwners.PageFor(id) or spec.page) == key then owners[spec.addon] = true end
        end
        for _, state in ipairs({ disabled, missing }) do
            local prior = {}
            for owner in pairs(owners) do prior[owner] = state[owner] end
            state[addon] = true
            local shared = false
            for owner in pairs(owners) do if owner ~= addon then shared = true end end
            if shared then
                local _, reason = rows[key].availability()
                -- HUD resets the tab it shows; its first tab, All HUD, has none (checked with the HUD tabs below).
                assert(reason ~= notice and (key == "suite_hud" or M.PageHasReset(key)),
                    key .. ": styling disabled independent helper tools")
            end
            -- A shared page is unavailable only when every owning AddOn is.
            for owner in pairs(owners) do state[owner] = true end
            local ok, reason, hide = rows[key].availability()
            assert(ok == false and reason == notice and not hide, key .. ": unavailable row must stay grey and clickable")
            local before, buttonsBefore = #fonts, #buttons
            local ctx = { key = key, width = 720, wrapper = Widget("Page"), refreshers = {}, widgets = {}, sections = {} }
            function ctx:SetContentHeight(value) self.height = value end
            M.pages[key].build(ctx)
            -- Skinning maintenance and graphics recovery need no module AddOn.
            local graphics = key == "suite_qualityOfLife"
            local actions = (key == "suite_skin" or graphics) and 2 or 0
            if graphics then
                assert(ctx.height > 98 and #ctx.sections == 1
                    and ctx.sections[1].sectionId == "suite_qualityOfLife_graphics_performance",
                    "disabled QoL lost its graphics recovery accordion")
            else
                assert(ctx.height == (actions > 0 and 158 or 98), key .. ": notice has no content height: "
                    .. tostring(ctx.height))
            end
            local shown = fonts[before + 1]
            assert(shown and shown.text == pageNotice:format(rows[key].label) and shown.parent == ctx.wrapper,
                key .. ": unavailable page must show the AddOn notice first")
            -- "Reload" comes first and stays hidden until the AddOn is turned on.
            local reload = buttons[buttonsBefore + 1]
            assert(#buttons - buttonsBefore == actions + 1 and reload.label == "Reload" and reload.parent == ctx.wrapper
                and reload.shown == false, key .. ": unavailable page shows the wrong actions")
            for index = buttonsBefore + 2, #buttons do
                if graphics then
                    assert(buttons[index].parent == ctx.sections[1] and (buttons[index].label == "Apply graphics preset"
                        or buttons[index].label == "Restore previous graphics settings"), "disabled QoL shows another action")
                else
                    assert(buttons[index].parent == ctx.wrapper and (buttons[index].label == "Save setup as\226\128\166"
                        or buttons[index].label == "Restore chat colors"), key .. ": unavailable page shows another action")
                end
            end
            assert((graphics and #ctx.widgets == 4) or (#ctx.widgets == 0 and #ctx.sections == 0),
                key .. ": unavailable page built module settings")
            assert(not M.PageHasReset(key) and not M.ResetPageToDefaults(key), key .. ": unavailable page can reset settings")
            for owner in pairs(owners) do state[owner] = prior[owner] end
        end
    end
    -- Notice history belongs to the shared runtime, independently of QoL.
    do
        local spec = assert(P.catalog.notificationHistory)
        assert(spec.page == "suite_qualityOfLife" and spec.addon == "MSUF_Suite_Modules",
            "notice history must retain its shared runtime owner on the QoL page")
        local history = S.Config("notificationHistory")
        local wasEnabled, wasLoaded = history.enabled, loaded[spec.addon]
        history.enabled, loaded[spec.addon] = true, true
        for _, state in ipairs({ disabled, missing }) do
            local priorQoL, priorRuntime = state.MSUF_Suite_QualityOfLife, state[spec.addon]
            state.MSUF_Suite_QualityOfLife, state[spec.addon] = true, nil
            local ok, reason, hide = rows.suite_qualityOfLife.availability()
            assert(ok == true and reason ~= notice and not hide and M.PageHasReset("suite_qualityOfLife"),
                "enabled notice history must keep QoL reachable while its other owner is unavailable")
            state.MSUF_Suite_QualityOfLife, state[spec.addon] = priorQoL, priorRuntime
        end
        history.enabled, loaded[spec.addon] = wasEnabled, wasLoaded
    end
    -- A menu-disabled load-on-demand module still exposes the switch that
    -- turns it back on. Only the rail is dimmed, and missing runtime code is
    -- never mistaken for an active module.
    local helperStates = {}
    for id in pairs(P.OwnedTools) do
        if P.catalog[id].page == "suite_bags" then
            helperStates[id] = S.Config(id).enabled
            S.Config(id).enabled = false
        end
    end
    local wasEnabled, wasLoaded = S.Config("bags").enabled, loaded.MSUF_Suite_Bags
    S.Config("bags").enabled, loaded.MSUF_Suite_Bags = false, nil
    assert(rows.suite_bags.availability() == false, "Frame Basics off does not dim the rail")
    -- The page is the shared editor shell (pattern v2): its pinned global part's switch is
    -- the module's enabled setting, so a dormant module is turned on from its page.
    local bagsEditor = assert(P.EditorRegistry.Get("bags"), "the Bags page has no editor registry")
    assert(M.pages.suite_bags and bagsEditor.PresenceFor(bagsEditor.Part("window"))[1] == "enabled"
        and M.PageHasReset("suite_bags"), "dormant module cannot be configured")
    S.Config("bags").enabled = true
    assert(rows.suite_bags.availability() == true, "the rail marked an enabled dormant module Off")
    loaded.MSUF_Suite_Bags = true
    assert(rows.suite_bags.availability() == true, "loaded enabled module stays grey")
    S.Config("bags").enabled = false
    assert(rows.suite_bags.availability() == false, "loaded module ignores its Frame Basics switch")
    S.Config("bags").enabled, loaded.MSUF_Suite_Bags = wasEnabled, wasLoaded
    for id, enabled in pairs(helperStates) do S.Config(id).enabled = enabled end

    -- A multi-module destination stays active while any of its modules is on.
    local states = {}
    for _, id in ipairs(Suite.SuiteOrder) do
        if (P.QoLOwners.PageFor(id) or P.catalog[id].page) == "suite_hud" then
            states[id] = S.Config(id).enabled
            S.Config(id).enabled = false
        end
    end
    local wasRuntimeLoaded, wasCharacterLoaded = loaded.MSUF_Suite_HUD, loaded.MSUF_Suite_CharacterPanel
    loaded.MSUF_Suite_HUD = true
    assert(rows.suite_hud.availability() == false, "fully disabled HUD appears active")
    S.Config("afkScreen").enabled = true
    assert(rows.suite_hud.availability() == true, "one enabled HUD module must keep its destination active")
    S.Config("afkScreen").enabled = false
    S.Config("characterPanel").enabled, loaded.MSUF_Suite_CharacterPanel = true, true
    assert(rows.suite_hud.availability() == true, "the Character Panel module must keep its HUD destination active")
    for id, enabled in pairs(states) do S.Config(id).enabled = enabled end
    loaded.MSUF_Suite_HUD, loaded.MSUF_Suite_CharacterPanel = wasRuntimeLoaded, wasCharacterLoaded
    -- Catalog ownership includes every QoL feature, including those added
    -- after the older page-reset list was written.
    local qolStates, wasQolLoaded = {}, loaded.MSUF_Suite_QualityOfLife
    for _, id in ipairs(Suite.SuiteOrder) do
        if (P.QoLOwners.PageFor(id) or P.catalog[id].page) == "suite_qualityOfLife" then
            qolStates[id] = S.Config(id).enabled
            S.Config(id).enabled = false
        end
    end
    loaded.MSUF_Suite_QualityOfLife = true
    assert(rows.suite_qualityOfLife.availability() == false, "fully disabled QoL appears active")
    S.Config("actionTracker").enabled = true
    assert(rows.suite_qualityOfLife.availability() == true, "sole active QoL feature is missing from availability")
    for id, enabled in pairs(qolStates) do S.Config(id).enabled = enabled end
    loaded.MSUF_Suite_QualityOfLife = wasQolLoaded
    local wasSkinEnabled, wasSkinLoaded = Suite.Skin.enabled, loaded.MSUF_Suite_Skin
    Suite.Skin.enabled, loaded.MSUF_Suite_Skin = false, true
    assert(rows.suite_skin.availability() == false, "Skinning ignores its master switch")
    Suite.Skin.enabled = true
    assert(rows.suite_skin.availability() == true, "enabled Skinning stays grey")
    Suite.Skin.enabled, loaded.MSUF_Suite_Skin = wasSkinEnabled, wasSkinLoaded
end

------------------------------------------------------------------ HUD toolbar reset
local visibleFlightModule = flavor == "Forever" and "flightTimer" or "skyriding"
local hiddenFlightModule = flavor == "Forever" and "skyriding" or "flightTimer"
local hudTabs = {
    { id = "objectives", label = "Quest tracker", modules = { "objectives" } },
    { id = "announcements", label = "Announcements", modules = { "announcements" } },
    { id = "afkScreen", label = "AFK screen", modules = { "afkScreen" } },
    { id = "characterPanel", label = "Character", modules = { "characterPanel" } },
    -- The additional displays are tabs of their own on the pattern v2 page (Pages/HUD/HUDRegistry.lua).
    { id = "xpBar", label = "Experience bar", modules = { "xpBar" } },
    { id = visibleFlightModule, label = flavor == "Forever" and "Flight timer" or "Skyriding",
        modules = { visibleFlightModule } },
    { id = "lootToastFilter", label = "Loot notice", modules = { "lootToastFilter" } },
}
local hudSettings = {
    afkScreen = { key = "layout", value = 3 },
    objectives = { key = "width", value = 345 },
    announcements = { key = "duration", value = 6 },
    characterPanel = { key = "reputationBarHeight", value = 6 },
    xpBar = { key = "width", value = 445 },
    skyriding = { key = "x", value = 36 },
    flightTimer = { key = "width", value = 400 },
    lootToastFilter = { key = "minQuality", value = 2 },
}
if P.catalog.reputationBar then hudSettings.reputationBar = { key = "factionID", value = 76 } end

local attachShell = P.EditorShell.Attach
local function BuildHUD()
    local ctx = { key = "suite_hud", width = 720, wrapper = Widget("Page"), refreshers = {}, widgets = {}, sections = {} }
    function ctx:SetContentHeight(value) self.height = value end
    local pageBuilder, preview = W.PageBuilder, P.HUDPreview.Build
    W.PageBuilder = function(pageCtx)
        local builder = pageBuilder(pageCtx)
        function builder:Section(title, height)
            local body = Widget("Section")
            body.title = Widget("FontString")
            body.title:SetText(title)
            body._msuf2Width = pageCtx.width
            body:SetHeight(height)
            return body
        end
        return builder
    end
    P.HUDPreview.Build = function() return { Select = function() end, canvas = Widget("Frame") } end
    -- AFK attaches its own controls to the shell and the preview's parent.
    P.EditorShell.Attach = function(_, spec)
        local shell = { body = spec.body, module = spec.module, Layout = function() end }
        if spec.module == "afkScreen" then
            shell.elementPanel, shell.inspector = Widget("Frame"), Widget("Frame")
            shell.preview = spec.preview(shell, spec.body)
        end
        return shell
    end
    M.pages.suite_hud.build(ctx)
    local workspace = assert(P.HUDMenu.ui, "the HUD page has no tabs")
    assert(workspace.selected == "all" and not M.PageHasReset("suite_hud"), "HUD did not open on All HUD")
    workspace.selector = { set = function(id) P.HUDMenu.Choose(workspace, id) end }
    workspace.selector.set("characterPanel")
    workspace.selector.set("afkScreen")
    workspace.selector.set("objectives")
    W.PageBuilder, P.HUDPreview.Build = pageBuilder, preview
    return workspace
end

local function CheckHUDReset(workspace, tab, alternateTab, skin)
    local hasScopedWarning = type(M.BuildScopedPageResetWarning) == "function"
    local capturesScope = not hostRoot or hasScopedWarning
    local target = alternateTab and not capturesScope and alternateTab or tab
    for id, setting in pairs(hudSettings) do S.Config(id)[setting.key] = setting.value end
    local afkEnabled = S.Config("afkScreen").enabled
    local resetCalls, expectedModules = {}, {}
    for _, id in ipairs(target.modules) do expectedModules[id] = true end
    local reset = S.Reset
    S.Reset = function(id)
        resetCalls[#resetCalls + 1] = id
        return reset(id)
    end
    skin.DB.characterDetails.view, skin.DB.characterStats.diminishingReturns = "list", false
    local historyBefore = historyWrites
    workspace.selector.set(tab.id)
    assert(workspace.selected == tab.id and M.PageHasReset("suite_hud"), "HUD selector did not activate " .. tab.label)
    if hasScopedWarning then
        local tooltip = assert(M.BuildScopedPageResetWarning("suite_hud"))
        assert(tooltip:find(tab.label, 1, true), "Reset page tooltip did not name " .. tab.label)
        for _, sibling in ipairs(hudTabs) do
            assert(sibling == tab or not tooltip:find(sibling.label, 1, true), "Reset page tooltip names " .. sibling.label)
        end
    end
    if alternateTab then
        assert(M.ShowPageResetConfirm("suite_hud"), "HUD reset did not ask to confirm")
        local prompt = assert(dialogs.Last("GENERIC_CONFIRMATION"))
        if capturesScope then
            assert(prompt.text:find(tab.label, 1, true), "confirmation did not name " .. tab.label)
        else
            assert(prompt.text == "Reset page", "legacy provider confirmation must not promise a fixed tab")
        end
        assert(#resetCalls == 0 and historyWrites == historyBefore, "HUD settings changed before confirming")
        workspace.selector.set(alternateTab.id)
        dialogs.Accept(prompt)
    else
        assert(M.ResetPageToDefaults("suite_hud"), "HUD toolbar could not reset " .. tab.label)
    end
    S.Reset = reset
    assert(#resetCalls == #target.modules, tab.label .. " reset touched settings from another HUD tab")
    for _, id in ipairs(resetCalls) do assert(expectedModules[id], tab.label .. " reset touched " .. id) end
    for id, setting in pairs(hudSettings) do
        local expected = expectedModules[id] and P.catalog[id].rules[setting.key].default or setting.value
        assert(S.Config(id)[setting.key] == expected, tab.label .. " reset wrote the wrong value for " .. id)
    end
    local character = target.id == "characterPanel"
    assert(skin.DB.characterDetails.view == (character and "modern" or "list")
        and skin.DB.characterStats.diminishingReturns == character, tab.label .. " reset crossed the Character Panel skin scope")
    assert(S.Config("afkScreen").enabled == afkEnabled, "HUD reset changed the enabled state")
    assert(historyWrites == historyBefore + 1, tab.label .. " reset should record one history entry")
end

do
    assert(P.pageResetMode == (hostRoot and "provider" or "legacy"), "HUD reset test did not use the requested host")
    local skin = {
        addonName = "MSUF_Suite_Skin", Theme = {}, DB = { characterDetails = {}, characterStats = {} },
        Database = { CreateFactoryProfile = function()
            return { characterDetails = { view = "modern" }, characterStats = { diminishingReturns = true } }
        end },
        Adapters = { ApplyAll = function() end }, Registry = { NotifyListeners = function() end },
    }
    local workspace = BuildHUD()
    assert(Suite.Client.flavor == flavor, "HUD reset test did not use the requested client")
    assert(P.Available(visibleFlightModule) and not P.Available(hiddenFlightModule),
        "Additional displays needs one visible and one hidden flight module")
    local oldSkin, engineLoad = MapkoSkin, Suite.Skin.EnsureEngine
    local loads = 0
    Suite.Skin.EnsureEngine = function()
        loads = loads + 1
        MapkoSkin = skin
        return true
    end
    for _, tab in ipairs(hudTabs) do
        local before = loads
        CheckHUDReset(workspace, tab, nil, skin)
        assert(loads - before == (tab.id == "characterPanel" and 1 or 0),
            tab.label .. " reset loaded the Character Panel skin outside its scope")
    end
    CheckHUDReset(workspace, hudTabs[3], hudTabs[1], skin)
    CheckHUDReset(workspace, hudTabs[5], hudTabs[1], skin)

    workspace.selector.set("characterPanel")
    local characterSetting = hudSettings.characterPanel
    local wasDisabled = disabled.MSUF_Suite_Skin
    disabled.MSUF_Suite_Skin = true
    skin.DB.characterDetails.view = "list"
    S.Config("characterPanel")[characterSetting.key] = characterSetting.value
    assert(M.ResetPageToDefaults("suite_hud"), "disabled Skin addon prevented Character Panel reset")
    assert(S.Config("characterPanel")[characterSetting.key] == P.catalog.characterPanel.rules[characterSetting.key].default
        and skin.DB.characterDetails.view == "list", "Character Panel reset changed the disabled skin")
    disabled.MSUF_Suite_Skin = wasDisabled

    MapkoSkin = nil
    Suite.Skin.EnsureEngine = function() return false end
    S.Config("characterPanel")[characterSetting.key] = characterSetting.value
    local historyBefore = historyWrites
    assert(not M.ResetPageToDefaults("suite_hud") and historyWrites == historyBefore
        and S.Config("characterPanel")[characterSetting.key] == characterSetting.value,
        "failure to load the Character Panel skin started a partial reset")

    MapkoSkin, Suite.Skin.EnsureEngine = oldSkin, engineLoad
    P.EditorShell.Attach = attachShell
end

------------------------------------------------------------------ overview API
do
    local count, total = 0, 0
    for _, id in ipairs(S.order) do
        local spec = S.catalog[id]
        if not (spec and (spec.settingsOnly or spec.available and not spec.available())) then
            total = total + 1
            if S.Config(id).enabled then count = count + 1 end
        end
    end
    Suite.RootDB.installation = nil
    local first = assert(Suite.GetOverview())
    -- Shapes holds settings only, and unavailable client modules do not count.
    assert(first.version == "1.0-test" and first.total == total and first.enabled == count
        and first.pageKey == nil and first.needsSetup == true, "overview fields")
    combat = true
    local second = assert(Suite.GetOverview(), "overview refused in combat")
    combat = false
    assert(second ~= first and metadataReads == 1, "overview must return a new table and read the version once")
    Suite.RootDB.installation = { revision = 2, status = "skipped" }
    Suite.Database.SetCharacterInstallationStatus("skipped")
    assert(Suite.GetOverview().needsSetup == false, "the dashboard offered skipped setup as unfinished")
    Suite.RootDB.installation = { revision = 2, status = "complete", profile = "suite" }
    Suite.Database.SetCharacterInstallationStatus("complete")
    assert(Suite.GetOverview().needsSetup == false, "a completed setup needs none")
    local originalGUID = UnitGUID
    UnitGUID = function() return "Player-New" end
    assert(Suite.GetOverview().needsSetup == true, "overview inherited another character's completion")
    UnitGUID = originalGUID
    Suite.Menu.attached = false
    assert(Suite.GetOverview().pageKey == nil, "pageKey without registered pages")
    Suite.Menu.attached = true
    Suite.startupError = "boom"
    assert(Suite.GetOverview() == nil, "a failed start must return nil")
    Suite.startupError = nil
    S.started = false
    assert(Suite.GetOverview() == nil, "an unstarted Suite must return nil")
    S.started = true
end

------------------------------------------------------------------ /msuite and S.Open
opened = {}
SlashCmdList.MSUFSUITE("")
S.Open("bags")
assert(Suite.Menu.Open())
assert(opened[1] == "home" and opened[2] == "suite_bags" and opened[3] == "home",
    "/msuite must open the MSUF dashboard: " .. table.concat(opened, ","))
-- A menu that does not open says why: a fight is no missing MSUF.
do
    local chat, print, open = {}, Suite.PrintChatMessage, MSUF2_Open
    Suite.PrintChatMessage = function(_, text) chat[#chat + 1] = text end
    combat = true
    SlashCmdList.MSUFSUITE("")
    assert(not S.Open("groupFinderTools") and #opened == 3 and #chat == 2, "a menu opened in combat, or refused silently")
    combat = false
    for _, line in ipairs(chat) do
        assert(line == "MSUF Suite: " .. Suite.Text("Not available in combat."), "the refusal in combat says: " .. line)
    end
    MSUF2_Open = nil
    assert(not S.Open() and chat[3]:find("must be installed and enabled", 1, true), "a missing MSUF is not named")
    MSUF2_Open, Suite.PrintChatMessage = open, print
end

-- /msuite setup is the /msufsuite way in; /msuite help, and any other word after either command, lists the
-- Suite commands, long form first, from one list.
do
    local chat, previous = {}, Suite.PrintChatMessage
    Suite.PrintChatMessage = function(_, text) chat[#chat + 1] = text end
    local install, setups = SlashCmdList.MSUFSUITEINSTALL, 0
    SlashCmdList.MSUFSUITEINSTALL = function(message) setups = setups + 1 assert(message == "") end
    SlashCmdList.MSUFSUITE(" Setup ")
    assert(setups == 1 and #chat == 0, "/msuite setup did not take the /msufsuite way in")
    SlashCmdList.MSUFSUITEINSTALL = install
    SlashCmdList.MSUFSUITE("help")
    local help = table.concat(chat, "\n")
    assert(chat[1] == "MSUF Suite: " .. Suite.Text("Commands:") and help:find("\nMSUF Suite: /msuite – ", 1, true)
        and help:find("\nMSUF Suite: /msuite setup (/msufsuite) – ", 1, true) and help:find("/msufplan (/plan) – ", 1, true)
        and help:find("/msufloot settings | test | last – ", 1, true) and not help:find("/msufmacro", 1, true),
        "/msuite help does not list the Suite commands:\n" .. help)
    assert(not help:find("/msufraid", 1, true), "the command of a module that is off was listed")
    local lines = #chat
    install(" sideways ")
    assert(#chat == 2 * lines and chat[lines + 1] == chat[1], "/msufsuite with an unknown word did not list the commands")
    SlashCmdList.MSUFSUITE("anything")
    assert(#chat == 3 * lines, "/msuite with an unknown word did not list the commands")
    assert(SLASH_MSUFSUITE1 == "/msuite" and SLASH_MSUFSUITEINSTALL1 == "/msufsuite" and SLASH_MSUFPLANNER1 == "/plan"
        and SLASH_MSUFPLANNER2 == "/msufplan", "a Suite command name changed")
    Suite.PrintChatMessage = previous
end

------------------------------------------------------------------ first-run order
do
    local startup = assert(io.open(root .. "/MSUF_Suite/Core/Startup.lua", "rb")):read("*a")
    local _, deferred = startup:gsub('C_Timer%.After%(0, FinishWorldEntry%)', "")
    local _, dispatched = startup:gsub('Suite%.Dispatch%(Suite%.Installer%.MaybeShow, "login"%)', "")
    assert(deferred == 1 and dispatched == 1, "startup must defer world entry and use the guarded installer path")
    loggedIn = true
    Suite.freshInstall, Suite.RootDB.installation = true, nil
    Suite.RootDB.profileInstallations, Suite.RootDB.characterInstallations = nil, nil
    Suite.Host.build = "Classic"
    local due, asked = true, 0
    local previousFrame = M.frame
    M.frame = Widget("Frame")
    MSUF_NS.FirstLoad6 = {
        IsFirstRunPending = function(self)
            assert(self == MSUF_NS.FirstLoad6)
            asked = asked + 1
            return due
        end,
        GetState = function() return { installKind = "fresh", status = due and "pending" or "completed" } end,
    }
    assert(Suite.Installer.MaybeShow("login") == false and MSUFSuiteInstallFrame == nil and asked == 1,
        "the installer opened while MSUF's own first run is pending")
    -- The host calls MaybeShow() when its first run resolves; it never asks.
    assert(Suite.Installer.MaybeShow() == true and MSUFSuiteInstallFrame.shown and asked == 1,
        "the host hook did not open the installer")
    local window = MSUFSuiteInstallFrame
    assert(window:GetFrameLevel() > 400, "the installer opens under MSUF's menu and its popups")
    assert(Suite.Installer.MaybeShow() == false, "MaybeShow opened a second time while shown")
    assert(rawget(window, "openModules") == nil and rawget(window, "modulesHint") == nil,
        "the installer still has a link to Suite Modules")
    window:Hide()
    due = false
    assert(Suite.Installer.MaybeShow("login") == true, "a completed MSUF welcome must not hold the installer")
    window:Hide()
    due = true
    Suite.Host.build = "Main"
    assert(Suite.Installer.MaybeShow("login") == true, "Main MSUF must keep today's login behavior")
    window:Hide()
    Suite.Host.build = "Classic"
    MSUF_NS.FirstLoad6 = nil
    assert(Suite.Installer.MaybeShow("login") == true, "a host without first-load state keeps today's behavior")
    window:Hide()
    Suite.RootDB.installation = { revision = 2, status = "skipped" }
    Suite.Database.SetCharacterInstallationStatus("skipped")
    assert(Suite.Installer.MaybeShow() == false, "a recorded setup must not reopen the installer")
    Suite.freshInstall = false
    Suite.RootDB.installation = { revision = 3, status = "pending" }
    Suite.Database.SetCharacterInstallationStatus("pending")
    assert(Suite.Installer.MaybeShow("login") == true,
        "a pending setup did not resume after SavedVariables were written")
    window:Hide()
    Suite.RootDB.installation = nil
    assert(Suite.Installer.MaybeShow("login") == true,
        "an earlier first login without an installation receipt never recovered its automatic setup")
    window:Hide()
    Suite.RootDB.installation = { revision = 3, status = "complete" }
    Suite.Database.SetCharacterInstallationStatus("complete")
    assert(Suite.Installer.MaybeShow("login") == false, "completed installations must stay closed")
    M.frame = previousFrame
end

-- Native UISpecialFrame closure follows OnHide, including Escape on Forever.
do
    local oldRegistry, finished, opened = EventRegistry, 0, 0
    EventRegistry = { TriggerEvent = function(_, event)
        if event == "MSUFSuite.Installer.Opened" then
            assert(Suite.Installer.IsOpen())
            opened = opened + 1
            return
        end
        assert(event == "MSUFSuite.Installer.Finished" and not Suite.Installer.IsOpen())
        finished = finished + 1
    end }
    Suite.RootDB.installation = { revision = 3, status = "complete" }
    Suite.Database.SetCharacterInstallationStatus("complete")
    assert(Suite.Installer.Open())
    MSUFSuiteInstallFrame:Hide()
    assert(opened == 1, "opening setup did not set aside the CDM question")
    assert(finished == 1, "native setup closure did not release the deferred CDM choice")
    Suite.RootDB.installation = { revision = 3, status = "pending" }
    Suite.Database.SetCharacterInstallationStatus("pending")
    assert(Suite.Installer.Open())
    MSUFSuiteInstallFrame:Hide()
    assert(finished == 1, "unfinished setup released CDM consent")
    assert(Suite.Installer.Open())
    MSUFSuiteInstallFrame.close.scripts.OnClick()
    assert(finished == 2 and Suite.RootDB.installation.status == "skipped",
        "Not now did not release consent exactly once")
    assert(opened == 3, "one notification per visible session")
    EventRegistry = oldRegistry
end

print("Suite navigation, overview, first-run and dashboard routing passed")
