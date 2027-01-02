local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local module, chat
local restored, reported = {}, {}
local deferredFrame
-- Suite-created regions remember their parent.
local function Widget(parent)
    local w = { parent = parent, shown = true, points = {} }
    function w:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function w:SetHeight() end
    function w:SetWidth() end
    function w:SetSize(width, height) self.width, self.height = width, height end
    function w:EnableMouse(enabled) self.mouse = enabled end
    function w:SetScale(scale) self.scale = scale end
    function w:SetFrameLevel(level) self.level = level end
    function w:SetColorTexture() end
    function w:SetTextColor() end
    function w:SetText(value) self.text = value end
    function w:Show() self.shown = true end
    function w:Hide() self.shown = false end
    return w
end
local gamepadUI = false
local suite = {
    -- MSUF_Suite_Modules/Dialogs.lua: WoW Forever's Gamepad UI.
    GamepadUI = function() return gamepadUI end,
    Dispatch = Support.Dispatcher(reported),
    Install = function(id, value)
        if id == "dailyComfort" then module = value else assert(id == "chatComfort"); chat = value end
    end,
    RestoreCVar = function(_, key) restored[key] = (restored[key] or 0) + 1 end,
    Finite = function(value) return type(value) == "number" and value == value end,
    Public = function() return true end,
    Text = function(value) return value end,
    SetFont = function() end,
    CreateTexture = function(parent) return Widget(parent) end,
    CreateFontString = function(parent) return Widget(parent) end,
    CreateFrame = function(_, _, parent)
        if parent then return Widget(parent) end
        deferredFrame = { events = {} }
        function deferredFrame:SetScript(_, callback) self.callback = callback end
        function deferredFrame:RegisterEvent(event) self.events[event] = true end
        function deferredFrame:UnregisterEvent(event) self.events[event] = nil end
        return deferredFrame
    end,
}
local combat, queued = false, 0
suite.Queue = function(id) assert(id == "chatComfort"); queued = queued + 1 end
Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
local boxEvents = {}
EventRegistry = { RegisterCallback = function(_, event, callback) boxEvents[event] = callback end }
local ns = {
    Safety = { IsForbidden = function() return false end },
    IsCombatLocked = function() return combat end,
    InCombat = function() return combat end,
    Client = { isForever = false, SupportsEvent = function() return true end },
    Dispatch = suite.Dispatch,
    Finish = function(callback, ...) return true, callback(...) end,
}
local panels = Support.UIPanels(function() return combat end)
local function Context()
    local context = { events = {}, applied = {} }
    function context:Event(name, callback) self.events[name] = callback end
    function context:RemoveEvent(name) self.events[name] = nil end
    function context:CVar(key, value)
        self.applied[key] = value
        self.calls = (self.calls or 0) + 1
        return true
    end
    return context
end
local function Frame()
    local frame = { shown = false, events = { SCREENSHOT_SUCCEEDED = true }, hooks = {} }
    function frame:IsShown() return self.shown end
    function frame:IsProtected() return true end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false; if self.hooks.OnHide then self.hooks.OnHide() end end
    function frame:HookScript(name, callback) self.hooks[name] = callback end
    function frame:IsEventRegistered(name) return self.events[name] == true end
    function frame:RegisterEvent(name) self.events[name] = true end
    function frame:UnregisterEvent(name) self.events[name] = nil end
    return frame
end

ActionStatus = Frame()
MerchantFrame = Frame()
CharacterFrame = Frame()
-- Blizzard saves the auction house filters per character (g_auctionHouseFilters,
-- Blizzard_AuctionHouseUI); the helper must never write them.
AuctionHouseFrame = Frame()
AuctionHouseFrame.SearchBar = { updates = 0, OnFilterToggled = function(self) self.updates = self.updates + 1 end,
    FilterButton = { resets = 0, Reset = function(self) self.resets = self.resets + 1 end } }
AUCTION_HOUSE_FILTER_CURRENTEXPANSION_ONLY = "Current Expansion Only"
Enum = { AuctionHouseFilter = { CurrentExpansionOnly = 7 } }
g_auctionHouseFilters = { filters = { [7] = false } }
DELETE_ITEM_CONFIRM_STRING = "DELETE"
StaticPopupDialogs = {
    DELETE_GOOD_ITEM = { OnShow = function() end },
    DELETE_GOOD_QUEST_ITEM = { OnShow = function() end },
}
-- hooksecurefunc as the client runs it: the global (or table field) is
-- replaced by a wrapper; anything holding the original keeps the original.
hooksecurefunc = function(owner, key, callback)
    if type(owner) == "string" then
        local original = _G[owner]
        _G[owner] = function(...) original(...); key(...) end
        return
    end
    local original = owner[key]
    owner[key] = function(...) original(...); callback(...) end
    owner.postHook = callback
