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
    "Positions", "Floating", "CompleteMessages", "Window", "PreviewSnapshot", "Preview" }) do
    assert(loadfile(root .. "/MSUF_Suite_Chat/" .. file .. ".lua"))("MSUF_Suite_Chat", runtime)
end
Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
GENERAL_CHAT_DOCK = {}
local menuHook = hooksecurefunc
hooksecurefunc = function(name, callback)
    if name == "FCF_SetChatWindowFontSize" or name == "FCFDock_SelectWindow" or name == "FCFDock_UpdateTabs"
        or name == "FCF_StopDragging" or name == "FCF_SetWindowName" or name == "FCF_Close" then return end
    return menuHook(name, callback)
end
BNGetNumFriends = function() return 0, 0 end
C_FriendList = { GetNumOnlineFriends = function() return 0 end }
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
F.M.pages.suite_chat.build(ctx)
if ctx.fixedPreview.record.onActivate then ctx.fixedPreview.record.onActivate() end
local function Refresh() for _, fn in ipairs(ctx.refreshers) do fn() end end
Refresh()
do
    local guildAlert
    for _, widget in ipairs(ctx.widgets) do
        local row = rawget(widget, "row")
        if row and row.id == "guildMemberNotify" then guildAlert = widget end
    end
    assert(guildAlert and guildAlert.rowKind == "toggle" and guildAlert.meta.sectionId == "suite_chat_tools",
        "the native guild notification switch must be in Chat tools")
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
    assert(control and control.rowKind == "toggle" and control.meta.sectionId == "suite_chat_tools")
    assert(control.tooltip.body == "Uses Blizzard yellow for system messages, including guild login messages.")
    local previous, theme = _G.MapkoSkin, { nativeSystemChatColor = false }
    _G.MapkoSkin = { addonName = "MSUF_Suite_Skin", DB = { theme = theme }, Theme = {
        SetAppearance = function(key, value) theme[key] = value end,
    } }
    assert(control.get() == false)
    control.set(true)
    assert(control.get() == true and theme.nativeSystemChatColor == true)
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
    local searchRows = {}
    P.AppendSearchActionRows(searchRows, F.M.pages)
    for _, row in ipairs(searchRows) do
        local entry = row.controlId and controls[row.controlId:match("([^.]+)$")]
        if entry and (row.label == "Guild login messages" or row.label == "Blizzard color for system messages") then
            assert(row.controlId == entry.widget.meta.controlId and row.settingKey == entry.widget.meta.settingKey)
            entry.found = true
        end
    end
    assert(controls.guildMemberNotify.found and controls.nativeSystemChatColor.found)
end
local button = assert(F.registeredControls["menu2.suite_chat.chat.look.7"], "Immersive has no exact button target")
assert(button.registeredMeta.sectionId == "suite_chat_look", "Immersive points to another accordion")
button.scripts.OnClick(button)
Refresh()
local config = S.Config("chat")
assert(config.look == 7 and config.panelGradient and config.messageFading and config.coloredUnreadTabs,
    "clicking Immersive did not apply its complete preset")
assert(not P.Gates.chat(P.catalog.chat.rules.panelTexture), "gradient ignored an enabled texture selector")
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
assert(P.Set("chat", "look", 2))
Refresh()
assert(not config.panelGradient and not config.minimalChrome and not config.messageFading and config.idleSeconds == 0,
    "returning to a normal look kept Immersive behavior")
assert(not gradients[1]:IsShown() and not gradients[2]:IsShown(), "flat look retained its preview gradient")
assert(P.Gates.chat(P.catalog.chat.rules.panelTexture), "flat look did not restore the texture selector")
assert(not P.Gates.chat(P.catalog.chat.rules.idleIgnoreProgress), "idle quiet progress enabled without an idle fade")
local combat = InCombatLockdown
InCombatLockdown = function() return true end
button.scripts.OnClick(button)
assert(config.look == 2, "preset button wrote settings in combat")
InCombatLockdown, CreateFrame = combat, create
print("Immersive real page click, exact target, preview refresh, preset exit and combat refusal passed")
