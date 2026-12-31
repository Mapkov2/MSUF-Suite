local _, P = ...
local S = P.Suite
local C = P.Chat
-- Idle fade (idleSeconds > 0): a chat window that got no new line and no
-- pointer for that long fades to idleAlpha together with its tab and, for
-- the primary window, the sidebar. Permanent chat inputs are parented
-- to UIParent and need their own fade. A new line or Blizzard's own
-- mouse-over fade-in wakes it; optional loot/progress lines leave idle state
-- alone. The countdown starts again when Blizzard fades
-- its chrome out. Both arrive from Suite.ChatState (MSUF_Suite/Core), which
-- reads Blizzard's hasBeenFaded flag: a hook on FCF_FadeInChatFrame would run
-- inside FCF_OnUpdate and taint every window's fade state. While its input
-- line has the focus the window stays awake: gaining the focus wakes it and
-- losing it starts the countdown again (ChatState's EventRegistry callbacks,
-- never a script hook on Blizzard's edit box).
-- Chat frames, tabs and edit boxes are not protected, so this also runs in
-- combat and never waits for the module to apply again. Each part's alpha
-- before the fade is kept here and handed back on waking, unless Blizzard
-- set another one meanwhile. One context wait per window (ctx:After with
-- the window's own callback): a line only moves its deadline.
local M = C.M
local Finite = S.Finite
-- fadeParts: 1 the window, TAB its tab, 3 the sidebar (the window it sits
-- on: the selected dock window, else the primary window; PlaceSidebar).
local TAB, PARTS = 2, 8
local delay = 0
-- Native AddMessage type IDs, compiled only when settings change. The
-- notification stays in its window and history; only idle activity is skipped.
local PROGRESS_TYPES = { "LOOT", "MONEY", "COMBAT_XP_GAIN", "COMBAT_FACTION_CHANGE", "SKILL" }
local progressTypes, ignoreProgress = {}, false

function C.CompileIdleWake(config)
    ignoreProgress = config.idleIgnoreProgress == true
    for id in pairs(progressTypes) do progressTypes[id] = nil end
    if not ignoreProgress then return end
    for _, name in ipairs(PROGRESS_TYPES) do
        local info = ChatTypeInfo[name]
        if info and Finite(info.id) then progressTypes[info.id] = true end
    end
end

-- Unknown or restricted type IDs still wake chat. Never infer a type from text.
function C.MessageActivity(frame, chatTypeID)
    if ignoreProgress and Finite(chatTypeID) and progressTypes[chatTypeID] then return end
    C.ChatActivity(frame)
end

-- edit box -> its window's visual (permanent windows only).
local inputs = setmetatable({}, { __mode = "k" })

-- The countdown never ends before Blizzard's own tab fade-out
-- (CHAT_FRAME_FADE_OUT_TIME), which would otherwise paint over the tab.
local function Delay(seconds)
    return math.max(seconds, CHAT_FRAME_FADE_OUT_TIME)
end

local function FadeOut(visual)
    local alpha = M.config.idleAlpha / 100
    local parts, before = visual.fadeParts, visual.fadeBefore
    -- The held tab regions follow the tab frame for the fade (Window.lua).
    if not visual.unreadType then C.TabFollowsFrame(visual) end
    for i = 1, PARTS do
        local part = parts[i]
        if part and not (i == TAB and visual.unreadType) then
            if before[i] == nil then
                local current = part:GetAlpha()
                if Finite(current) then before[i] = current end
            end
            if before[i] ~= nil then
                C.FadePart(visual, i, i == 8 and before[i] * alpha or alpha)
            end
        end
    end
    visual.faded = true
end

-- skip: the part whose alpha stays as it is (TAB on a mouse-over: Blizzard's
-- fade-in already animates the tab from its alpha).
local function Wake(visual, skip, immediate)
    if immediate and visual.fadeAnimations then
        local tab = visual.fadeAnimations[TAB]
        local held = tab and tab.waking
        for i in pairs(visual.fadeAnimations) do C.StopFadeAnimation(visual, i) end
        if held then C.KeepTabVisible(M, visual.frame) end
    end
    if not visual.faded then return end
    local tabAnimating
    visual.faded = nil
    local parts, before, applied = visual.fadeParts, visual.fadeBefore, visual.fadeApplied
    for i = 1, PARTS do
        local part, value = parts[i], before[i]
        local interrupted = C.StopFadeAnimation(visual, i)
        if part and value ~= nil and i ~= skip then
            local current = part:GetAlpha()
            if Finite(current) and current == applied[i] then
                if immediate or (visual.fadeInDuration or 0) <= 0 then
                    part:SetAlpha(value)
                elseif C.WakePart(visual, i, interrupted or current, value, i == TAB) and i == TAB then
                    tabAnimating = true
                end
            end
        end
        before[i], applied[i] = nil, nil
    end
    if not tabAnimating then C.KeepTabVisible(M, visual.frame) end
end

local function Expired(visual)
    if not (M.active and visual.fadeArmed) or M.toolbarGesture or C.ChatInUse(visual) then return end
    FadeOut(visual)
end

-- Activity: a new line (in or out of combat) or the end of a mouse-over.
-- Under the pointer the window waits for the pointer to leave.
function C.ChatActivity(frame)
    local visual = M.visuals[frame]
    if not (visual and visual.fadeArmed) then return end
    if visual.faded then Wake(visual) end
    if not visual.hovered and not visual.toolbarHovered then M.context:After(delay, visual.fadeCallback) end
end

-- Blizzard shows the window's chrome while the pointer is over it.
function C.HoverStarted(chatFrame)
    local visual = M.active and M.visuals[chatFrame]
    if not visual then return end
    visual.hovered = true
    C.MessageFadeFocus(visual, true)
    C.UpdateMinimalChrome(visual)
    if visual.fadeArmed then Wake(visual, TAB) end
end

function C.HoverEnded(chatFrame)
    local visual = M.active and M.visuals[chatFrame]
    if not visual then return end
    visual.hovered = nil
    C.MessageFadeFocus(visual)
    C.UpdateMinimalChrome(visual)
    C.ChatActivity(chatFrame)
end

-- The player starts typing into the window's input line.
local function FocusOwner(editBox)
    local visual = inputs[editBox]
    if visual and visual.frame == ChatFrame1 and S.Public(visual.frame.isDocked) and visual.frame.isDocked then
        local selected = C.DockSelection()
        if S.Public(selected) and selected then return M.visuals[selected] or visual end
    end
    return visual
end

local function InputFocused(editBox)
    local visual = FocusOwner(editBox)
    if not visual then return end
    local owner = inputs[editBox]
    -- In Classic mode the General input fades with its own window, even while typing into another tab.
    if M.active and owner ~= visual and owner.fadeArmed then Wake(owner) end
    if not (M.active and visual.fadeCallback) then return end
    C.MessageFadeFocus(visual, true)
    C.UpdateMinimalChrome(visual, true)
    if visual.fadeArmed then Wake(visual) end
end

local function InputReleased(editBox)
    local visual = FocusOwner(editBox)
    if not visual then return end
    local owner = inputs[editBox]
    if M.active and owner ~= visual then C.ChatActivity(owner.frame) end
    if not (M.active and visual.fadeCallback) then return end
    C.MessageFadeFocus(visual, false)
    C.UpdateMinimalChrome(visual, false)
    C.ChatActivity(visual.frame)
end

-- ChatState box callback: focus and release of a permanent input line.
function C.FadeInput(kind, editBox)
    local owner = inputs[editBox]
    if owner and (kind == "focus" or kind == "release" or kind == "hide") then
        owner.inputFocused = kind == "focus"
        if owner.input then C.ShowInputArt(owner, M.config, owner.inputFocused) end
    end
    if kind == "focus" then
        InputFocused(editBox)
    elseif kind == "release" then
        InputReleased(editBox)
    end
end

local function TrackInput(visual)
    local input = visual.frame.editBox
    if input then inputs[input] = P.NS.ChatState.IsPermanentBox(input) and visual or nil end
end

function C.ReleaseFade(visual)
    visual.fadeArmed = nil
    if not M.active or not (visual.nativeFadeBefore or M.config.minimalChrome or M.config.toolbarHoverOnly) then visual.hovered = nil end
    if visual.fadeCallback then M.context:Cancel(visual.fadeCallback) end
    Wake(visual, nil, true)
end

-- Cold path (Window.lua, out of combat): arms or releases one window. A
-- settings change counts as activity, so the window wakes and counts anew.
function C.ApplyInactivity(self, visual)
    local seconds = self.config.idleSeconds
    local idle = Finite(seconds) and seconds > 0
    local trackFade = idle or visual.nativeFadeBefore or self.config.minimalChrome
        or self.config.headerToolbar and self.config.toolbarHoverOnly
    TrackInput(visual)
    if not trackFade then
        C.ReleaseFade(visual)
        return
    end
    delay = Delay(seconds)
    local frame = visual.frame
    if not visual.fadeCallback then
        visual.fadeParts, visual.fadeBefore, visual.fadeApplied = {}, {}, {}
        visual.fadeCallback = function() Expired(visual) end
    end
    if not idle then
        C.ReleaseFade(visual)
        return
    end
    Wake(visual, nil, true)
    local parts, primary = visual.fadeParts, M.visuals[ChatFrame1]
    local docked = (C.DockSelection() or ChatFrame1) == frame
    local sidebar = docked and primary and primary.sidebarFrame or nil
    parts[1], parts[TAB], parts[3] = frame, _G[frame:GetName() .. "Tab"], sidebar
    local input = frame.editBox
    parts[8] = input and inputs[input] == visual and input or nil
    local hoverChrome = C.HoverChrome(visual)
    local selected = docked and self.config.headerToolbar and not (self.config.toolbarHoverOnly or hoverChrome)
    parts[4], parts[5], parts[6] = selected and M.toolbar or nil, selected and M.toolbarDrag or nil,
        selected and M.toolbarResize or nil
    parts[7] = docked and not hoverChrome and (M.activeStrip or self.config.tabPanel and M.dockStrip) or nil
    C.PrepareFadeAnimations(visual, self.config.idleFadeDuration, self.config.idleFadeIn)
    M.context:Cancel(visual.fadeCallback)
    visual.fadeArmed = true
    C.ChatActivity(frame)
end

-- Idle fade, minimal chrome, message fade and hover-only header tools react to Blizzard's hover.
function C.HoverWanted()
    local c = M.config
    return c.minimalChrome == true or (c.idleSeconds or 0) > 0 or c.messageFading == true or c.compactChat == true
        or c.headerToolbar == true and c.toolbarHoverOnly == true
end

function C.FadeDisable()
    for _, visual in pairs(M.visuals) do C.ReleaseFade(visual) end
end