end
-- Blizzard_ChatFrameBase creates its chat frames before any addon loads.
local function ChatFrame()
    local frame = { fading = true, calls = 0, timeVisible = 120, fadeDuration = 3 }
    function frame:GetFading() return self.fading end
    function frame:SetFading(value) self.fading, self.calls = value, self.calls + 1 end
    function frame:GetTimeVisible() return self.timeVisible end
    function frame:SetTimeVisible(value) self.timeVisible = value end
    function frame:GetFadeDuration() return self.fadeDuration end
    function frame:SetFadeDuration(value) self.fadeDuration = value end
    frame.editBox = { HasFocus = function() return false end }
    return frame
end
CHAT_FRAMES = { "ChatFrame1" }
ChatFrame1 = ChatFrame()
FCF_OpenNewWindow = function()
    ChatFrame2 = ChatFrame()
    CHAT_FRAMES[2] = "ChatFrame2"
end
FCF_OpenTemporaryWindow = function() end
local nativeOpen, nativeTemporary = FCF_OpenNewWindow, FCF_OpenTemporaryWindow

-- The core observes Blizzard's window event and publishes it a frame later.
local chatEvents, windowReport
CreateFrame = function()
    local frame = Frame()
    function frame:SetScript(script, callback)
        self[script] = callback
        if script == "OnEvent" then chatEvents = self end
    end
    return frame
end
GetTime = function() return 0 end
C_Timer = { After = function(delay, callback)
    assert(delay == 0 and not windowReport)
    windowReport = callback
end }
assert(loadfile(root .. "/MSUF_Suite/Core/ChatState.lua"))("MSUF_Suite", ns)
local function ReportChatWindows()
    assert(chatEvents:IsEventRegistered("UPDATE_CHAT_WINDOWS"))
    chatEvents:OnEvent("UPDATE_CHAT_WINDOWS")
    assert(ChatFrame2.fading, "window state was written while handling Blizzard's event")
    local report = assert(windowReport)
    windowReport = nil
    report()
end

assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/Character/CharacterPanel.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = ns, Suite = suite })
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/DailyComfort.lua"))(
    "MSUF_Suite_QualityOfLife", { NS = ns, Suite = suite })
assert(module)
module.id, module.active, module.context = "dailyComfort", true, Context()
-- auctionExpansion: a key shipped profiles may still carry; it does nothing.
module.config = {
    hideTutorials = true, fillDelete = true,
    hideScreenshotSuccess = true, vendorCharacter = true, auctionExpansion = true,
    playerMapCoords = true, muteMusic = true,
    hideLowHealthFlash = true, alternateScreenFlash = true,
}
module:Enable()
assert(module.context.applied.showTutorials == "0"
    and module.context.applied.doNotFlashLowHealthWarning == "1"
    and module.context.applied.overrideScreenFlash == "1"
    and module.context.applied.worldMapShowPlayerCoords == "1"
    and module.context.applied.Sound_EnableMusic == "0"
    and not module.context.applied.whisperMode and ChatFrame1.fading,
    "selected native settings were not applied")
do
    local vars = module.context.applied
    assert(not vars.findYourselfAnywhere)
    module.config.selfHighlight = 7
    module:Refresh()
    assert(vars.findYourselfAnywhere == "1" and vars.findYourselfModeCircle == "1"
        and vars.findYourselfModeOutline == "0" and vars.findYourselfModeIcon == "1")
    local writes = module.context.calls
    module:Refresh()
    assert(writes == module.context.calls, "unchanged character highlight rewrote game settings")
    module.config.selfHighlight = 1
    module:Refresh()
    assert(not module.appliedCVars.findYourselfAnywhere and not module.appliedCVars.findYourselfModeCircle
        and not module.appliedCVars.findYourselfModeOutline and not module.appliedCVars.findYourselfModeIcon)
end
local chatNS = { NS = ns, Suite = suite }
assert(loadfile(root .. "/MSUF_Suite_Chat/Shared.lua"))("MSUF_Suite_Chat", chatNS)
assert(loadfile(root .. "/MSUF_Suite_Chat/Appearance.lua"))("MSUF_Suite_Chat", chatNS)
assert(loadfile(root .. "/MSUF_Suite_Chat/Comfort.lua"))("MSUF_Suite_Chat", chatNS)
chat.id, chat.active, chat.context = "chatComfort", true, Context()
chat.config = { chatWheel = true, chatClassColors = true, noChatFade = true, whisperWindows = 2 }
chat:Enable()
assert(chat.context.applied.chatMouseScroll == "1" and chat.context.applied.chatClassColorOverride == "0"
    and chat.context.applied.whisperMode == "popout", "Chat behavior did not apply its native settings")
