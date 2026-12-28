-- Build the real Chat page: the new preset's button, preview and gates must
-- follow stored settings through a click, refresh and a return to a flat look.
local root = assert(arg[1])
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local P, S = F.optionsNS, F.S
-- Use the runtime surface painters now shared by the interactive preview.
local runtime = { NS = P.Suite, Suite = S }
assert(loadfile(root .. "/MSUF_Suite_Modules/Runtime.lua"))("MSUF_Suite_Modules", {})
assert(loadfile(root .. "/MSUF_Suite_Modules/Surfaces.lua"))("MSUF_Suite_Modules", {})
for _, file in ipairs({ "Shared", "HeaderClock", "InputAnimation", "Appearance", "MinimalChrome", "Unread", "Sidebar",
    "ToolbarGeometry", "Toolbar", "Positions", "Floating", "CompleteMessages", "Window", "PreviewSnapshot", "Preview" }) do
    assert(loadfile(root .. "/MSUF_Suite_Chat/" .. file .. ".lua"))("MSUF_Suite_Chat", runtime)
end
Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
GENERAL_CHAT_DOCK = CreateFrame("Frame", nil, UIParent)
GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES = {}
if ChatFrame1 then ChatFrame1.CombatLogQuickButtonFrame = false end
local menuHook = hooksecurefunc
hooksecurefunc = function(name, callback)
    if name == "FCF_SetChatWindowFontSize" or name == "FCFDock_SelectWindow" or name == "FCFDock_UpdateTabs"
        or name == "FCF_StopDragging" or name == "FCF_SetWindowName" or name == "FCF_Close" then return end
    return menuHook(name, callback)
end
BNGetNumFriends = function() return 0, 0 end
C_FriendList = { GetNumOnlineFriends = function() return 0 end }
-- Client globals the true preview sample reads (Pages/Chat/ChatPreviewText.lua).
ChatTypeInfo = ChatTypeInfo or { SYSTEM = { r = 1, g = 1, b = 0 }, GUILD = { r = .25, g = 1, b = .25 },
    PARTY = { r = .667, g = .667, b = 1 }, WHISPER = { r = 1, g = .5, b = 1 } }
