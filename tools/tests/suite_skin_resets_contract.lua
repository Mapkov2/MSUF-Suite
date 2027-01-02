-- The Skinning and Tooltips editors (Parts | Inspector | Preview) and the Suite's page resets,
-- as a player meets them:
--  * Character Panel owns character view and equipment controls;
--  * every addon skin toggle is a part switch, reachable from search, opt-in master;
--  * the Tooltips layout preset beside the type styles, the title offset and the shared
--    anchor edited in the preview, the Core tooltip settings and old links on that page;
--  * the close X under Native window buttons, scroll behavior and its bounce;
--  * a part's Reset on Fonts restores the font choice (followMSUF, face, custom path),
--    not just the selection, and the custom path shows a font problem;
--  * "Reset page" on Skinning restores the factory look for the Suite too and
--    keeps both Skinning switches as the player set them;
--  * the HUDs repaint when the skin changes;
--  * a loaded addon that restyles Blizzard's windows is named once in chat,
--    and nothing is ever switched off;
--  * a module page reset keeps whether the module is switched on, while the
--    factory reset still starts from the catalog defaults.
-- Usage: lua suite_skin_resets_contract.lua <Suite root>
local root = assert(arg[1], "Suite root required")
SUITE_OPTIONS_FIXTURE = true
-- Skinning is an editor-shell page: its lowercase frame fields read as unset.
SUITE_OPTIONS_FIXTURE_DATA_FIELDS = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local M, W, T, S, Suite, optionsNS = F.M, F.W, F.T, F.S, F.Suite, F.optionsNS
-- Stand in for Blizzard's menu click sound when this fixture opens the inspector.
SOUNDKIT = SOUNDKIT or { IG_MAINMENU_OPTION_CHECKBOX_ON = 1 }
PlaySound = PlaySound or function() end
C_AddOns.GetNumAddOns = function() return 0 end
-- Menu2's W.SettingsRows also returns its widgets in row order (grid.list); the editor's
-- plain rows (Menu/EditorSettingRows.lua PlainRows) read that list.
do
    local settingsRows = W.SettingsRows
    W.SettingsRows = function(ctx, parent, spec)
        local grid = settingsRows(ctx, parent, spec)
        if grid and not grid.list then
            grid.list = {}
            for _, row in ipairs(spec.rows) do grid.list[#grid.list + 1] = grid.controls[row.id] end
        end
        return grid
    end
    -- Each axis of Menu2's preview selection bar has its caption (title); the Tooltips
    -- preview names the axis it edits there.
    local createBar = M.PreviewSelectionBar.Create
    M.PreviewSelectionBar.Create = function(box, deps)
        local bar = createBar(box, deps)
        for _, axis in ipairs({ bar.axisX, bar.axisY }) do
            if rawget(axis, "title") == nil then axis.title = F.Widget("FontString") end
        end
        return bar
    end
    -- A frame reads back its scale (the Skinning preview lays out its toast sample by it).
    local createFrame = CreateFrame
    CreateFrame = function(...)
        local frame = createFrame(...)
        if rawget(frame, "GetScale") == nil then
            function frame:GetScale() return rawget(self, "scale") or 1 end
        end
        return frame
    end
end

local checks = 0
local function Check(value, label)
    assert(value, label)
    checks = checks + 1
end
local function Noop() end
-- The inspector's part Reset asks first (P.Confirm); these checks answer "Reset".
local function ClickReset(reset)
    local confirm = optionsNS.Confirm
    optionsNS.Confirm = function(_, _, accept) accept() end
    reset:GetScript("OnClick")(reset, "LeftButton")
    optionsNS.Confirm = confirm
end

------------------------------------------------------------------ the skin engine
-- The engine of suite_options_menu_contract.lua with its real Defaults and,
-- here, the real Typography (the font choice is what the reset must restore).
local skin = { GetAPI = function() return nil end, addonName = "MSUF_Suite_Skin",
    Client = { isMainline = true, isForever = false, IsAddOnLoaded = function() return true end },
    L = setmetatable({}, { __index = function(_, key) return key end }), SourceText = function(key) return key end }
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Defaults.lua"))("MSUF_Suite_Skin", skin)
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/DefaultsLooks.lua"))("MSUF_Suite_Skin", skin)
skin.DB = skin.CopyValue(skin.Defaults)
skin.Surface = {
    Attach = function(frame) return frame end,
    SetVisible = function(frame, visible) frame.surfaceVisible = visible end,
    Shape = function() end,
}
skin.Surface.SkinOwnedButton = skin.Surface.Attach
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Theme.lua"))("MSUF_Suite_Skin", skin)
local ScrollTheme = skin.Theme
skin.Theme = {
    GetScrollBehavior = ScrollTheme.GetScrollBehavior,
    SetScrollBehavior = ScrollTheme.SetScrollBehavior,
    GetColor = function(key) return unpack(skin.DB.theme.colors[key]) end,
    GetColorTable = function(key) return skin.DB.theme.colors[key] end,
    ApplyLook = function(key) skin.DB.theme.look = key; return true end,
    SetAppearance = function(key, value) skin.DB.theme[key] = value; return true end,
    SetGeometry = function(key, value) skin.DB.geometry[key] = value; return true end,
    SetColor = function(key, r, g, b, a) skin.DB.theme.colors[key] = { r, g, b, a }; return true end,
}
local masterSwitches = 0
skin.Adapters = {
    SetBlizzardWindowsEnabled = function(value) skin.DB.blizzardWindowsEnabled = value; return true end,
    SetMasterEnabled = function(value) masterSwitches = masterSwitches + 1; skin.DB.enabled = value; return true end,
    SetEnabled = function(key, value) skin.DB.skins[key] = value; return true end,
    GetDefinitions = function() return { "settings" }, { settings = { labelKey = "SETTINGS" } } end,
    Refresh = function() return true end,
    ApplyAll = Noop,
}
skin.GenericWindows = {
    GetCategories = function() return { { id = "character" } } end,
    SetCategoryEnabled = function(key, value) skin.DB.skinCategories[key] = value; return true end,
}
skin.WindowActionSkin = { SetOption = function(key, value) skin.DB.icons.windowActions[key] = value; return true end }
skin.MicroMenuSkin = {
    SetOption = function(key, value) skin.DB.icons.microMenu[key] = value; return true end,
    ApplyPreset = function() return true end,
}
skin.CharacterDetails = {
    SetView = function(value) skin.DB.characterDetails.view = value; return true end,
    SetOption = function(key, value) skin.DB.characterDetails[key] = value; return true end,
    RefreshFonts = Noop,
}
skin.CharacterStats = { SetOption = function(key, value) skin.DB.characterStats[key] = value; return true end,
    RefreshFonts = Noop }
skin.Registry = { NotifyListeners = Noop, RefreshAll = Noop, QueueRefresh = Noop, AddListener = Noop, RemoveListener = Noop }
skin.Geometry = { SetSuiteShapes = function() return false end }
local addonWrites = {}
skin.AddonSkins = {
    cooperative = {},
    IsEnabled = function(id) return skin.DB.addonSkins.enabled and skin.DB.addonSkins[id] end,
    GetLook = function(id) return skin.DB.addonSkins.looks[id] end,
    SetOption = function(key, value)
    addonWrites[#addonWrites + 1] = key
    skin.DB.addonSkins[key] = value == true
    return true
end }
skin.Database = {
    GetProfileNames = function() return { "Default" } end,
    GetActiveProfileName = function() return "Default" end,
    GetHistoryEpoch = function() return 0 end,
    CreateFactoryProfile = function() return skin.CopyValue(skin.Defaults) end,
    ResetAll = function(profile) skin.DB = profile or skin.CopyValue(skin.Defaults); return skin.DB end,
}
-- The real Typography on the client pieces it reads (suite_skin_msuf_font_contract.lua).
local function Font(path, size, flags)
    local object = { path = path, size = size, flags = flags }
    function object:GetFont() return self.path, self.size, self.flags end
    function object:SetFont(nextPath, nextSize, nextFlags)
        self.path, self.size, self.flags = nextPath, nextSize, nextFlags
        return true
    end
    return object
end
GameFontNormal, ChatFrame1 = Font("Blizzard.ttf", 14, ""), Font("Chat.ttf", 12, "")
NUM_CHAT_WINDOWS, CommunitiesFrame, DeveloperConsole = 1, { Chat = {} }, {}
GetFonts = function() return { "GameFontNormal" } end
EventUtil = { ContinueAfterAllEvents = Noop }
MSUF_GetFontPath = function() return "MSUF.ttf" end
skin.BlizzardFontNames = { "GameFontNormal" }
skin.Safety = { Public = function() return true end, Call = function(object, name) return object[name](object) end }
skin.SharedMedia = { FetchFont = function(name) return name == "Skin" and "Skin.ttf" or nil end,
    GetFontNames = function() return { "Skin" } end }
skin.CombatGate = { RunOrDefer = Noop, Cancel = Noop }
skin.IsCombatLocked = function() return false end
skin.SuiteCore = function() return F.Suite end
assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Typography.lua"))("MSUF_Suite_Skin", skin)
MapkoSkin = skin
-- The default Suite meter owns Blizzard's meter; the harness cannot load its runtime.
S.states.damageMeter.error = nil

-- Skinning and Tooltips are editor pages (Parts | Inspector | Preview, Menu/EditorShell.lua).
local Skinning = optionsNS.EditorRegistry.Module("skinning")
local Tooltips = optionsNS.EditorRegistry.Module("tooltipAppearance")
-- Regen can precede the end of the player combat flag. Only the active page is rebuilt.
do
    local create, watcher, deferred = CreateFrame, F.Widget("Frame")
    local locked, combat = Suite.IsCombatLocked, optionsNS.Combat
    local gate = Suite.CombatGate
    local active, invalidate, selectPage = M.activeKey, M.InvalidatePage, M.SelectPage
    local calls = {}
    M.activeKey = "suite_skin"
    M.InvalidatePage = function(key) calls[#calls + 1] = "invalidate " .. key end
    M.SelectPage = function(key) calls[#calls + 1] = "select " .. key end
    function watcher:UnregisterEvent(event) self._events[event] = nil end
    CreateFrame = function() return watcher end
    optionsNS.SkinPageKit.WatchCombatEnd("suite_skin")
    CreateFrame = create
    optionsNS.SkinPageKit.WatchCombatEnd("suite_tooltips")
    Suite.IsCombatLocked = function() return false end
    optionsNS.Combat = function() return true end
    Suite.CombatGate = { RunOrDefer = function(key, callback)
        assert(key == "options:appearance-combat-end")
        deferred = callback
    end }
    watcher:GetScript("OnEvent")(watcher, "PLAYER_REGEN_ENABLED")
    Check(deferred and #calls == 0, "regen did not defer the active page while combat was still flagged")
    optionsNS.Combat = function() return false end
    deferred()
    Check(not watcher._events.PLAYER_REGEN_ENABLED and table.concat(calls, ",") == "invalidate suite_skin,select suite_skin",
        "wrong page refreshed or watcher remained active after combat")
    Suite.IsCombatLocked, optionsNS.Combat, Suite.CombatGate = locked, combat, gate
    M.activeKey, M.InvalidatePage, M.SelectPage = active, invalidate, selectPage
end

local built = {}
local function BuildSkinPage(key)
    key = key or "suite_skin"
    local ctx = { key = key, width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {},
        entry = { sections = {} } }
    F.SetCurrent(ctx)
    built[#built + 1] = ctx
    M.pages[key].build(ctx)
    for _, refresh in ipairs(ctx.refreshers) do refresh() end
    return ctx
end
-- The pages repaint (their controls' gates follow the settings).
local function Repaint()
    for _, ctx in ipairs(built) do
        for _, refresh in ipairs(ctx.refreshers) do refresh() end
    end
end
-- The newest control of an editor setting: a reveal shows its part's settings (the editor builds a
-- part's rows on its first show and keeps them). `settingKey` defaults to msufsuite.<store>.<path>.
local function Control(mod, key, settingKey)
    Check(mod.nav.Reveal(key, { quiet = true }), "could not reveal " .. key)
    settingKey = settingKey or "msufsuite." .. key:gsub("^(%w+):", "%1.")
    for index = #built, 1, -1 do
        local widgets = built[index].widgets
        for at = #widgets, 1, -1 do
            local widget = widgets[at]
            if widget.meta and widget.meta.settingKey == settingKey then return widget end
        end
    end
end
local function Part(mod) return select(2, mod.nav.Current()) end
local function ControlsOf(ctx, sectionId)
    local list = {}
    for _, widget in ipairs(ctx.widgets) do
        if widget.meta and widget.meta.sectionId == sectionId then list[#list + 1] = widget end
    end
    return list
end

------------------------------------------------------------------ the HUDs follow the skin
do
    local api = { RegisterAddon = function() return { ReleaseAll = Noop } end, OnAppearanceChanged = Noop }
    skin.GetAPI = function() return api end
    Check(Suite.Skin.SetEnabled(true), "the skin did not switch on")
    Check(Suite.Skin.Acquire("resetsContract"), "the skin gave no client")
    local applied, previous = {}, S.Apply
    S.Apply = function(id) applied[#applied + 1] = id end
    for _, id in ipairs({ "objectives", "announcements" }) do S.states[id].active = true end
    api:OnAppearanceChanged("theme", "look")
    S.Apply = previous
    local repainted = {}
    for _, id in ipairs(applied) do repainted[id] = true end
    Check(repainted.objectives and repainted.announcements, "a skin change did not repaint the HUDs")
    for _, id in ipairs({ "objectives", "announcements" }) do S.states[id].active = false end
    skin.GetAPI = function() return nil end
end

------------------------------------------------------------------ a clashing window skin is named once
do
    local loadedAddOns, printed = {}, {}
    local isLoaded, realPrint = C_AddOns.IsAddOnLoaded, Suite.Print
    C_AddOns.IsAddOnLoaded = function(name)
        if loadedAddOns[name] then return true, true end
        return isLoaded(name)
    end
    Suite.Print = function(message) printed[#printed + 1] = message end
    local function Named(name)
        local count = 0
        for _, message in ipairs(printed) do
            if message:find(name, 1, true) then count = count + 1 end
        end
        return count
    end
    skin.DB.enabled = true
    Check(Suite.RootDB.skinConflictNotices == nil, "fixture: a notice was recorded already")
    Suite.Skin.SetEnabled(true)
    Check(#printed == 0, "the skin named an addon that is not loaded")
    loadedAddOns.ElvUI, loadedAddOns.Aurora = true, true
    masterSwitches = 0
    Suite.Skin.SetEnabled(true)
    Check(Named("ElvUI") == 1 and Named("Aurora") == 1 and #printed == 2,
        "the clashing addons were not named once each: " .. #printed)
    -- Again, off and on, and a later login: still the one notice.
    Suite.Skin.SetEnabled(true)
    Suite.Skin.SetEnabled(false)
    Suite.Skin.SetEnabled(true)
    Check(#printed == 2 and Suite.RootDB.skinConflictNotices.ElvUI == true, "a notice was repeated or not kept")
    -- It only informs: no switch of the skin, its windows or the other addon.
    Check(Suite.Skin.enabled == true and skin.DB.enabled == true and masterSwitches == 0,
        "the conflict notice switched something off")
    -- Windows the player left unskinned clash with nothing; the notice waits.
    loadedAddOns.DarkMode = true
    skin.DB.enabled = false
    Suite.Skin.SetEnabled(true)
    Check(Named("DarkMode") == 0, "the notice came although Blizzard windows are not skinned")
    skin.DB.enabled = true
    Suite.Skin.SetEnabled(true)
    Check(Named("DarkMode") == 1 and #printed == 3 and Named("NDui") == 0, "a later clash was not named once")
    C_AddOns.IsAddOnLoaded, Suite.Print = isLoaded, realPrint
end

------------------------------------------------------------------ WoW Forever: character controls
do
    local retail, forever = Suite.Client.modernEquipment, Suite.Client.isForever
    local section = "suite_hud_characterPanel_equipment"
    local function BuildEquipment()
        local ctx = { key = "suite_hud", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
        F.SetCurrent(ctx)
        local builder = W.PageBuilder(ctx)
        local original = builder.CollapsibleSection
        function builder:CollapsibleSection(...)
            local body = original(self, ...)
            body._msufSuiteHUDReveal = Noop
            return body
        end
        optionsNS.SkinPageKit.BuildCharacter(ctx, builder)
        for _, refresh in ipairs(ctx.refreshers) do refresh() end
        return ControlsOf(ctx, section)
    end
    Suite.Client.modernEquipment = true
    local controls = BuildEquipment()
    Check(#controls == 13, "the character section changed: " .. #controls .. " controls")
    for _, widget in ipairs(controls) do
        local reason = rawget(widget, "disabledReason")
        Check(widget.enabled and (not reason or reason() == nil),
            "a Retail character control is gated: " .. tostring(widget.meta.settingKey))
    end
    Suite.Client.modernEquipment, Suite.Client.isForever = false, true
    controls = BuildEquipment()
    Check(#controls == 13, "Forever lost a character control")
    for _, widget in ipairs(controls) do
        local reason = rawget(widget, "disabledReason")
        local key = widget.meta.settingKey
        local retailOnly = key:find("characterStats", 1, true) or key:find("wideLayout", 1, true)
            or key:find("showUpgradeTrack", 1, true)
        Check(widget.enabled == not retailOnly, "incorrect Forever availability for " .. key)
        Check(not retailOnly or reason and reason():find("only in Retail", 1, true), "missing availability reason for " .. key)
        if key == "msufsuite.skin.character.view" then
            widget.set("list")
            Check(skin.DB.characterDetails.view == "list", "Character view did not write through the moved control")
            -- A4 / N11: a view that needs a reload asks first; until the answer nothing is written and the
            -- dropdown keeps the old view ("Not now" and Escape stop there), "Reload" applies it once.
            local confirm, setView, asked, views = optionsNS.Confirm, skin.CharacterDetails.SetView, nil, 0
            skin.CharacterDetails.ViewNeedsReload = function() return true end
            skin.CharacterDetails.SetView = function(value) views = views + 1 return setView(value) end
            optionsNS.Confirm = function(_, text, accept, yes, no) asked = { text = text, accept = accept, yes = yes, no = no } end
            widget.set("classic")
            Check(asked and views == 0 and widget.get() == "list", "Character view reloaded before the player answered")
            Check(asked and asked.text:find("Reload now%?$") and asked.yes == "Reload" and asked.no == "Not now",
                "the Character view prompt lacks its reason or the Reload / Not now buttons")
            if asked then asked.accept() end
            Check(views == 1 and skin.DB.characterDetails.view == "classic", "Reload did not apply the new Character view once")
            skin.CharacterDetails.SetView, skin.CharacterDetails.ViewNeedsReload, optionsNS.Confirm = setView, nil, confirm
        end
    end
    local equipmentRows, sectionRow = {}, nil
    for _, row in ipairs(optionsNS.SkinSearchRows()) do
        if row.sectionId == section and row.pageKey == "suite_hud" then
            if row.kind == "section" then sectionRow = row else equipmentRows[row.settingKey] = row end
        end
    end
    Check(sectionRow and sectionRow.label == optionsNS.Tr("Character and equipment"),
        "search did not route the equipment section into Character Panel")
    for _, widget in ipairs(controls) do
        Check(equipmentRows[widget.meta.settingKey], "Character Panel search missed " .. widget.meta.settingKey)
    end
    -- The Skinning editor places none of them (its registry holds every setting it shows).
    for _, widget in ipairs(controls) do
        local path = widget.meta.settingKey:match("^msufsuite%.skin%.(.+)$")
        Check(path and Skinning.registry.PartOf("skin:" .. path) == nil, "Character controls remain in Skinning: " .. path)
    end
    Suite.Client.modernEquipment, Suite.Client.isForever = retail, forever
end

------------------------------------------------------------------ Addon skins on the Skinning editor
-- Every supported addon is a part of its own (the Addons group); its switch in the parts list is
-- its toggle (the switch is the one truth). "Supported addons" is the master.
do
    local ctx = BuildSkinPage()
    local ui = Skinning.nav.ui
    Check(ctx.suiteWorkspace == nil and ui and ui.elementPanel and ui.inspector, "the Skinning page is not on the editor shell")
    local panel, registry = ui.elementPanel, Skinning.registry
    local masterKey = "skin:addonSkins.enabled"
    local master = assert(Control(Skinning, masterKey))
    local function On(id)
        return optionsNS.SkinningStore.Row("skin:addonSkins." .. id).get() == true
    end
    Check(not On("enabled"), "the new addon master is not opt-in")
    master.set(true)
    Check(skin.DB.addonSkins.enabled and addonWrites[#addonWrites] == "enabled",
        "the visible master did not call the addon skin owner")
    local hits = {}
    for _, row in ipairs(optionsNS.SkinSearchRows()) do
        if row.settingKey and row.pageKey == Skinning.page then hits[row.settingKey] = row end
    end
    local resolve = optionsNS.HM.GetMissingSectionResolver(ctx.entry)
    for _, entry in ipairs(Suite.AddonSkinDefinitions) do
        local key = "skin:addonSkins." .. entry.id
        local part = assert(registry.PartOf(key))
        Check(On(entry.id), "missing initial addon toggle: " .. entry.label)
        if part.row.checklist then
            local control = assert(Control(Skinning, key), "missing checklist switch: " .. entry.label)
            control.set(false)
        else
            Check(Skinning.nav.SelectPart(part.key, { kind = "addons" }), "missing addon part: " .. entry.label)
            local target
            for _, row in ipairs(panel.rows) do
                if row.def.key == part.key and row.switch then target = row.switch break end
            end
            Check(target, "missing addon switch: " .. entry.label)
            target:GetScript("OnClick")(target, "LeftButton")
        end
        Check(not On(entry.id) and addonWrites[#addonWrites] == entry.id,
            "an addon toggle did not use the addon skin owner: " .. entry.label)
        Skinning.nav.SelectPart()
        local hit = hits["msufsuite.skin.addonSkins." .. entry.id]
        Check(hit and resolve and resolve(hit.sectionId) and Part(Skinning) == part.key,
            "search did not reveal the switch of " .. entry.label)
    end
    local current, ensure, create = MapkoSkin, Suite.Skin.EnsureEngine, CreateFrame
    MapkoSkin = nil
    Suite.Skin.EnsureEngine = function() error("cold addon search loaded the skin") end
    CreateFrame = function() error("cold addon search created a frame") end
    local indexed = {}
    for _, row in ipairs(optionsNS.SkinSearchRows()) do
        if row.pageKey == Skinning.page and row.settingKey then indexed[row.settingKey] = true end
    end
    MapkoSkin, Suite.Skin.EnsureEngine, CreateFrame = current, ensure, create
    for _, key in ipairs(addonWrites) do
        Check(indexed["msufsuite.skin.addonSkins." .. key], "cold search lost addon setting: " .. key)
    end
    Check(indexed["msufsuite.skin.addonSkins.aceGUI"], "cold search lost AceGUI")
    -- The accordion's "Reset section" went with the accordion; an editor part's reset never flips
    -- its switch (Menu/EditorInspector.lua ChangedKeys leaves switch keys out). Reset page brings
    -- the factory flags back (also the per-addon looks) and notifies the engine's listeners, where
    -- AddonSkins.lua compares its master and refreshes discovery and AceGUI ownership.
    skin.DB.addonSkins.looks = { questie = { nativeFont = true } }
    local notified, notify = {}, skin.Registry.NotifyListeners
    skin.Registry.NotifyListeners = function(domain) notified[domain] = true end
    Check(optionsNS.ResetSkinPage(), "Reset page failed")
    skin.Registry.NotifyListeners = notify
    Check(not skin.DB.addonSkins.enabled and skin.DB.addonSkins.aceGUI, "addon reset lost factory flags")
    for _, entry in ipairs(Suite.AddonSkinDefinitions) do
        Check(skin.DB.addonSkins[entry.id] and On(entry.id), "addon reset lost " .. entry.label)
    end
    Check(next(skin.DB.addonSkins.looks) == nil and not On("enabled"), "addon reset kept a look or the master")
    Check(notified.theme, "addon reset did not refresh discovery and AceGUI ownership")
end

------------------------------------------------------------------ Tooltips editor: preset, routes and positions
-- The Tooltips page is an editor too. Its preview (kinds and samples, the header and icon grips with
-- one write each, the selection bar, a click on every element selecting its part, the layer popup) is
-- suite_tooltips_basics_view_contract.lua's, in the real host world. Kept here on the stand-in card:
-- the layout preset beside the type styles, the title offset, the restricted sample, loot, the Core
-- settings the page hosts, old links and the shared anchor's position editing in the preview.
do
    local unit = { unitTooltipMode = "ALWAYS" }
    local host = { GetUnitFrameTooltipSetting = function(key) return unit[key] end,
        SetUnitFrameTooltipSetting = function(key, value) unit[key] = value return true end }
    Suite.HostBridge.UnitFrameTooltipAPI = function() return host end
    local modes = { item = "suite", spell = "suite", unit = "suite", quest = "suite", loot = "suite" }
    local layoutPreset = "compact"
    local previousTooltips = Suite.Tooltips
    Suite.Tooltips = skin
    skin.DB.theme.tooltipLayout = Suite.CopyValue(Suite.TooltipAppearance.defaults.tooltipLayout)
    skin.DB.theme.itemTooltipStyle = "compact"
    skin.TooltipPalette = { choices = {}, IsActive = function() return false end, Title = function() return 1, 1, 1, 1 end }
    skin.ItemTooltipCard = {
        Create = function(parent)
            local frame = CreateFrame("Frame", nil, parent)
            return { frame = frame, icon = frame:CreateTexture(), title = frame:CreateFontString(),
                meta = frame:CreateFontString(), rule = frame:CreateTexture() }
        end,
        CreateOutline = function(parent)
            local frame = CreateFrame("Frame", nil, parent)
            return { frame = frame, edges = { frame:CreateTexture() } }
        end,
        PaintOutline = function(outline) outline.frame:Show() end,
        Draw = Noop, PlaceContent = Noop, HeaderHeight = function() return 48 end, Shape = Noop,
        SetUnifiedHeader = function(view, value) view.unified = value end,
        MatchesLootSurface = function()
            return skin.DB.theme.tooltipLayout.lootSurface == "match" or modes.loot == "custom"
        end,
        Setting = function(field) return skin.DB.theme.tooltipLayout[field] end,
        Set = function(field, value) skin.DB.theme.tooltipLayout[field] = value return true end,
        Range = function(field)
            if field == "height" then return 36, 48 end
            if field == "iconSize" then return 16, 38 end
            if field == "x" then return 4, 22 end
            return -5, 5
        end,
        Preset = function() return layoutPreset end,
        PresetChoice = function() return layoutPreset end,
        TypeStyleChoice = function(kind) return modes[kind] end,
        TypeStyle = function(kind) return modes[kind] end,
        SetTypeStyle = function(kind, value) modes[kind] = value return true end,
        SetOffsets = function(x, y)
            skin.DB.theme.tooltipLayout.x, skin.DB.theme.tooltipLayout.y = x, y
            return true
        end,
        SetPreset = function(value)
            layoutPreset = value
            return true
        end,
    }
    local ctx = BuildSkinPage("suite_tooltips")
    local Page, Registry = optionsNS.TooltipsPage, Tooltips.registry
    local preview = assert(Page.preview, "the Tooltips page has no preview")
    Check(ctx.suiteWorkspace == nil and Tooltips.nav.ui == Page.ui, "the Tooltips page is not on the editor shell")
    Check(skin.DB.theme.itemTooltipStyle == "compact", "the current tooltip style was not preserved by default")
    -- The layout preset: a Basics setting of the whole tooltip with its own control, in MSUF's search.
    local style = "itemTooltipStyle"
    local stylePart, styleGroup = Registry.PartOf(style)
    Check(stylePart and stylePart.key == Tooltips.spec.global and Registry.Setting(style).basics,
        "the tooltip preset is not a Basics setting of the whole tooltip")
    local preset = Control(Tooltips, style, "msufsuite.skin.theme.itemTooltipStyle")
    Check(preset and preset.rowKind == "dropdown", "Basics did not build the tooltip preset")
    local searchRows, indexed = {}, false
    Check(optionsNS.EditorSearchHost.AppendRows(searchRows, { key = Tooltips.page }, optionsNS.catalog.tooltipAppearance),
        "MSUF's search took no Tooltips rows")
    for _, row in ipairs(searchRows) do
        if row.sectionId == Registry.SectionId(stylePart, styleGroup) and row.label == optionsNS.Tr("Tooltip layout preset") then
            indexed = true
        end
    end
    Check(indexed, "cold search missed the tooltip style chooser")
    -- Each kind selects its own card style in the Whole tooltip inspector.
    preset.set("detailed")
    for _, kind in ipairs({ "item", "unit" }) do
        local key = "skin:theme.tooltipLayout." .. kind .. "Style"
        local control = assert(Control(Tooltips, key), "missing " .. kind .. " tooltip style")
        control.set("custom")
    end
    Check(modes.item == "custom" and modes.unit == "custom" and modes.spell == "suite", "type styles were not independent")
    Check(layoutPreset == "detailed", "selecting a type reset the layout")
    -- The title offset is edited in the preview (never a slider): a click selects the title, arrows move it.
    for _, key in ipairs({ "skin:theme.tooltipLayout.x", "skin:theme.tooltipLayout.y" }) do
        local record = Registry.Setting(key)
        Check(Registry.PreviewEdited(record) and Control(Tooltips, key) == nil, "title offset slider remained in the menu")
    end
    Check(Tooltips.nav.SelectPart(Tooltips.spec.global, { kind = "item" }), "could not select the item tooltip tab")
    local title = preview.handles.title
    title.scripts.OnClick(title, "LeftButton")
    Check(preview.kit:Selected() == title and Part(Tooltips) == "title", "a click on the title did not select its part")
    skin.DB.theme.tooltipLayout.x, skin.DB.theme.tooltipLayout.y = 10, 0
    Check(preview.kit:Nudge(2, 1) and skin.DB.theme.tooltipLayout.x == 12 and skin.DB.theme.tooltipLayout.y == 1,
        "moving the preview did not update the layout coordinates")
    -- Combat restrictions keep the selected unit style.
    Check(Tooltips.nav.SelectPart(Tooltips.spec.global, { kind = "unit" }), "could not select the unit tooltip tab")
    Check(preview.selected == 3 and preview.header.frame:IsShown(), "the unit sample missed the selected style")
    optionsNS.TooltipPreview.SetScenario(preview, "restricted")
    Check(preview.header.frame:IsShown() and not preview.compact:IsShown() and modes.unit == "custom",
        "restricted combat hid the selected unit style")
    optionsNS.TooltipPreview.SetScenario(preview, "normal")
    Check(preview.header.frame:IsShown(), "leaving the combat preview did not clear restrictions")
    preset.set("compact")
    Check(layoutPreset == "compact" and modes.item == "custom" and modes.unit == "custom",
        "resetting the style changed which tooltips use it")
    modes.loot = "custom"
    Check(Tooltips.nav.SelectPart(Tooltips.spec.global, { kind = "loot" }), "could not select the loot tooltip tab")
    Check(preview.header.unified and not preview.lootFill:IsShown(), "loot preview retained the native texture with matching selected")
    -- MSUF's unit-frame tooltip settings live on the Unit frames part, and Core targets follow them.
    for _, name in ipairs({ "unitTooltipAnchor", "unitTooltipProvider", "unitTooltipMode", "unitTooltipModifier" }) do
        Check(Control(Tooltips, "general." .. name, "msufsuite.skin." .. name), "the Suite did not build the Core tooltip setting " .. name)
    end
    local key, target = optionsNS.QoLOwners.Resolve("opt_misc", { settingKey = "general.unitTooltipMode" })
    Check(key == "suite_tooltips" and target.settingKey == "msufsuite.skin.unitTooltipMode", "a Core search target did not follow the moved control")
    Check(optionsNS.QoLOwners.PageFor("tooltipVisibility") == "suite_tooltips", "tooltip visibility stayed under Miscellaneous")
    -- The card's layout and data settings have their controls in the editor.
    local cardControls = 0
    for _, entry in ipairs(Tooltips.search.Entries()) do
        local field = entry.key:match("^skin:theme%.tooltipLayout%.(.+)$")
        local record = field and Registry.Setting(entry.key)
        local rule = record and Tooltips.rows.Rule(entry.key)
        if rule and not rule.color and Registry.RowId(record, entry.key) and not Registry.PreviewEdited(record)
            and Control(Tooltips, entry.key) then cardControls = cardControls + 1 end
    end
    Check(cardControls >= 10, "the tooltip editor lost layout or data controls: " .. cardControls)
    -- Old links: the title offset lands on the title, whose offset the preview edits.
    local resolve = optionsNS.HM.GetMissingSectionResolver(ctx.entry)
    local oldPage, oldTarget = optionsNS.QoLOwners.Resolve("suite_skin", {
        sectionId = "suite_skin_tooltip_builder", settingKey = "msufsuite.skin.theme.tooltipLayout.x",
    })
    Check(oldPage == "suite_tooltips" and resolve and resolve(oldTarget.sectionId) and Part(Tooltips) == "title",
        "saved Tooltip X/Y links did not reach the preview")

    local available, setMany = optionsNS.Available, optionsNS.SetMany
    local cfg = S.Config("tooltipDetails")
    local oldMode, oldEnabled = cfg.anchor, cfg.enabled
    local writes = 0
    optionsNS.Available = function(id)
        if id == "tooltipDetails" then return true end
        return available(id)
    end
    optionsNS.SetMany = function(id, values)
        if id ~= "tooltipDetails" then return setMany(id, values) end
        writes = writes + 1
        for name, value in pairs(values) do cfg[name] = value end
        return true
    end
    -- The shared anchor: with the Default position part selected, the tooltip frame is its handle.
    local function CheckAnchor(mode, xKey, yKey)
        cfg.anchor, cfg.enabled = mode, true
        Check(Tooltips.nav.SelectPart("position", { kind = "all" }), "Default position cannot be selected")
        preview.host:Paint("test")
        local button = preview.anchorSurface
        Check(button:IsShown(), "the selected shared anchor had no preview handle")
        preview.kit:Select(button)
        Check(preview.kit:Nudge(2, 3), "the preview could not set shared anchor coordinates")
        local x, y = preview.kit.entries[button].read()
        Check(cfg[xKey] == x and cfg[yKey] == y, "anchor X/Y wrote a different mode")
        local count, point = writes, preview.frame.points[1]
        local entry = preview.kit.entries[button]
        preview.kit.opts.drag(button, "press")
        entry.follow(button, -10, 10)
        local moved = preview.frame.points[1]
        Check(writes == count and (point[4] ~= moved[4] or point[5] ~= moved[5]),
            "moving the anchor did not move just the sample")
        Check(entry.write(x - 10, y + 10, true) and writes == count + 1,
            "releasing the preview did not commit both coordinates together")
        preview.kit.opts.drag(button, "done")
        local page, link = optionsNS.QoLOwners.Resolve("suite_tooltips", {
            settingKey = "msufsuite.tooltipDetails." .. xKey,
        })
        Tooltips.nav.SelectPart()
        Check(page == "suite_tooltips" and resolve(link.sectionId) and Part(Tooltips) == "position"
            and Registry.PreviewEdited(Registry.Setting("tooltipDetails:" .. xKey)),
            "saved anchor link did not target the selected preview")
    end
    CheckAnchor(3, "fixedX", "fixedY")
    CheckAnchor(2, "cursorX", "cursorY")
    Check(Control(Tooltips, "tooltipDetails:anchor"), "the shared anchor settings were not built")
    for _, name in ipairs({ "cursorX", "cursorY", "fixedX", "fixedY" }) do
        Check(Control(Tooltips, "tooltipDetails:" .. name) == nil, "a shared anchor coordinate remained in the menu")
    end
    cfg.anchor, cfg.enabled = oldMode, oldEnabled
    cfg.cursorX, cfg.cursorY, cfg.fixedX, cfg.fixedY = nil, nil, nil, nil
    optionsNS.Available, optionsNS.SetMany = available, setMany
    -- Skinning places no tooltip setting (no duplicate controls).
    for _, entry in ipairs(Skinning.search.Entries()) do
        Check(not (entry.key:find("^skin:theme%.tooltipLayout%.") or entry.key:find("itemTooltipStyle", 1, true)
            or entry.key:find("unitTooltip", 1, true)), "controls were duplicated on Skinning: " .. entry.key)
    end
    Suite.Tooltips = previousTooltips
    skin.ItemTooltipCard = nil
    Suite.HostBridge.UnitFrameTooltipAPI = function() end
end

------------------------------------------------------------------ The close X remains editable under Native window buttons
-- The window buttons part: the styles are inspector rows; the glyph sizes are edited with the
-- preview's grips, which write only while the size's row gate holds (SkinningPreviewGrips.lua
-- Writable). The stand-in skin draws no caption cells, so the gates are read where the grips read them.
do
    skin.DB.icons.windowActions.style, skin.DB.icons.windowActions.closeStyle = "native", "bare"
    BuildSkinPage()
    local Store = optionsNS.SkinningStore
    local function Editable(key)
        Check(Skinning.registry.PreviewEdited(Skinning.registry.Setting(key)) and Control(Skinning, key) == nil,
            key .. " has a control outside the preview")
        local row = Store.Row(key)
        return row ~= nil and not (row.unavailable and row.unavailable())
    end
    local close = Control(Skinning, "skin:icons.windowActions.closeStyle")
    Check(close and close.enabled and close.get() == "bare", "Native actions disabled the independent X style")
    Check(Editable("skin:icons.windowActions.closeGlyphSize"), "Suite X size is disabled under Native actions")
    Check(not Editable("skin:icons.windowActions.glyphSize"), "Native maximize/minimize size became editable")
    close.set("native")
    Check(not Editable("skin:icons.windowActions.closeGlyphSize"), "Native X still exposes a custom glyph size")
    close.set("soft")
    local inset = Control(Skinning, "skin:icons.windowActions.surfaceInset")
    Repaint()
    Check(inset and inset.enabled, "a Soft X cannot edit its own surface under Native actions")
    -- The part's Reset (the inspector's status line) restores the Suite X.
    Check(Skinning.nav.SelectPart("titleButtons"), "the window buttons part cannot be selected")
    Repaint()
    local reset = Skinning.nav.ui.inspector.statusReset
    Check(reset:IsShown(), "the changed window buttons offer no reset")
    ClickReset(reset)
    Check(skin.DB.icons.windowActions.closeStyle == "bare", "window-button reset did not restore the Suite X")
end

do
    skin.SharedMedia.library = {
        List = function() return { "Linen" } end,
        Fetch = function(_, kind) return kind .. ".blp" end,
    }
    skin.Theme.IsAllSolidSurfaces = ScrollTheme.IsAllSolidSurfaces
    skin.Theme.SetSolidSurfaceScope = ScrollTheme.SetSolidSurfaceScope
    BuildSkinPage()
    do
        local styleKey, textureKey = "skin:theme.dropdownStyle", "skin:theme.dropdownTexture"
        local style, texture = Control(Skinning, styleKey), Control(Skinning, textureKey)
        Check(style and texture and Skinning.nav.SelectPart("menus"), "missing dropdown appearance controls")
        Repaint()
        Check(style.enabled and style.get() == "glass" and texture.enabled and texture.get() == "", "dropdown factory choices")
        local choices = optionsNS.SkinningStore.Row(textureKey).values()
        Check(choices[1].value == "" and choices[2].value == "background:Linen" and choices[3].texture == "statusbar.blp",
            "dropdown texture list missing backgrounds or bars")
        local radius = Control(Skinning, "skin:theme.dropdownRadius")
        local opacity = Control(Skinning, "skin:theme.dropdownOpacity")
        local source = Control(Skinning, "skin:theme.dropdownColorSource")
        local strength = Control(Skinning, "skin:theme.dropdownGlassStrength")
        local pattern = Control(Skinning, "skin:theme.dropdownTextureOpacity")
        Repaint()
        Check(radius and opacity and source and strength and pattern and strength.enabled and not pattern.enabled,
            "missing menu controls or texture opacity available without a texture")
        local live, refresh, shown = skin.DB, skin.Surface.Refresh
        local sample = { menu = { IsVisible = function() return true end } }
        skin.Surface.Refresh = function(target)
            if target == sample.menu and skin.DB.theme.colors == live.theme.colors then shown = skin.DB.theme.dropdownRadius end
        end
        optionsNS.SkinningEditors.PaintStyle(skin, sample, 0, "theme.dropdownRadius")
        Check(shown == 0 and skin.DB == live and radius.get() == -1, "hover wrote the menu radius or copied the palette")
        optionsNS.SkinningEditors.PaintStyle(skin, sample, nil, "theme.dropdownRadius")
        Check(shown == -1, "leaving the radius preview did not restore the saved corners")
        skin.Surface.Refresh = refresh
        radius.set(0)
        opacity.set(.65)
        source.set("dropdown")
        Repaint()
        Check(radius.get() == 0 and style.get() == "glass" and opacity.get() == .65 and source.get() == "dropdown",
            "square glass options changed each other")
        style.set("square")
        texture.set(choices[2].value)
        Repaint()
        Check(not strength.enabled and pattern.enabled, "glass or texture controls missed a material change")
        Check(style.get() == "square" and texture.get() == "background:Linen" and skin.DB.theme.solidTexture == ""
            and not skin.DB.theme.solidSurfaces, "dropdown choices changed the window material")
        ClickReset(Skinning.nav.ui.inspector.statusReset)
        Check(style.get() == "glass" and texture.get() == "" and radius.get() == -1 and opacity.get() == 1
            and source.get() == "popup", "menus reset kept the previous dropdown material")
    end
    local key = "skin:theme.solidTexture"
    local texture = Control(Skinning, key)
    local solid = Control(Skinning, "skin:theme.solidSurfaces")
    Repaint()
    Check(texture and texture.rowKind == "dropdown" and texture.get() == "" and not texture.enabled, "glass texture gate")
    local ui, menu = Skinning.nav.ui, {}
    local path, master = "theme.solidSurfaces", "skin:theme.solidSurfaces"
    local gear = assert(Skinning.allSettings.Current(ui).rowByKey[master].solidScopesGear)
    local anchored, combat = optionsNS.AnchoredContextMenu, optionsNS.Combat
    optionsNS.AnchoredContextMenu = function(owner, build)
        build(owner, { CreateTitle = Noop, CreateDivider = Noop,
            CreateButton = function(_, label, click) menu[label] = click end,
            CreateCheckbox = function(_, label, get, click) menu[label] = click end })
    end
    gear:GetScript("OnClick")(gear)
    optionsNS.AnchoredContextMenu = anchored
    local function Tracked() return skin.DB.menuEdits and skin.DB.menuEdits[path] end
    local function Listed()
        for _, changes in pairs(optionsNS.EditorTopBar.ListChanges(Skinning, {})) do
            for _, item in ipairs(changes) do if item == master then return true end end
        end
        return false
    end
    local function ResetScopes()
        Repaint()
        Check(not solid.get() and Skinning.rows.Changed(master) and Listed() and ui.inspector.statusReset:IsShown(),
            "material exceptions without a master switch change were missing from Reset or the change list")
        ClickReset(ui.inspector.statusReset)
        Check(not Tracked() and not Listed() and not solid.get(), "material reset kept a pending scope edit")
        for _, scope in ipairs(skin.SolidSurfaceScopes) do
            Check(skin.DB.theme.solidSurfaceScopes[scope], "material reset skipped " .. scope)
        end
    end
    menu["Select all"]()
    Check(not Tracked(), "unchanged material selection was marked as edited")
    optionsNS.Combat = function() return true end
    menu["Blizzard windows"]()
    optionsNS.Combat = combat
    Check(skin.DB.theme.solidSurfaceScopes.windows and not Tracked(), "combat changed a material scope")
    menu["Blizzard windows"]()
    Check(skin.DB.theme.solidSurfaceScopes.windows == false, "individual material scope did not change")
    ResetScopes()
    menu["Clear all"]()
    ResetScopes()
    skin.DB.theme.solidSurfaceScopes.windows = false
    Check(not Listed(), "untouched profile exception was reported as an edit")
    menu["Select all"]()
    Check(Tracked() and not Listed(), "selecting all did not track a real change back to defaults")
    skin.DB.menuEdits[path] = nil
    solid.set(true)
    Repaint()
    local choices = optionsNS.SkinningStore.Row(key).values()
    Check(texture.enabled and choices[1].value == "" and choices[2].value == "background:Linen"
        and choices[3].value == "statusbar:Linen" and choices[3].texturePreview == "statusbar.blp", "texture choices")
    texture.set(choices[2].value)
    Check(skin.DB.theme.solidTexture == "background:Linen" and optionsNS.SkinningStore.Changed(key), "texture setter")
    local library = skin.SharedMedia.library
    skin.SharedMedia.library = nil
    local missing = optionsNS.SkinningStore.Row(key).values()
    Check(#missing == 2 and missing[2].value == "background:Linen", "temporarily unavailable texture was lost")
    skin.SharedMedia.library = library
    Check(optionsNS.SkinningStore.Row(key).values()[2].texture == "background.blp", "later texture registration was ignored")
    Check(Skinning.nav.SelectPart("material"), "material part missing")
    Repaint()
    ClickReset(Skinning.nav.ui.inspector.statusReset)
    Check(texture.get() == "" and not solid.get(), "material reset kept its texture")
end

------------------------------------------------------------------ Scroll behavior and its independent bounce toggle
do
    BuildSkinPage()
    local mode, bounce = Control(Skinning, "skin:theme.smoothScrolling"), Control(Skinning, "skin:theme.scrollEdgeBounce")
    Repaint()
    Check(mode and mode.rowKind == "dropdown" and mode.get() == "smooth", "default scroll behavior missing")
    Check(bounce and bounce.enabled == false, "bounce is actionable outside adaptive mode")
    mode.set("native")
    Check(mode.get() == "native" and skin.DB.theme.smoothScrolling == false, "native scroll mode was not saved")
    mode.set("adaptive")
    Repaint()
    Check(mode.get() == "adaptive" and skin.DB.theme.smoothScrolling == true and bounce.enabled,
        "adaptive scroll mode did not enable smoothing and its bounce control")
    bounce.set(false)
    Check(bounce.get() == false and mode.get() == "adaptive", "bounce toggle changed scroll behavior")
    -- The part's Reset (the old Appearance section's reset) restores the scroll defaults.
    Check(Skinning.nav.SelectPart(Skinning.registry.PartOf("skin:theme.smoothScrolling").key), "the scroll part cannot be selected")
    Repaint()
    local reset = Skinning.nav.ui.inspector.statusReset
    Check(reset:IsShown(), "the changed scroll settings offer no reset")
    ClickReset(reset)
    Check(mode.get() == "smooth" and bounce.get() == true, "appearance section reset did not restore scroll defaults")
end

------------------------------------------------------------------ Fonts: the part's reset and its status
do
    local lines = {}
    local font = T.Font
    T.Font = function(...)
        local line = font(...)
        lines[#lines + 1] = line
        return line
    end
    local typography = skin.Typography
    BuildSkinPage()
    local choice = assert(Control(Skinning, "skin:font.face"))
    local path = assert(Control(Skinning, "skin:font.path"))
    choice.set("custom")
    path.set("Interface\\Fonts\\Mine.ttf")
    choice.set("arial")
    Check(typography.GetSelection() == "arial" and skin.DB.typography.followMSUF == false,
        "the visible font choice did not change")
    -- The Fonts part's Reset (the old section reset) restores the font choice, not just the face.
    Check(Control(Skinning, "skin:font.face") and Skinning.nav.SelectPart("fonts"), "the Fonts part cannot be shown")
    Repaint()
    local reset = Skinning.nav.ui.inspector.statusReset
    Check(reset:IsShown(), "the Fonts part offers no reset")
    ClickReset(reset)
    Check(typography.GetSelection() == "msuf" and skin.DB.typography.followMSUF == true,
        "Reset section left the custom font choice: " .. typography.GetSelection())
    Check(skin.DB.typography.customPath == "" and skin.DB.typography.face == skin.Defaults.typography.face,
        "Reset section left the custom path or face")
    -- An unusable font is reported under the custom font path (the engine records why).
    local function Status()
        for _, line in ipairs(lines) do
            if type(line.text) == "string" and line.text:find("chosen font", 1, true) then return line.text end
        end
    end
    Check(Skinning.nav.Reveal("skin:font.path", { quiet = true }), "the custom font path cannot be revealed")
    Repaint()
    Check(Status() == nil, "the Fonts section shows a problem with a working font")
    Check(typography.SetSelection("custom") and typography.GetStatus().error == "invalid-path", "fixture: no font problem")
    Repaint()
    Check(Status(), "the Fonts section does not show the font problem")
    T.Font = font
end

-- Master, Blizzard windows and Suite windows retain distinct preferences.
do
    BuildSkinPage()
    local windows = Control(Skinning, "skin:enabled.windows")
    Check(windows and windows.get() == true, "the Blizzard windows switch has no control")
    windows.set(false)
    Check(optionsNS.SkinningEnabled() and not skin.DB.blizzardWindowsEnabled, "native switch disabled the engine")
    Suite.Skin.SetEnabled(false)
    optionsNS.SetSkinningEnabled(false)
    optionsNS.SetSkinningEnabled(true)
    Check(not Suite.Skin.WindowsEnabled() and not skin.DB.blizzardWindowsEnabled,
        "master cycle overwrote a window preference")
    Suite.Skin.SetEnabled(true)
    optionsNS.SetSkinningEnabled(false)
    Check(not Suite.Skin.Acquire("masterProbe") and not Suite.Skin.WindowsEnabled(), "cached Suite skin ignored master")
    optionsNS.SetSkinningEnabled(true)
end

------------------------------------------------------------------ Skinning: Reset page
do
    local factoryLook = skin.Defaults.theme.look
    for _, switches in ipairs({ { false, false }, { true, true }, { false, true }, { true, false } }) do
        local windows, suiteWindows = switches[1], switches[2]
        Check(S.ApplyGlobalLook("midnight") and Suite.DB.suite.globalLook == "midnight", "fixture: look not set")
        skin.DB.theme.look = "midnight"
        skin.DB.enabled, skin.DB.blizzardWindowsEnabled = windows, not windows
        Check(Suite.Skin.SetEnabled(suiteWindows), "fixture: the Suite windows switch was refused")
        skin.DB.theme.nativeSystemChatColor = suiteWindows
        Check(optionsNS.ResetSkinPage(), "Reset page was refused")
        Check(skin.DB.theme.nativeSystemChatColor == suiteWindows, "Skinning reset changed Chat system colors")
        Check(skin.DB.theme.look == factoryLook, "Reset page kept the old skin look")
        Check(Suite.DB.suite.globalLook == factoryLook, "Reset page left the Suite on the old look: "
            .. tostring(Suite.DB.suite.globalLook))
        Check(skin.DB.enabled == windows and skin.DB.blizzardWindowsEnabled == (not windows) and Suite.Skin.enabled == suiteWindows
            and Suite.RootDB.skinEnabled == suiteWindows,
            ("Reset page changed the Skinning switches (%s/%s)"):format(tostring(windows), tostring(suiteWindows)))
    end
    Suite.Skin.SetEnabled(true)
end

-- A window style of its own (setup, Skin step) belongs to the windows: the Suite keeps the look of its preset.
do
    local old, factoryLook = Suite.Presets.PageDefaults, skin.Defaults.theme.look
    Suite.Presets.PageDefaults = function() return {}, nil, nil, "midnight" end
    Check(optionsNS.ResetSkinPage() and Suite.DB.suite.globalLook == "midnight" and skin.DB.theme.look == factoryLook,
        "Reset page gives the whole Suite the look of the windows: " .. tostring(Suite.DB.suite.globalLook))
    Suite.Presets.PageDefaults = old
    Check(optionsNS.ResetSkinPage(), "Reset page was refused")
end

do
    local old = Suite.Presets.PageDefaults
    Suite.Presets.PageDefaults = function() return {}, "blizzard" end
    Suite.BlizzardSkinCompact = "test-skin"
    skin.ProfileIO = { PrepareProfile = function(text)
        assert(text == "test-skin")
        local profile = skin.CopyValue(skin.Defaults)
        profile.theme.look = "midnightDark"
        profile.icons.microMenu.spacing = 11
        profile.characterDetails.view = "list"
        return profile
    end }
    local tooltip = skin.DB.theme.tooltipLayout
    local bags = S.Config("bags")
    bags.enabled, bags.look = true, 1
    Check(optionsNS.ResetSkinPage() and skin.DB.icons.microMenu.spacing == 11 and skin.DB.theme.look == "midnightDark"
        and skin.DB.theme.tooltipLayout == tooltip, "skin reset ignored the selected preset or crossed page scope")
    Check(bags.look == 1, "skin reset repainted another page")
    skin.DB.characterDetails.view = "modern"
    optionsNS.SkinPageKit.ResetCharacter()
    Check(skin.DB.characterDetails.view == "list", "Character Panel missed the installed skin preset")
    Suite.Presets.PageDefaults = old
    skin.ProfileIO = nil
end

------------------------------------------------------------------ module page reset keeps "enabled"
-- The factory reset replaces the profile (Database.StageFactoryReset) and
-- starts every module from the catalog; the page reset must not.
do
    local ids = {}
    for _, id in ipairs(Suite.SuiteOrder) do
        if S.catalog[id].page == "suite_qualityOfLife" then ids[#ids + 1] = id end
    end
    Check(#ids > 9, "fixture: Quality of Life lists too few modules")
    local probe = {}
    local function Flip()
        for _, id in ipairs(ids) do
            local config, rules = S.Config(id), S.catalog[id].rules
            config.enabled = not rules.enabled.default
            for key, rule in pairs(rules) do
                if key ~= "enabled" and type(rule.default) == "boolean" and not probe[id] then
                    probe[id] = key
                    config[key] = not rule.default
                end
            end
        end
    end
    Flip()
    Check(M.ResetPageToDefaults("suite_qualityOfLife"), "Quality of Life page reset failed")
    local probed = 0
    for _, id in ipairs(ids) do
        local rule = S.catalog[id].rules.enabled
        Check(S.Config(id).enabled == not rule.default, "a page reset switched " .. id .. " back to its factory state")
        if probe[id] then
            probed = probed + 1
            local expected = S.catalog[id].rules[probe[id]].default
            if optionsNS.QoLOwners.PageFor(id) then expected = not expected end
            Check(S.Config(id)[probe[id]] == expected, "page reset crossed owner for " .. id .. "." .. probe[id])
        end
    end
    Check(probed > 5, "fixture: too few modules had a second setting")
    -- One module, directly: off stays off, and on stays on.
    local id = ids[1]
    for _, state in ipairs({ false, true }) do
        S.Config(id).enabled = state
        Check(S.Reset(id) and S.Config(id).enabled == state, "S.Reset changed whether " .. id .. " runs")
    end
    -- The factory reset starts again from the catalog.
    for _, moduleId in ipairs(ids) do S.Config(moduleId).enabled = not S.catalog[moduleId].rules.enabled.default end
    Check(Suite.Database.StageFactoryReset(), "the factory reset was refused")
    for _, moduleId in ipairs(ids) do
        Check(Suite.DB.suite.modules[moduleId].enabled == S.catalog[moduleId].rules.enabled.default,
            "the factory reset kept " .. moduleId .. " switched the other way")
    end
end

print("Suite skin resets: " .. checks .. " checks passed")