assert(ChatFrame1.fading == false and ChatFrame1.calls == 1
    and ns.ChatState.owners[chat] and not ns.ChatState.owners[module]
    and chatEvents:IsEventRegistered("UPDATE_CHAT_WINDOWS"),
    "chat fading did not transfer to the Chat helper")
assert(FCF_OpenNewWindow == nativeOpen and FCF_OpenTemporaryWindow == nativeTemporary,
    "the Chat helper hooked Blizzard's window open functions")
local initialCVarCalls = chat.context.calls
chat:Refresh()
assert(chat.context.calls == initialCVarCalls,
    "refresh reapplied CVars after the player could have changed them")
chat.config.whisperWindows = 3
chat:Refresh()
assert(chat.context.applied.whisperMode == "popout_and_inline"
    and chat.context.calls == initialCVarCalls + 1,
    "changing the whisper choice did not update its native CVar")
combat = true
FCF_OpenNewWindow()
ReportChatWindows()
assert(queued == 1 and ChatFrame2.fading, "the window report wrote fading in combat")
combat = false
chat:Refresh()
assert(not ChatFrame2.fading, "the deferred Chat refresh did not cover the new window")
assert(not ActionStatus:IsEventRegistered("SCREENSHOT_SUCCEEDED"),
    "successful screenshot notice remained registered")
assert(module.context.events.MERCHANT_SHOW and module.context.events.MERCHANT_CLOSED,
    "merchant lifecycle was not registered")
AuctionHouseFrame:Show()
if AuctionHouseFrame.hooks.OnShow then AuctionHouseFrame.hooks.OnShow() end
assert(g_auctionHouseFilters.filters[7] == false and AuctionHouseFrame.SearchBar.updates == 0
    and not AuctionHouseFrame.hooks.OnShow,
    "a saved auction choice wrote Blizzard's auction house filters")
-- The safe form of the old auction choice: while the filter is off, the
-- helper marks Blizzard's filter button; the saved filters stay Blizzard's.
-- Blizzard_AuctionHouseUI loads on demand.
local auction = AuctionHouseFrame
AuctionHouseFrame = nil
module.config.auctionExpansionHint = true
module:Refresh()
assert(module.context.events.ADDON_LOADED and not auction.hooks.OnShow, "the auction house hint did not wait for its window")
module.config.auctionExpansionHint = false
module:Refresh()
assert(not module.context.events.ADDON_LOADED, "turning off the auction hint before load kept its ADDON_LOADED listener")
module.config.auctionExpansionHint = true
module:Refresh()
assert(module.context.events.ADDON_LOADED and not auction.hooks.OnShow, "re-enabling the auction hint did not re-register ADDON_LOADED")
AuctionHouseFrame = auction
module.context.events.ADDON_LOADED(module, "ADDON_LOADED", "Blizzard_AuctionHouseUI")
AuctionHouseFrame.hooks.OnShow()
local hint = module.auctionHint
local bar = AuctionHouseFrame.SearchBar
assert(hint and hint.shown and hint.parent == bar.FilterButton
    and hint.text.text == "Current Expansion Only is off" and not module.context.events.ADDON_LOADED,
    "the filter button was not marked while Current Expansion Only is off")
g_auctionHouseFilters.filters[7] = true
bar:OnFilterToggled()
assert(not hint.shown and bar.updates == 1, "ticking the filter in Blizzard's menu kept the mark")
g_auctionHouseFilters.filters[7] = false
bar.FilterButton:Reset()
assert(hint.shown and bar.FilterButton.resets == 1, "clearing the filters did not bring the mark back")
assert(g_auctionHouseFilters.filters[7] == false, "the hint wrote Blizzard's auction house filters")
module.config.auctionExpansionHint = false
module:Refresh()
assert(not hint.shown, "turning the hint off kept the mark")
FCF_OpenNewWindow()
ReportChatWindows()
assert(ChatFrame2.fading == false, "a new chat window kept fading")
local edit = { text = nil, SetText = function(self, text) self.text = text end }
local dialog = { GetEditBox = function() return edit end }
StaticPopupDialogs.DELETE_GOOD_ITEM.postHook(dialog)
assert(edit.text == "DELETE", "item confirmation was not prefilled")
module.context.events.MERCHANT_SHOW(module)
assert(panels.shown == 1 and CharacterFrame:IsShown() and #reported == 0,
    "merchant did not open the character window through the panel manager")
