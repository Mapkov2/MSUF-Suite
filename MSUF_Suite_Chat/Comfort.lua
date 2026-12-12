local _, P = ...
local NS, S = P.NS, P.Suite
local M = {}
local CHAT_LIMIT = 64
local CVARS = { "chatMouseScroll", "chatClassColorOverride", "whisperMode" }
local WHISPER = { [2] = "popout", [3] = "popout_and_inline" }

local function SetCVar(self, key, value)
    if not value then
        S.RestoreCVar(self.id, key)
        self.applied[key] = nil
    elseif self.applied[key] ~= value and self.context:CVar(key, value) then
        self.applied[key] = value
    end
end

local function ReleaseFading()
    for frame, record in pairs(S.chatFading) do
        if record.keep and not NS.Safety.IsForbidden(frame) then
            S.HoldChatFading(frame, "keep", nil)
        end
    end
end

local function ChatWindowsChanged()
    if not M.active or not M.config.noChatFade then return end
    -- Suite.ChatState reports can arrive in combat.
    if NS.InCombat() then
        S.Queue("chatComfort")
        return
    end
    local count = 0
    for _, name in pairs(CHAT_FRAMES) do
        if count >= CHAT_LIMIT then break end
        count = count + 1
        local frame = _G[name]
        if frame and not NS.Safety.IsForbidden(frame) then
            S.HoldChatFading(frame, "keep", true)
        end
    end
end

-- chatArrows: while a permanent input line has focus, Up and Down page the
-- selected chat through priority override bindings to Blizzard's own
-- CHATPAGEUP and CHATPAGEDOWN commands, so the scroll runs in Blizzard's
-- secure binding execution and no Suite code runs per key. Suite code calling
-- ScrollUp would write the window's scrollOffset under the Suite's taint, and
-- AddMessage reads it for every later line (ScrollingMessageFrame.lua, live
-- 12.1.7 and forever 1.60.1). The box hands plain arrows to bindings only in
-- Blizzard's alt-arrow mode, so Chat's typed-line recall keeps them.
-- Bindings are protected in combat: none are set then, PLAYER_REGEN_DISABLED
-- (before the lockdown) clears them, and they return after combat if the line
-- still has focus.
local typing

local function Unbind(self)
    if not self.arrowsBound or NS.IsCombatLocked() then return end
    self.arrowsBound = nil
    ClearOverrideBindings(self.arrowOwner)
end

local function Bind(self, event)
    if self.arrowsBound or not (self.config.chatArrows and typing) or NS.InCombat(event) then return end
    self.arrowOwner = self.arrowOwner or S.CreateFrame("Frame")
    self.arrowsBound = true
    SetOverrideBinding(self.arrowOwner, true, "UP", "CHATPAGEUP")
    SetOverrideBinding(self.arrowOwner, true, "DOWN", "CHATPAGEDOWN")
end

local function BoxChanged(self, kind, box)
    if kind == "focus" then
        typing = box
    elseif typing == box then
        typing = nil
    end
    if typing then Bind(self) else Unbind(self) end
end

local function CombatChanged(self, event)
    if NS.InCombat(event) then Unbind(self) else Bind(self, event) end
end

-- New and temporary windows arrive with Suite.ChatState's window report
-- (chat window events, whisper events and the open-window check), never
-- through a post-hook on FCF_OpenNewWindow or FCF_OpenTemporaryWindow,
-- which run inside the tab menu and the whisper router.
local COMFORT_WATCH = { windows = ChatWindowsChanged, box = BoxChanged }

local function SyncWatch(self)
    if not self.config.noChatFade then ReleaseFading() end
    if self.config.chatArrows then
        P.Chat.ListenInCombat(self.context, "PLAYER_REGEN_DISABLED", CombatChanged)
        P.Chat.ListenInCombat(self.context, "PLAYER_REGEN_ENABLED", CombatChanged)
    else
        self.context:RemoveEvent("PLAYER_REGEN_DISABLED")
        self.context:RemoveEvent("PLAYER_REGEN_ENABLED")
        Unbind(self)
    end
    if not (self.config.noChatFade or self.config.chatArrows) then
        -- Unwatched, a later focus loss goes unseen: forget the focused line.
        typing = nil
        NS.ChatState.Unwatch(self)
        return
    end
    ChatWindowsChanged()
    NS.ChatState.Watch(self, COMFORT_WATCH)
end

function M:Refresh()
    SetCVar(self, CVARS[1], self.config.chatWheel and "1")
    SetCVar(self, CVARS[2], self.config.chatClassColors and "0")
    SetCVar(self, CVARS[3], WHISPER[self.config.whisperWindows])
    SyncWatch(self)
end

function M:Enable()
    for _, key in ipairs(CVARS) do S.RestoreCVar("dailyComfort", key) end
    self.applied = {}
    self:Refresh()
end

function M:Disable()
    NS.ChatState.Unwatch(self)
    Unbind(self)
    typing = nil
    ReleaseFading()
    self.applied = nil
end

S.Install("chatComfort", M)