RAID_CLASS_COLORS = RAID_CLASS_COLORS or {}
date = date or os.date
TimeUtil = TimeUtil or { BetterDate = function(format, stamp) return date(format, stamp) end }
C_Item = C_Item or {}
C_Item.GetItemNameByID = C_Item.GetItemNameByID or function() return nil end
C_CVar = C_CVar or {}
C_CVar.GetCVar = C_CVar.GetCVar or function() return nil end
GetClassAtlas = GetClassAtlas or function() return nil end
GetGameTime = GetGameTime or function() return 9, 28 end
UnitName = UnitName or function() return "Mapko" end
-- Font API behavior belongs to the real-host interactive preview contract.
S.ChatStylePreviewFonts = function() end
local create, textures = CreateFrame, {}
CreateFrame = function(...)
    local frame = create(...)
    frame.CombatLogQuickButtonFrame, frame.visual, frame.visibleLines, frame.entry = false, false, false, false
    local texture = frame.CreateTexture
    function frame:CreateTexture(...)
        local part = texture(self, ...)
        function part:SetGradient(direction, left, right)
            self.gradient = { direction, left, right }
        end
        textures[#textures + 1] = part
        return part
    end
    return frame
end
if SUITE_CHAT_OPTIONS_FIXTURE then return F end
assert(P.Set("chat", "look", 2))
OPTION_TOOLTIP_GUILDMEMBER_ALERT = "Blizzard guild login tooltip"
local ctx = { key = "suite_chat", width = 720, refreshers = {}, widgets = {}, sections = {}, pageItems = {} }
F.SetCurrent(ctx)
-- Pattern v2: the page is the editor shell; this fixture builds its preview
-- and the Chat editor's own rows (ChatEditor) without the shell.
P.W.PageBuilder(ctx)
local previewHost = CreateFrame("Frame")
previewHost:SetSize(700, 400)
P.ChatPreview.Build(ctx, previewHost)
local editorRows = {}
local function EditorRow(id, key, section)
    local row = { frame = CreateFrame("Frame"), widgets = {} }
    P.ChatEditor.adapter.Editors[id]({ ctx = ctx, sectionId = section, controlWidth = 400, width = 440 }, row, { keys = { key } })
    editorRows[key] = row
    return row
end
EditorRow("guildMemberAlertRow", "cvar:guildMemberNotify", "suite_chat_messages_shown")
EditorRow("systemMessageColorRow", "skin:theme.nativeSystemChatColor", "suite_chat_messages_colors")
EditorRow("timestampRow", "cvar:showTimestamps", "suite_chat_timestamps_text")
local function Refresh() for _, fn in ipairs(ctx.refreshers) do fn() end end
Refresh()
do
    local guildAlert
    for _, widget in ipairs(ctx.widgets) do
        local row = rawget(widget, "row")
        if row and row.id == "guildMemberNotify" then guildAlert = widget end
    end
    assert(guildAlert and guildAlert.rowKind == "toggle" and guildAlert.meta.sectionId == "suite_chat_messages_shown",
        "the native guild notification switch must be in Messages > When shown")
    assert(guildAlert.row.label == "Guild login messages"
        and guildAlert.tooltip.title == guildAlert.row.label and guildAlert.tooltip.body == OPTION_TOOLTIP_GUILDMEMBER_ALERT)
    local native, previous = "0", C_CVar
    C_CVar = {
        GetCVar = function(key) return key == "guildMemberNotify" and native or nil end,
        SetCVar = function(key, value) assert(key == "guildMemberNotify") native = value end,
    }
    assert(guildAlert.get() == false)
    guildAlert.set(true)
    assert(native == "1" and guildAlert.get() == true and S.Config("chat").guildMemberNotify == nil)
    guildAlert.set(false)
    assert(native == "0")
    native = nil
    guildAlert.set(true)
    assert(native == nil, "opening Chat settings must not set up an unsupported CVar")
    C_CVar = previous
end
do
    local control
    for _, widget in ipairs(ctx.widgets) do
        local row = rawget(widget, "row")
        if row and row.id == "nativeSystemChatColor" then control = widget end
    end
    assert(control and control.rowKind == "toggle" and control.meta.sectionId == "suite_chat_messages_colors")
    assert(control.tooltip.body == "Uses Blizzard yellow for system messages, including guild login messages.")
    assert(control.enabled == false and control.disabledReason() == P.Tr("Enable skinning to edit the system message color."),
        "missing skin left the system color editable")
    local previous, status = _G.MapkoSkin, "applied"
    local skin = { addonName = "MSUF_Suite_Skin", Client = P.Suite.Client, path = "",
        IsCombatLocked = P.Combat, Safety = P.Suite.AppearancePrimitives.Safety }
    for _, file in ipairs({ "Core/Defaults", "Core/DefaultsLooks", "Core/Registry", "Core/Theme", "Rendering/Geometry" }) do
        assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file .. ".lua"))(skin.addonName, skin)
    end
    skin.DB = skin.CopyValue(skin.Defaults)
    _G.MapkoSkin = skin
    local theme, micro = skin.DB.theme, skin.DB.icons.microMenu
    local yellow = { .8, .7, .1, 1 }
    theme.colors.blizzardYellow, theme.preset = yellow, "dark"
    Refresh()
    assert(control.enabled and control.get() == false)
    local key = "skin:color.blizzardYellow"
    local mod = P.EditorRegistry.Modules().chat
    local entry = assert(mod.search.EntryFor(key))
    assert(entry.sectionId == control.meta.sectionId and entry.key == key)
    skin.Adapters = { GetStatus = function(id) assert(id == "chatFrames") return status end }
    local cancel = assert(mod.adapter.HostColor(key))
    local saved = assert(cancel.captureState())
    cancel.set(.2, .4, .6, .5)
    assert(yellow[1] == .2 and yellow[4] == .5 and theme.preset == "custom" and theme.look == "custom" and micro.preset == "custom",
        "editing the shared yellow did not detach the look")
    cancel.restoreState(saved)
    assert(yellow[1] == .8 and yellow[4] == 1 and theme.preset == "dark" and theme.look == "cleanModern"
        and micro.preset == "modern" and skin.DB.menuEdits == nil,
        "Cancel detached the skin look or left an edit marker")
    assert(skin.Theme.SetClassColor("microIcon", true) and micro.preset == "custom")
    local pending = assert(cancel.captureState())
    assert(theme.classColorBase.microPreset == "modern", "class color did not retain the Micro Bar preset")
    cancel.set(.2, .4, .6, .5)
    assert(theme.classColorBase.microPreset == "")
    cancel.restoreState(pending)
    assert(skin.Theme.SetClassColor("microIcon", false) and micro.preset == "modern", "Cancel lost the waiting Micro Bar preset")
    status = "disabled"
    local unavailable, why = mod.adapter.HostColor(key)
    assert(not unavailable and why and why:lower():find("chat"), "inactive chat skin exposed the shared yellow")
    status = "applied"
    local target = assert(mod.adapter.HostColor(key))
    assert(target.settingKey == "msufsuite.skin.color.blizzardYellow" and target.get() == .8)
    local history, steps = P.WithHistory, {}
    P.WithHistory = function(_, source, write) steps[#steps + 1] = source return write() end
    target.set(.3, .4, .5, 1)
    assert(target.get() == .3 and steps[1] == "suite:skin.color.blizzardYellow" and #steps == 1)
    control.set(true)
    P.WithHistory = history
    assert(control.get() == true and theme.nativeSystemChatColor == true)
    assert(steps[2] == "suite:skin.theme.nativeSystemChatColor" and #steps == 2, "native mode bypassed history")
    local blocked, reason = mod.adapter.HostColor(key)
    assert(not blocked and reason, "native mode must explain why the shared color is unavailable")
    _G.MapkoSkin = previous
end
do
    local controls = {}
    for index, widget in ipairs(ctx.widgets) do
        local row = rawget(widget, "row")
        if row and row.id then controls[row.id] = { widget = widget, index = index } end
    end
    assert(controls.guildMemberNotify.index + 1 == controls.nativeSystemChatColor.index
        and controls.nativeSystemChatColor.index < controls.timestamp.index)
    -- Both are found by name from the Chat editor registry (host entries) and land on their group.
    local search = P.EditorRegistry.Modules().chat.search
    for key, id in pairs({ ["cvar:guildMemberNotify"] = "guildMemberNotify",
        ["skin:theme.nativeSystemChatColor"] = "nativeSystemChatColor" }) do
        local entry = search.EntryFor(key)
        assert(entry and entry.sectionId == controls[id].widget.meta.sectionId
            and entry.label == controls[id].widget.row.label, "search misses " .. key)
    end
end
-- Moved from suite_options_menu_contract (old accordion): Blizzard's timestamp
-- dropdown in Timestamps > Text, bound to the native CVar, never to Suite settings.
do
    local timestamp
    for _, widget in ipairs(ctx.widgets) do
        if widget.meta and widget.meta.settingKey == "showTimestamps" then timestamp = widget end
    end
    assert(timestamp and timestamp.rowKind == "dropdown" and timestamp.meta.sectionId == "suite_chat_timestamps_text",
        "chat timestamps must be a dropdown bound to Blizzard's setting")
    local native, get, set = "none", C_CVar.GetCVar, C_CVar.SetCVar
    C_CVar.GetCVar = function(key) if key == "showTimestamps" then return native end return get(key) end
    C_CVar.SetCVar = function(key, value) assert(key == "showTimestamps") native = value end
    for _, name in ipairs({ "HHMM", "HHMMSS", "HHMM_AMPM", "HHMMSS_AMPM", "HHMM_24HR", "HHMMSS_24HR" }) do
        _G["TIMESTAMP_FORMAT_" .. name] = "format-" .. name
    end
    assert(#timestamp.meta.values() == 7 and timestamp.get() == "none")
    timestamp.set(TIMESTAMP_FORMAT_HHMM_24HR)
    assert(native == TIMESTAMP_FORMAT_HHMM_24HR and timestamp.get() == native and S.Config("chat").timestamp == nil,
        "Suite timestamp dropdown did not update the native CVar")
    local chat, config, instance = runtime.Chat, S.Config("chat"), S.instances.chat
    local name, realm = UnitName, GetRealmName
    UnitName, GetRealmName = function() return "Player", "Test" end, function() return "Realm" end
    Constants.CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " }
    chat.RefreshNativeTimestamp = function() end
    chat.M.context, chat.M.config, chat.M.active = S.NewContext("chat"), config, true
    S.instances.chat = chat.M
    local enabled = config.enabled
    config.enabled, config.hideNativeTimestamps = true, true
    chat.ApplyClockSettings()
    Refresh()
    assert(native == "none" and timestamp.enabled == false, "timestamp dropdown enabled under Hide")
    assert(timestamp.disabledReason():find(P.Tr(P.catalog.chat.rules.hideNativeTimestamps.label), 1, true))
    assert(timestamp.get() == TIMESTAMP_FORMAT_HHMM_24HR, "temporary override hid the saved format")
    timestamp.set(TIMESTAMP_FORMAT_HHMMSS)
    assert(native == "none", "a stale selection overrode Hide")
    config.hideNativeTimestamps = false
    chat.ApplyClockSettings()
    Refresh()
    assert(timestamp.enabled and timestamp.get() == TIMESTAMP_FORMAT_HHMM_24HR and timestamp.get() == native)
    local window = EditorRow("craftingWindowRow", "ownTradeskillsWindow", "suite_chat_tools").widgets[1]
    Refresh()
    assert(window.enabled == false and window.disabledReason():find(P.Tr(P.catalog.chat.rules.ownTradeskillsOnly.label), 1, true))
    config.ownTradeskillsOnly = true
    Refresh()
    assert(window.enabled)
    chat.M.active, config.enabled, config.hideNativeTimestamps = false, false, true
    Refresh()
    assert(not window.enabled and timestamp.enabled and timestamp.get() == native, "inactive Chat held the CVar")
    config.enabled, config.hideNativeTimestamps, config.ownTradeskillsOnly = enabled, false, false
    S.instances.chat, UnitName, GetRealmName = instance, name, realm
    C_CVar.GetCVar, C_CVar.SetCVar = get, set
end
-- Clear saved chat history (link row under "Save chat history") works while the
-- Chat module is off: it asks first, then loads MSUF_Suite_Chat; only Yes clears.
do
    EditorRow("historyRow", "saveHistory", "suite_chat_features_history")
    local clear
    for id, widget in pairs(F.registeredControls) do
        if id:find("suite_chat", 1, true) and id:find("clearHistory", 1, true) then clear = widget end
    end
    assert(clear and clear.scripts.OnClick and clear.registeredMeta.sectionId == "suite_chat_features_history",
        "the Chat page has no Clear saved chat history link row")
    local loadAddOn, cleared, loaded = C_AddOns.LoadAddOn, 0, false
    local instance = S.instances.chat
    S.instances.chat = nil
    C_AddOns.LoadAddOn = function(name)
        if name ~= "MSUF_Suite_Chat" then return loadAddOn(name) end
        loaded = true
        S.instances.chat = { ClearHistory = function() cleared = cleared + 1 end }
        return true
    end
    local previousGeneric, previousConfirm, asked = _G.StaticPopup_ShowCustomGenericConfirmation, S.Confirm, nil
    S.Confirm = nil
    _G.StaticPopup_ShowCustomGenericConfirmation = function(data) asked = data end
    clear.scripts.OnClick(clear)
    assert(asked and asked.text_arg1 == P.Tr(
        "Delete this character's saved messages in all chat windows, whisper archive and typed lines? This cannot be undone.")
        and not loaded and cleared == 0, "Clear saved chat history cleared without asking")
    asked.callback()
    assert(loaded and cleared == 1, "clearing chat history needed the Chat module to be running")
    C_AddOns.LoadAddOn, S.instances.chat = loadAddOn, instance
    _G.StaticPopup_ShowCustomGenericConfirmation, S.Confirm = previousGeneric, previousConfirm
end
-- The Immersive look is a choice of the Style preset dropdown (the one-click buttons are gone).
assert(P.Set("chat", "look", 7))
Refresh()
local config = S.Config("chat")
assert(config.look == 7 and config.panelGradient and config.messageFading and config.coloredUnreadTabs,
    "clicking Immersive did not apply its complete preset")
assert(P.Gates.chat(P.catalog.chat.rules.idleIgnoreProgress), "idle quiet progress unavailable while idle fade is on")
local visual = ctx.chatPreview.visual
local gradients = { visual.gradientLeft, visual.gradientRight }
assert(#gradients == 2 and gradients[1]:IsShown() and gradients[2]:IsShown(), "preview did not show two gradient halves")
assert(gradients[1].gradient[2][4] == config.panelAlpha / 100 and gradients[2].gradient[3][4] == 0,
    "minimal preview did not fade its left background to the right")
assert(gradients[1]:GetWidth() == 50, "minimal preview lost its short left margin")
assert(math.abs(gradients[1].gradient[3][4] - config.panelAlpha / 100) < 1e-9,
    "preview alpha differs from its stored setting")
local count = #textures
Refresh()
assert(#textures == count, "refresh allocated another preview texture")
assert(P.Set("chat", "look", 9))
Refresh()
assert(config.look == 9 and config.headerToolbar and config.separateHeader and not config.toolbarHoverOnly and not config.minimalChrome)
assert(config.tabAccent and config.hideTabArt and not config.tabPanel and config.font == "" and config.tabFont == "")
assert(config.panelColor == "21160e" and visual.innerEdges[1]:IsShown() and visual.innerEdges[4]:IsShown())
assert(visual.caption:IsShown() and visual.headerRule:IsShown() and visual.thumb:IsShown())
local inner = visual.innerEdges[1]
assert(P.Set("chat", "look", 10))
Refresh()
assert(not visual.caption:IsShown() and not visual.thumb:IsShown())
assert(config.look == 10 and config.panelColor == "100f0d" and config.tabActiveColor == "ffd15d")
assert(visual.innerEdges[1] == inner and inner:IsShown() and not config.headerToolbar and not config.toolbarHoverOnly)
assert(P.Set("chat", "look", 2))
Refresh()
assert(not config.panelGradient and not config.minimalChrome and not config.messageFading and config.idleSeconds == 0,
    "returning to a normal look kept Immersive behavior")
assert(not gradients[1]:IsShown() and not gradients[2]:IsShown(), "flat look retained its preview gradient")
assert(not inner:IsShown() and not config.insetBorder and not config.toolbarHoverOnly)
assert(not P.Gates.chat(P.catalog.chat.rules.idleIgnoreProgress), "idle quiet progress enabled without an idle fade")
local combat = InCombatLockdown
InCombatLockdown = function() return true end
P.Set("chat", "look", 7)
assert(config.look == 2, "the look wrote settings in combat")
InCombatLockdown, CreateFrame = combat, create
print("Immersive real page click, exact target, preview refresh, preset exit and combat refusal passed")