module.context.events.MERCHANT_CLOSED(module)
assert(panels.hidden == 1 and not CharacterFrame:IsShown(), "merchant did not close its owned window")
module.context.events.MERCHANT_SHOW(module)
combat = true
module.context.events.MERCHANT_CLOSED(module)
assert(panels.shown == 2 and panels.hidden == 1 and CharacterFrame:IsShown() and panels.blocked == 0
    and deferredFrame.events.PLAYER_REGEN_ENABLED,
    "the merchant character window was not kept for a close after combat")
combat = false
deferredFrame.callback(deferredFrame, "PLAYER_REGEN_ENABLED")
assert(panels.hidden == 2 and not CharacterFrame:IsShown() and not deferredFrame.events.PLAYER_REGEN_ENABLED,
    "merchant character window was not closed after combat")
-- The player closes and reopens the window while a close waits: it stays.
module.context.events.MERCHANT_SHOW(module)
combat = true
module.context.events.MERCHANT_CLOSED(module)
CharacterFrame:Hide()
CharacterFrame:Show()
combat = false
assert(not deferredFrame.events.PLAYER_REGEN_ENABLED and CharacterFrame:IsShown(),
    "a pending close survived the player's own window")
module.context.events.MERCHANT_SHOW(module)
module.context.events.MERCHANT_CLOSED(module)
assert(panels.shown == 3 and panels.hidden == 2 and CharacterFrame:IsShown() and panels.blocked == 0,
    "merchant helper closed a character window it did not open")
-- WoW Forever's Gamepad UI: ShowUIPanel and HideUIPanel from the Suite's
-- event handler would run Blizzard's frame controls manager in that call
-- (BroadcastShowUIPanelEvent, FrameControlsManager:FrameShown). The merchant
-- opens no window there, and one the helper opened earlier stays with the
-- player instead of closing from the Suite's code.
CharacterFrame:Hide()
gamepadUI = true
module.context.events.MERCHANT_SHOW(module)
module.context.events.MERCHANT_CLOSED(module)
assert(panels.shown == 3 and panels.hidden == 2 and not CharacterFrame:IsShown(),
    "the Gamepad UI ran Blizzard's panel manager from the merchant helper")
gamepadUI = false
module.context.events.MERCHANT_SHOW(module)
gamepadUI = true
module.context.events.MERCHANT_CLOSED(module)
assert(panels.shown == 4 and panels.hidden == 2 and CharacterFrame:IsShown(),
    "the Gamepad UI closed the character window from the merchant helper")
gamepadUI = false
CharacterFrame:Hide()

module.config.hideTutorials, module.config.fillDelete = false, false
module.config.hideScreenshotSuccess = false
module.config.vendorCharacter, module.config.muteMusic = false, false
module.config.hideLowHealthFlash, module.config.alternateScreenFlash = false, false
chat.config.noChatFade, chat.config.whisperWindows, chat.config.chatClassColors = false, 1, false
module:Refresh()
chat:Refresh()
assert(restored.showTutorials and restored.Sound_EnableMusic and restored.chatClassColorOverride
    and restored.doNotFlashLowHealthWarning and restored.overrideScreenFlash
    and restored.whisperMode and ChatFrame1.fading == true and ChatFrame2.fading == true
    and ActionStatus:IsEventRegistered("SCREENSHOT_SUCCEEDED")
    and not module.context.events.MERCHANT_SHOW,
    "disabled choices did not release their Blizzard state")
edit.text = nil
StaticPopupDialogs.DELETE_GOOD_ITEM.postHook(dialog)
assert(edit.text == nil,
    "permanent post-hooks ran after their choice was disabled")
chat.config.noChatFade = true
chat:Refresh()
assert(ChatFrame1.fading == false and ChatFrame2.fading == false and not chat.context.events.ADDON_LOADED,
    "chat fade did not apply to the existing chat frames at once")
-- chatArrows: while a permanent input line has focus, Up and Down run
-- Blizzard's own page commands through override bindings (no Suite code per
-- key, no Suite write to the chat frame). Bindings are protected in combat:
-- PLAYER_REGEN_DISABLED comes before the lockdown (Suite.InCombat's edges).
local bound = {}
SetOverrideBinding = function(owner, priority, key, command)
    assert(not combat and priority == true and owner, "an arrow binding was set in combat or without priority")
    bound[key] = command
end
ClearOverrideBindings = function()
    assert(not combat, "arrow bindings were cleared in combat")
    for key in pairs(bound) do bound[key] = nil end
end
local nativeInCombat = ns.InCombat
ns.InCombat = function(event)
    if event == "PLAYER_REGEN_DISABLED" then return true end
    if event == "PLAYER_REGEN_ENABLED" then return false end
    return combat
end
ChatFrame1EditBox = { GetName = function() return "ChatFrame1EditBox" end }
local function Box(kind) boxEvents["ChatFrame.OnEditBoxFocus" .. kind](nil, ChatFrame1EditBox) end
local function Paged() return bound.UP == "CHATPAGEUP" and bound.DOWN == "CHATPAGEDOWN" end
Box("Gained")
assert(not next(bound), "arrows were bound while the option is off")
Box("Lost")
chat.config.chatArrows = true
chat:Refresh()
assert(not next(bound) and chat.context.events.PLAYER_REGEN_DISABLED, "arrows were bound before the input had focus")
Box("Gained")
assert(Paged(), "focused input did not page chat with Up and Down")
Box("Lost")
assert(not next(bound), "arrows stayed bound after the input lost focus")
Box("Gained")
chat.context.events.PLAYER_REGEN_DISABLED(chat, "PLAYER_REGEN_DISABLED")
assert(not next(bound), "arrows stayed bound into combat")
combat = true
Box("Lost")
Box("Gained")
assert(not next(bound), "arrows were bound in combat")
combat = false
chat.context.events.PLAYER_REGEN_ENABLED(chat, "PLAYER_REGEN_ENABLED")
assert(Paged(), "arrows did not return after combat while the input kept focus")
chat.config.chatArrows = false
chat:Refresh()
assert(not next(bound) and not chat.context.events.PLAYER_REGEN_DISABLED, "turning arrows off kept the bindings")
chat.config.chatArrows = true
chat:Refresh()
Box("Lost")
Box("Gained")
-- The option goes off while the line has focus and nothing else keeps the
-- watch: the focus loss after that is never reported.
chat.config.noChatFade, chat.config.chatArrows = false, false
chat:Refresh()
assert(not next(bound) and not ns.ChatState.owners[chat], "arrows off did not release bindings and watch")
Box("Lost")
chat.config.chatArrows = true
chat:Refresh()
chat.context.events.PLAYER_REGEN_DISABLED(chat, "PLAYER_REGEN_DISABLED")
chat.context.events.PLAYER_REGEN_ENABLED(chat, "PLAYER_REGEN_ENABLED")
assert(not next(bound), "arrows were bound after combat although no input has focus")
-- Focus moves to another permanent line before the first one reports its loss.
ChatFrame3 = ChatFrame()
ChatFrame3EditBox = { GetName = function() return "ChatFrame3EditBox" end }
boxEvents["ChatFrame.OnEditBoxFocusGained"](nil, ChatFrame1EditBox)
boxEvents["ChatFrame.OnEditBoxFocusGained"](nil, ChatFrame3EditBox)
boxEvents["ChatFrame.OnEditBoxFocusLost"](nil, ChatFrame1EditBox)
assert(Paged(), "a late focus loss of the previous line unbound the focused one")
boxEvents["ChatFrame.OnEditBoxHide"](nil, ChatFrame3EditBox)
assert(not next(bound), "hiding the focused line kept the arrow bindings")
Box("Gained")
chat:Disable()
chat.active = false
assert(not next(bound), "disabling Chat behavior kept the arrow bindings")
ns.InCombat = nativeInCombat
SetOverrideBinding, ClearOverrideBindings, ChatFrame1EditBox, ChatFrame3, ChatFrame3EditBox = nil, nil, nil, nil, nil
assert(ChatFrame1.fading and ChatFrame2.fading and not ns.ChatState.owners[chat],
    "disabling Chat behavior did not release chat fading and its watcher")
-- Cinematics as the client builds them (Blizzard_FrameXML/Shared/CinematicFrame
-- .lua/.xml): the frame's OnEvent script is the function CinematicFrame.xml
-- bound at load, the confirm dialog's Yes runs CinematicFrame_CancelCinematic,
-- and that leaves a vehicle sequence through VehicleExit().
local stops, sceneCancels, vehicleExits, movieCancels = 0, 0, 0, 0
local inScene, sceneCancellable = false, false
local function ScriptFrame()
    local frame = Frame()
    function frame:HookScript(name, callback)
        local old = self.hooks[name]
        self.hooks[name] = function(...) if old then old(...) end; callback(...) end
    end
    function frame:Show()
        local was = self.shown
        self.shown = true
        if not was and self.hooks.OnShow then self.hooks.OnShow(self) end
    end
    return frame
end
CinematicFrame, MovieFrame = ScriptFrame(), ScriptFrame()
CinematicFrame.closeDialog, MovieFrame.CloseDialog = ScriptFrame(), ScriptFrame()
CinematicFrame_OnEvent = function(self, event, canBeCancelled)
    if event == "CINEMATIC_START" then
        self.isRealCinematic = canBeCancelled
        self.closeDialog:Hide()
        self:Show()
    elseif event == "CINEMATIC_STOP" then
        self:Hide()
    end
end
CinematicFrame.hooks.OnEvent = CinematicFrame_OnEvent
local function Fire(event, ...) CinematicFrame.hooks.OnEvent(CinematicFrame, event, ...) end
StopCinematic = function() stops = stops + 1; Fire("CINEMATIC_STOP") end
IsInCinematicScene = function() return inScene end
CanCancelScene = function() return sceneCancellable end
CancelScene = function() sceneCancels = sceneCancels + 1; Fire("CINEMATIC_STOP") end
VehicleExit = function() vehicleExits = vehicleExits + 1 end
CinematicFrame_CancelCinematic = function()
    if CinematicFrame.isRealCinematic then StopCinematic()
    elseif CanCancelScene() then CancelScene()
    else VehicleExit() end
end
-- The movie's dialog is a child with its own shown flag, which MovieFrame.xml leaves
-- set from login on, and PlayMovie shows the frame before it hides the dialog.
local movieDialog, showMovieFrame = MovieFrame.CloseDialog, MovieFrame.Show
movieDialog.shown = true
function MovieFrame:Show()
    local was = self.shown
    showMovieFrame(self)
    if not was and movieDialog.shown and movieDialog.hooks.OnShow then movieDialog.hooks.OnShow(movieDialog) end
end
MovieFrame.PlayMovie = function(self) self:Show(); movieDialog:Hide() end
MovieFrame.FinishMovie = function(self) movieCancels = movieCancels + 1; self:Hide() end
MovieFrame.ShowCloseDialog = function() movieDialog:Show() end
-- Escape shows the confirmation for whatever runs (CinematicFrame_OnKeyDown).
local function PressEscape()
    CinematicFrame.closeDialog:Hide()
    CinematicFrame.closeDialog:Show()
end

module.config.skipCinematicConfirm = true
module:Refresh()
Fire("CINEMATIC_START", true, 0)
PressEscape()
MovieFrame:PlayMovie()
assert(movieCancels == 0 and MovieFrame:IsShown(), "the first movie after login ended before it started")
MovieFrame:ShowCloseDialog()
assert(stops == 1 and movieCancels == 1 and not CinematicFrame:IsShown(), "native confirmation skip missing")
-- A vehicle sequence: the confirmation leaves the vehicle, so it stays manual.
Fire("CINEMATIC_START", false, 0)
PressEscape()
assert(vehicleExits == 0 and stops == 1 and CinematicFrame.closeDialog:IsShown(),
    "skipping the confirmation ejected the player from a vehicle sequence")
Fire("CINEMATIC_STOP")
inScene, sceneCancellable = true, true
Fire("CINEMATIC_START", false, 0)
PressEscape()
assert(sceneCancels == 1 and vehicleExits == 0, "a cancellable scene kept its confirmation")
inScene, sceneCancellable = false, false
Fire("CINEMATIC_START", true, 0)
MovieFrame:PlayMovie()
assert(MovieFrame:IsShown(), "the movie after a skipped one ended before it started")
assert(stops == 1 and movieCancels == 1, "confirmation option silently enabled automatic skip")
Fire("CINEMATIC_STOP"); MovieFrame:Hide()

module.config.autoSkipCinematic = true
Fire("CINEMATIC_START", true, 0)
MovieFrame:PlayMovie()
assert(stops == 2 and movieCancels == 2 and not CinematicFrame:IsShown() and not MovieFrame:IsShown(),
    "full cinematic/movie skip missing")
Fire("CINEMATIC_START", false, 0)
assert(stops == 2 and vehicleExits == 0 and CinematicFrame:IsShown(),
    "automatic skip ended a vehicle sequence")
Fire("CINEMATIC_STOP")
inScene, sceneCancellable = true, true
Fire("CINEMATIC_START", false, 0)
assert(sceneCancels == 2, "automatic skip left a cancellable scene running")
sceneCancellable = false
Fire("CINEMATIC_START", false, 0)
assert(sceneCancels == 2 and vehicleExits == 0, "automatic skip cancelled a scene that cannot be cancelled")
Fire("CINEMATIC_STOP")
inScene = false
combat = true
Fire("CINEMATIC_START", true, 0)
PressEscape()
MovieFrame:PlayMovie()
assert(stops == 2 and movieCancels == 2, "cinematic helper ran in combat")
combat = false
Fire("CINEMATIC_STOP"); MovieFrame:Hide()
module.active = false
module:Disable()
Fire("CINEMATIC_START", true, 0)
PressEscape()
MovieFrame:PlayMovie()
assert(stops == 2 and movieCancels == 2, "disabled cinematic hooks kept running")
assert(ActionStatus:IsEventRegistered("SCREENSHOT_SUCCEEDED"),
    "disabling the module did not preserve the screenshot event")

-- Native chat fading has two owners: "Keep chat messages visible" here and
-- the style module's "Fade individual messages". Whatever order they take and let go
-- of a window, its native fading comes back; while both hold it, keeping the
-- messages visible wins, and the one left holding gets its own value at once.
do
    local frame = ChatFrame1
    local visual = { frame = frame }
    local fadeConfig = { messageFading = true, messageTimeVisible = 20, messageFadeDuration = 5 }
    local function Keep(on)
        chat.config.noChatFade = on
        chat:Refresh()
    end
    chat.active, chat.config = true, {}
    chat:Enable()
    -- Keeping messages visible wins even if the style starts fading later.
    frame.fading = true
    Keep(true)
    local Chat = chatNS.Chat
    Chat.ApplyMessageFade(visual, fadeConfig)
    local both = frame.fading
    Keep(false)
    local left = frame.fading
    Chat.ReleaseMessageFade(visual)
    assert(frame.fading == true, "keep, fade, keep off, fade off: native fading was not restored")
    assert(both == false and left == true, "the style starting later broke the hand-over")
    local switch = {
        keep = Keep,
        fade = function(on)
            if on then Chat.ApplyMessageFade(visual, fadeConfig) else Chat.ReleaseMessageFade(visual) end
        end,
    }
    local alone = { keep = false, fade = true }
    for _, native in ipairs({ true, false }) do
        for _, first in ipairs({ "keep", "fade" }) do
            for _, lastOff in ipairs({ "keep", "fade" }) do
                local second = first == "keep" and "fade" or "keep"
                local firstOff = lastOff == "keep" and "fade" or "keep"
                local case = ("native %s, %s then %s on, %s off first"):format(tostring(native), first, second, firstOff)
                frame.fading = native
                switch[first](true)
                switch[second](true)
                both = frame.fading
                Chat.MessageFadeFocus(visual, false)
                local focusLost = frame.fading
                switch[firstOff](false)
                left = frame.fading
                switch[lastOff](false)
                assert(frame.fading == native, case .. ": native fading was not restored")
                assert(both == false and focusLost == false, case .. ": kept messages faded")
                assert(left == alone[lastOff], case .. ": the remaining owner's value was not applied")
            end
        end
    end
    chat.active = false
    chat:Disable()
end
local shots, restMessages = 0, 0
-- On both clients AcquirePin calls MarkCanvasDirty before the protected
-- passthrough setter. It compares currentScale and the two scroll positions
-- with the targets, even when the map was opened before combat.
local zone, scale, x, y = 11, 2, .3, .4
local canvas = { GetSize = function() return 1000, 600 end }
local targets = {}
local scroll = {
    GetCanvasScale = function() return scale end,
    GetCanvasZoomPercent = function() return (scale - 1) / 2 end,
    GetCurrentScrollX = function() return x end,
    GetCurrentScrollY = function() return y end,
    GetScaleForMinZoom = function() return 1 end,
    GetScaleForMaxZoom = function() return 3 end,
    CalculateScrollExtentsAtScale = function(_, s)
        local half = .5 / s
        return half, 1 - half, half, 1 - half
    end,
    InstantPanAndZoom = function(_, s, a, b)
        targets.targetScale, targets.targetScrollX, targets.targetScrollY = s, a, b
    end,
}
WorldMapFrame = Frame()
WorldMapFrame.ScrollContainer = setmetatable(scroll, { __newindex = targets })
WorldMapFrame.GetMapID = function() return zone end
WorldMapFrame.GetCanvas = function() return canvas end
WorldMapFrame.GetPinFrameLevelsManager = function()
    return { GetValidFrameLevel = function(_, key)
        assert(key == "PIN_FRAME_LEVEL_MAP_HIGHLIGHT")
        return 2025
    end }
end
WorldMapFrame.OnMapChanged = function() end
local allowMapAccess = false
ns.Safety.CanAccessFrame = function(frame) return frame == WorldMapFrame and allowMapAccess end
ns.Safety.HookScript = function(frame, name, callback) frame:HookScript(name, callback) end
MapUtil = { GetDisplayableMapForPlayer = function() return zone end }
Screenshot = function() shots = shots + 1 end
local resting, popup
StaticPopup_Show = function(which) popup = which end
StaticPopup_FindVisible = function(which) return popup == which and {} or nil end
IsResting = function() return resting end
suite.Print = function() restMessages = restMessages + 1 end
ns.Client.isForever = true
module.active = true
module.config = { rememberMapView = true, screenshotBoss = true, screenshotLevel = true, restedLogout = true }
module.context = Context()
function module.context:After(delay, callback) self.timer, self.delay = callback, delay end
function module.context:Cancel() self.timer = nil end
module:Enable()
assert(not module.mapHook and not next(WorldMapFrame.hooks), "hooked an inaccessible map")
allowMapAccess = true
module.context.events.PLAYER_ENTERING_WORLD(module)
assert(module.mapHook == WorldMapFrame, "did not retry map attachment")
local function CloseMap()
    assert(not next(targets), "Suite wrote native scroll targets read by AcquirePin on combat close")
    WorldMapFrame.hooks.OnHide(WorldMapFrame)
end
local function ReopenMap(zoom)
    scale, x, y = zoom or 1, .5, .5
    WorldMapFrame.hooks.OnShow(WorldMapFrame)
end
for _, forever in ipairs({ true, false }) do
    ns.Client.isForever = forever
    scale, x, y = 2, .3, .4
    CloseMap()
    ReopenMap(.25)
    assert(not next(targets), "Suite wrote native scroll targets read by AcquirePin on combat close")
    local hint = assert(module.mapHint, "last view was not marked")
    assert(hint.parent == canvas and hint.mouse == false and hint.shown)
    assert(hint.level == 2025 and hint.scale == 4, "hint must stay legible above the exploration layer")
    assert(hint.width * hint.scale == 500 and hint.height * hint.scale == 300, "wrong visible bounds")
    local point = hint.points[#hint.points]
    assert(point[1] == "CENTER" and point[2] == canvas and point[3] == "TOPLEFT"
        and point[4] * hint.scale == 300 and point[5] * hint.scale == -240, "wrong centre")
    local timeout = assert(module.context.timer)
    timeout(module)
    assert(not hint.shown, "map hint did not expire")
    ReopenMap()
    assert(hint.shown and hint.scale == 1)
    WorldMapFrame:OnMapChanged()
    assert(not hint.shown, "hint carried over to a different map")
    ReopenMap()
    combat = true
    CloseMap()
    assert(not hint.shown)
    combat = false
    ReopenMap()
    assert(not hint.shown, "marked a fully zoomed-out map")
    scale = 2
    CloseMap()
    combat = true
    ReopenMap()
    assert(not hint.shown, "showed a hint during combat")
    combat = false
    zone = 12
    ReopenMap()
    assert(not hint.shown and not module.mapView, "restored a different zone's view")
    zone, scale = 11, 2
    CloseMap()
    ReopenMap()
    module.config.rememberMapView = false
    module:Refresh()
    assert(not hint.shown and not module.mapView, "map hint survived turning the option off")
    module.config.rememberMapView = true
    module:Refresh()
    module.context.timer = nil
end
ns.Client.isForever = true
local event = module.context.events
event.ENCOUNTER_END(module, "ENCOUNTER_END", 31, "Boss", 2, 5, 0)
assert(not module.context.timer)
module.config.screenshotDelay = 2.25
event.ENCOUNTER_END(module, "ENCOUNTER_END", 31, "Boss", 2, 5, 1)
assert(module.context.delay == 2.25, "custom screenshot delay was ignored")
event.BOSS_KILL(module, "BOSS_KILL", 31, "Boss")
event.PLAYER_LEVEL_UP(module, "PLAYER_LEVEL_UP", 25)
module.context.timer(module)
assert(shots == 1, "milestone events did not combine into one screenshot")
resting = true
StaticPopup_Show("CAMP")
resting = false
StaticPopup_Show("DELETE_GOOD_ITEM")
assert(restMessages == 0)
StaticPopup_Show("CAMP")
assert(restMessages == 1)
module.active = false
module:Disable()
print("Suite daily and chat comfort lifecycles passed")
