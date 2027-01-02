local root = assert(arg[1])
ChatFrameUtil = {} -- The base table also exists on clients without streamer masking.
-- Combat as the Suite core reports it (MSUF_Suite/Core/Platform.lua):
-- PLAYER_REGEN_DISABLED marks combat before InCombatLockdown() turns true.
local inCombat, lockdown = false, false
local NS = {
    Client = { isForever = false },
    HostBridge = { WatchMenuAppearance = function() end, MenuInput = function() end, MenuButton = function() end },
    Safety = {
        IsForbidden = function(frame) return type(frame) == "table" and frame.forbidden == true end,
        CanAnchor = function() return true end,
        HideOwnedTooltip = function(owner) if GameTooltip and GameTooltip:IsOwned(owner) then GameTooltip:Hide() end end,
    },
    IsCombatLocked = function() return lockdown end,
    InCombat = function() return inCombat or lockdown end,
    RestrictedNotice = function() return "Blizzard blocks this right now." end,
    -- The chat's Shapes family (MSUF_Suite/Core/Shape.lua) at Square: today's square chrome.
    Shape = { Family = function() return "square" end },
}
local S = {}
S.SuppressHostElement = function(id, key, claim)
    assert(id == "chat" and key == "external:msuf.blizzard:chat" and claim == false)
end
local printed = {}
S.Print = function(message) printed[#printed + 1] = message end
S.Public = function(value) return value ~= "secret" end
S.PublicText = function(value) return S.Public(value) and type(value) == "string" and value or nil end
-- Readable-number helpers as defined by MSUF_Suite_Modules/Runtime.lua.
S.Number = function(value) return S.Public(value) and type(value) == "number" and value == value end
S.Finite = function(value) return S.Number(value) and value > -math.huge and value < math.huge end
-- securecallfunction: a raising callback is reported and its caller goes on.
local reports = {}
S.Dispatch = function(callback, ...)
    local results = { coroutine.resume(coroutine.create(callback), ...) }
    if not results[1] then
        reports[#reports + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2, table.maxn(results))
end
S.Text = function(value) return value end
S.RGB = function(hex)
    return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end
S.CreateFrame = function(...) return CreateFrame(...) end
S.CreateTexture = function(parent, ...) return parent:CreateTexture(...) end
S.PrepareIconTexture = function(texture, crop)
    if not texture then return end
    if crop then texture:SetTexCoord(.08, .92, .08, .92) end
    return texture
end
S.CreateFontString = function(parent, ...) return parent:CreateFontString(...) end
S.ResolveFont = function(key) return key == "TestFont" and "Test.ttf" or nil end
local globalFont = "MSUF.ttf"
S.GlobalFontPath = function() return globalFont end
S.FontFlags = function(outline, rendering)
    if rendering == 3 then return outline == "" and "SLUG" or "OUTLINE,SLUG" end
    if rendering == 2 then return outline == "" and "MONOCHROME" or outline .. ",MONOCHROME" end
    return outline
end
local textures = {}
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
local function Texture()
    local texture = { shown = true, alpha = 1 }
    function texture:SetTexture(path) self.path = path end
    function texture:SetVertexColor(...) self.color = { ... } end
    function texture:SetAtlas(value) self.atlas = value end
    function texture:SetColorTexture(...) self.path = nil; self.color = { ... }; self.colorUpdates = (self.colorUpdates or 0) + 1 end
    function texture:SetGradient(direction, first, last) self.gradient = { direction, first, last } end
    function texture:ClearAllPoints() self.points = {} end
    function texture:SetPoint(...) self.points = self.points or {}; self.points[#self.points + 1] = { ... } end
    function texture:SetHeight(height) self.height = height end
    function texture:GetHeight() return self.height or 32 end
    function texture:SetWidth(width) self.width = width end
    function texture:SetSize(width, height) self.width, self.height = width, height end
    function texture:SetTexCoord(...) self.coords = { ... } end
    function texture:SetSnapToPixelGrid(snap) self.snapToPixelGrid = snap end
    function texture:SetTexelSnappingBias(bias) self.texelSnappingBias = bias end
    function texture:SetAllPoints(owner) self.allPoints = owner end
    function texture:SetShown(shown) self.shown = shown end
    function texture:IsShown() return self.shown end
    function texture:IsVisible() return self.shown and (not self.owner or self.owner:IsShown()) end
    function texture:SetAlpha(alpha) self.alpha = alpha end
    function texture:GetAlpha() return self.alpha end
    function texture:SetIgnoreParentAlpha(ignore) self.ignoreParent = ignore end
    function texture:IsIgnoringParentAlpha() return self.ignoreParent == true end
    function texture:Show() self.shown = true end
    function texture:Hide() self.shown = false end
    function texture:GetParent() return self.owner end
    textures[#textures + 1] = texture
    return texture
end
local function Frame(name)
    local frame = { name = name, font = { "Fonts/FRIZQT__.TTF", 12, "" }, shown = true, alpha = 1, mouse = true }
    function frame:GetID() return (self.name and tonumber(self.name:match("^ChatFrame(%d+)$") or "")) or 0 end
    -- GetRegions: every texture and font string created on the frame.
    function frame:GetRegions() return unpack(self.regions or {}) end
    local function Own(owner, region)
        owner.regions = owner.regions or {}
        owner.regions[#owner.regions + 1] = region
        return region
    end
    function frame:CreateTexture() local texture = Texture(); texture.owner = self; return Own(self, texture) end
    function frame:CreateFontString()
        return Own(self, { SetIgnoreParentAlpha = function(label, ignore) label.ignoreParent = ignore end,
            IsIgnoringParentAlpha = function(label) return label.ignoreParent == true end,
            SetPoint = function(label, ...) label.points = label.points or {}; label.points[#label.points + 1] = { ... } end,
            ClearAllPoints = function(label) label.points = {} end,
            GetPoint = function(label, index) return unpack((label.points or {})[index or 1] or {}) end,
            GetNumPoints = function(label) return #(label.points or {}) end,
            SetText = function(label, value)
                if label.value == nil then label.firstTextFont = label.font end
                label.value = value
            end,
            GetShadowColor = function(label) return unpack(label.shadowColor or { 0, 0, 0, 0 }) end,
            GetShadowOffset = function(label) return unpack(label.shadowOffset or { 0, 0 }) end,
            SetShadowColor = function(label, ...) label.shadowColor = { ... } end,
            SetShadowOffset = function(label, ...) label.shadowOffset = { ... } end,
            Show = function(label) label.shown = true end, Hide = function(label) label.shown = false end,
            SetShown = function(label, value) label.shown = value end,
            IsShown = function(label) return label.shown ~= false end,
            GetText = function(label) return label.value end,
            GetUnboundedStringWidth = function(label) return #(label.value or "") * 6 end,
            SetTextColor = function(label, ...) label.color = { ... } end,
            GetTextColor = function(label) return unpack(label.color or { 1, 1, 1, 1 }) end,
            SetJustifyH = function() end, SetWidth = function(label, width) label.width = width end,
            SetWordWrap = function(label, wrap) label.wrap = wrap end,
            SetHeight = function(label, height) label.height = height end,
            GetHeight = function(label) return label.height or 12 end,
            SetFont = function(label, ...) label.font = { ... } end,
            GetFont = function(label) return unpack(label.font or { "Fonts/FRIZQT__.TTF", 12, "" }) end,
            SetAlpha = function(label, alpha) label.alpha = alpha end,
            GetAlpha = function(label) return label.alpha or 1 end,
            SetMaxLines = function(label, lines) label.maxLines = lines end })
    end
    function frame:GetName() return self.name end
    function frame:GetSpacing() return self.spacing or 2 end
    function frame:SetSpacing(value) self.spacing = value end
    function frame:GetParent() return self.parent end
    function frame:SetParent(parent) self.parent = parent end
    function frame:GetFont() return unpack(self.font) end
    function frame:SetFont(path, size, flags) self.font = { path, size, flags } end
    function frame:GetShadowColor() return unpack(self.shadowColor or { 0, 0, 0, 0 }) end
    function frame:SetShadowColor(...) self.shadowColor = { ... } end
    function frame:GetShadowOffset() return unpack(self.shadowOffset or { 0, 0 }) end
    function frame:SetShadowOffset(...) self.shadowOffset = { ... } end
    function frame:SetSize(width, height) self.width, self.height = width, height end
    function frame:GetWidth() return self.width or 64 end
    function frame:GetLeft() return 0 end
    function frame:GetRight() return self:GetWidth() end
    function frame:GetHeight() return self.height or 32 end
    function frame:GetRect() return unpack(self.fixtureRect or {}) end
    function frame:GetSize() return self:GetWidth(), self:GetHeight() end
    function frame:SetAllPoints(owner)
        self.points = { { "TOPLEFT", owner, "TOPLEFT" }, { "BOTTOMRIGHT", owner, "BOTTOMRIGHT" } }
    end
    function frame:SetWidth(width) self.width = width end
    function frame:SetHeight(height) self.height = height end
    function frame:ClearAllPoints() self.points = {} end
    function frame:GetPoint(index) return unpack((self.points or {})[index or 1] or {}) end
    function frame:GetNumPoints() return #(self.points or {}) end
    function frame:SetPoint(...) self.points = self.points or {}; self.points[#self.points + 1] = { ... } end
    function frame:SetShown(shown) self.shown = shown end
    function frame:IsShown() return self.shown end
    function frame:IsVisible() return self.shown end
    function frame:Show() self.shown = true end
    function frame:Hide() self.shown = false end
    function frame:SetFrameStrata(strata) self.strata = strata end
    function frame:GetFrameStrata() return self.strata or "LOW" end
    function frame:SetFrameLevel(level) self.level = level end
    function frame:GetFrameLevel() return self.level or 1 end
    function frame:EnableMouse(enabled) self.mouse = enabled end
    function frame:IsMouseEnabled() return self.mouse end
    function frame:SetPassThroughButtons(button)
        assert(not lockdown, "mouse pass-through changed in combat")
        self.passThrough = button
    end
    function frame:SetMouseClickEnabled(enabled) self.mouseClicks = enabled end
    function frame:IsMouseClickEnabled() return self.mouseClicks ~= false end
    function frame:SetMouseMotionEnabled(enabled) self.mouseMotion = enabled end
    function frame:IsMouseMotionEnabled() return self.mouseMotion ~= false end
    function frame:SetMovable(value) self.movable = value end
    function frame:RegisterForDrag(button) self.dragButton = button end
    function frame:StartMoving() self.moving = true end
    function frame:StopMovingOrSizing() self.moving = false end
    -- The client keeps an alpha rounded: 0.2 does not read back as the Lua number 0.2.
    function frame:SetAlpha(alpha) self.alpha = math.floor(alpha * 2 ^ 24 + .5) / 2 ^ 24 end
    function frame:GetAlpha() return self.alpha end
    function frame:GetEffectiveAlpha() return self.alpha * (self.parent and self.parent:GetEffectiveAlpha() or 1) end
    function frame:RegisterForClicks() end
    function frame:SetClampedToScreen(value) self.clamped = value end
    function frame:SetClampRectInsets(...) self.clampInsets = { ... } end
    function frame:IsClampedToScreen()
        if self.clamped ~= nil then return self.clamped end
        return self.name and self.name:match("^ChatFrame%d+$") ~= nil or false
    end
    function frame:SetScale(value) self.scale = value end
    function frame:GetScale() return self.scale or 1 end
    function frame:GetEffectiveScale() return self:GetScale() end
    function frame:SetBackdrop() end
    function frame:SetBackdropColor() end
    function frame:SetBackdropBorderColor() end
    function frame:SetTextColor() end
    function frame:SetTextInsets() end
    function frame:SetAutoFocus(value) self.autoFocus = value end
    function frame:SetMaxBytes(value) self.maxBytes = value end
    function frame:SetEnabled(value) self.enabled = value end
    function frame:IsResizable() return self.resize ~= false end
    function frame:SetResizable(value) self.resize = value end
    function frame:SetFocus() self.focused = true end
    function frame:ClearFocus() self.focused = false end
    function frame:HasFocus() return self.focused == true end
    function frame:GetFading() return self.fading == true end
    function frame:SetFading(value) self.fading = value end
    function frame:GetTimeVisible() return self.timeVisible or 60 end
    function frame:SetTimeVisible(value) self.timeVisible = value end
    function frame:GetFadeDuration() return self.fadeDuration or 3 end
    function frame:SetFadeDuration(value) self.fadeDuration = value end
    -- Blizzard dispatches a chat frame's or edit box's scripts from its own
    -- chat code (Show, SetFocus, SetText): chat follows Suite.ChatState.
    function frame:HookScript(script)
        error("chat hooked the " .. script .. " script of " .. tostring(self.name))
    end
    function frame:HighlightText() self.highlighted = true end
    function frame:SetText(value) self.text = value end
    function frame:GetText() return self.text end
    function frame:GetNumMessages() return #(self.messages or {}) end
    function frame:GetMessageInfo(index) return self.messages and self.messages[index] end
    function frame:SetScript(script, callback) self.scripts = self.scripts or {}; self.scripts[script] = callback end
    function frame:SetAttribute(key, value) self.attributes = self.attributes or {}; self.attributes[key] = value end
    function frame:GetAttribute(key) return self.attributes and self.attributes[key] end
    function frame:IsMouseOver() return self.mouseOver == true end
    function frame:Click(mouseButton)
        self.clicks = (self.clicks or 0) + 1
        if self.scripts and self.scripts.OnClick then self.scripts.OnClick(self, mouseButton) end
    end
    function frame:ScrollToBottom() self.scrolled = (self.scrolled or 0) + 1 end
    return frame
end
local secureButtons = {}
CreateFrame = function(_, _, parent, template)
    local frame = Frame(nil)
    frame.parent, frame.template = parent, template
    if template == "SecureActionButtonTemplate" then secureButtons[#secureButtons + 1] = frame end
    if template == "InputBoxInstructionsTemplate" then frame.Instructions = frame:CreateFontString() end
    if template == "InputScrollFrameTemplate,BackdropTemplate" then
        for _, key in ipairs({ "TopLeftTex", "TopTex", "TopRightTex", "LeftTex", "MiddleTex", "RightTex",
            "BottomLeftTex", "BottomTex", "BottomRightTex", "CharCount" }) do frame[key] = Texture() end
        frame.EditBox = Frame(nil)
    end
    return frame
end
local stateDrivers = {}
RegisterStateDriver = function(frame, state, values) stateDrivers[frame] = { state = state, values = values } end
-- SecureActionButton_OnClick of a "click" action (SecureTemplates.lua, live
-- and forever) clicks its clickbutton from secure code.
local secureClick = false
local function SecureClick(frame, mouseButton)
    assert(frame.template == "SecureActionButtonTemplate" and frame:GetAttribute("type") == "click",
        "the frame is no secure click button")
    secureClick = true
    frame:GetAttribute("clickbutton"):Click(mouseButton)
    secureClick = false
end
-- Blizzard's panel buttons (QuickJoinToastButton, ChatFrameChannelButton,
-- TextToSpeechButton) open their panel through ShowUIPanel from OnClick.
local panelOpens = {}
local function PanelOnClick(button) panelOpens[#panelOpens + 1] = { button = button, secure = secureClick } end
UIParent = Frame("UIParent")
UIParent:SetSize(1920, 1080)
ChatFrame1 = Frame("ChatFrame1")
ChatFrame1.isDocked = 1
ChatFrame1.isStaticDocked = true
ChatFrame1.Background = Texture()
ChatFrame1TopLeftTexture = Texture()
-- The button frame's chrome is a named texture of ChatFrame1.buttonFrame.
ChatFrame1.buttonFrame = Frame("ChatFrame1ButtonFrame")
ChatFrame1ButtonFrameBackground = Texture()
ChatFrame1Tab = Frame("ChatFrame1Tab")
ChatFrame1Tab.Left = Texture()
ChatFrame1Tab.ActiveLeft = Texture()
ChatFrame1Tab.noMouseAlpha = 0.4
ChatFrame1Tab.mouseOverAlpha = 1
ChatFrame1Tab.Text = ChatFrame1Tab:CreateFontString()
ChatFrame1Tab.Text:SetText("General")
ChatFrame1EditBox = Frame("ChatFrame1EditBox")
ChatFrame1EditBox.Left = Texture()
ChatFrame1.editBox = ChatFrame1EditBox
QuickJoinToastButton = Frame("QuickJoinToastButton")
ChatFrameChannelButton = Frame("ChatFrameChannelButton")
TextToSpeechButton = Frame("TextToSpeechButton")
for _, button in ipairs({ QuickJoinToastButton, ChatFrameChannelButton, TextToSpeechButton }) do
    button:SetScript("OnClick", PanelOnClick)
end
-- Blizzard's chat menu button is a DropdownButton (Blizzard_Menu/DropdownButton.xml
-- and .lua, live and forever): the press opens and closes its menu
-- (OnMouseDown_Intrinsic -> SetMenuOpen, ignored with Shift), its own OnClick
-- (ChatFrameMenuButtonMixin:OnClick) only hides a help tip, and Blizzard's
-- menu closes on its next frame once the button is not visible.
ChatFrameMenuButton = Frame("ChatFrameMenuButton")
ChatFrameMenuButton.parent = ChatFrame1.buttonFrame
ChatFrameMenuButton:SetSize(32, 32)
ChatFrameMenuButton:SetScale(.8)
ChatFrameMenuButton:SetFrameLevel(2)
ChatFrameMenuButton:SetPoint("BOTTOM", ChatFrame1.buttonFrame, "BOTTOM", 0, 0)
function ChatFrameMenuButton:IsProtected() return false end
local physicalPress
ChatFrameMenuButton:SetScript("OnClick", function() end)
function ChatFrameMenuButton:IsMenuOpen() return self.menu ~= nil end
function ChatFrameMenuButton:SetMenuOpen(open)
    assert(physicalPress == self, "Suite generated the chat menu outside the native hardware press")
    if open and not self.menu then
        self.menu = {}
        self.menuOpens = (self.menuOpens or 0) + 1
    elseif not open then
        self.menu = nil
    end
end
function ChatFrameMenuButton:IsVisible() return self.shown and ChatFrame1.shown end
local function NativeMenuDown(self)
    if not IsShiftKeyDown() then self:SetMenuOpen(not self:IsMenuOpen()) end
end
ChatFrameMenuButton:SetScript("OnMouseDown", NativeMenuDown)
local shiftDown = false
IsShiftKeyDown = function() return shiftDown end
-- A hardware click on a Suite button: the press first reaches Blizzard's menu
-- manager (GLOBAL_MOUSE_DOWN closes an open menu unless the pressed frame's
-- HandlesGlobalMouseEvent answers true, Blizzard_Menu/Menu.lua), then the
-- button's OnMouseDown, OnMouseUp and OnClick.
local function HardwareClick(button, mouseButton)
    local handled = button.HandlesGlobalMouseEvent and button:HandlesGlobalMouseEvent(mouseButton, "GLOBAL_MOUSE_DOWN")
    if not handled then ChatFrameMenuButton.menu = nil end
    local guard = button.menuGuard
    if guard and guard:IsShown() then
        assert(guard:IsMouseClickEnabled() and not guard:IsMouseMotionEnabled()
            and select(2, guard:GetPoint(1)) == button and select(2, guard:GetPoint(2)) == button)
        button = guard
    elseif button.passThrough == mouseButton then
        local native = ChatFrameMenuButton
        assert(native:IsVisible() and native:IsMouseEnabled() and native:GetAlpha() == 0
            and native.scripts.OnMouseDown == NativeMenuDown and native:GetFrameLevel() < button:GetFrameLevel()
            and native:GetFrameLevel() > button:GetParent():GetFrameLevel()
            and select(2, native:GetPoint(1)) == button and native:GetNumPoints() == 1
            and native:GetWidth() * native:GetEffectiveScale() == button:GetWidth() * button:GetEffectiveScale()
            and native:GetHeight() * native:GetEffectiveScale() == button:GetHeight() * button:GetEffectiveScale(),
            "a sidebar press missed the physical Blizzard dropdown target")
        button = native
    end
    local scripts = button.scripts or {}
    for _, script in ipairs({ "OnMouseDown", "OnMouseUp", "OnClick" }) do
        physicalPress = script == "OnMouseDown" and button or nil
        if scripts[script] then scripts[script](button, mouseButton) end
        physicalPress = nil
    end
end
ChatFrameToggleVoiceDeafenButton = Frame("ChatFrameToggleVoiceDeafenButton")
ChatFrameToggleVoiceMuteButton = Frame("ChatFrameToggleVoiceMuteButton")
BNGetNumFriends = function() return 5, 3 end
C_FriendList = { GetNumOnlineFriends = function() return 2 end }
SELECTED_CHAT_FRAME = ChatFrame1
GENERAL_CHAT_DOCK = Frame("GeneralDockManager")
GENERAL_CHAT_DOCK.selected = ChatFrame1
GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES = { ChatFrame1 }
CHAT_FRAMES = { "ChatFrame1" }
-- One built-in window, so later windows arrive through CHAT_FRAMES like
-- Blizzard's temporary windows. NUM_CHAT_WINDOWS is only a deprecation alias.
Constants = { ChatFrameConstants = { MaxChatWindows = 1 } }
-- Blizzard's per-character window store, written by the tab menu's Font Size.
local storedSizes = {}
function GetChatWindowInfo(id) return "General", storedSizes[id] or 14 end
function SetChatWindowSize(id, size) storedSizes[id] = size end
-- Blizzard_GameTooltip builds GameTooltip at startup on both clients.
GameTooltip = Frame("GameTooltip")
GameTooltip.shown = false
function GameTooltip:SetOwner(owner, anchor) self.owner, self.anchor = owner, anchor end
function GameTooltip:IsOwned(frame) return self.owner == frame end
EditModeManagerFrame = Frame("EditModeManagerFrame")
EditModeManagerFrame:Hide()
-- Suite.ChatState drives the module (MSUF_Suite/Core/ChatState.lua): its
-- reports stand in for what Blizzard just did. Each driver below is named
-- after the Blizzard function whose effect it reports.
local chatState = dofile(root .. "/tools/tests/suite_test_support.lua").ChatStateMock()
NS.ChatState = chatState
local Report = chatState.Report
local function temporaryHook() Report("windows") end
local function newWindowHook() Report("windows") end
local function selectHook()
    Report("selection")
    Report("layout")
end
local function tabAlphaHook() Report("layout") end
local function dockTabsHook() Report("layout") end
-- Blizzard recolors a tab as (un)selected in its dock layout; the module
-- recolors every styled tab after it from the dock's own selection. In
-- combat the dock geometry waits, as it did after FCFDock_UpdateTabs.
local function tabColorsHook(tab, selected)
    local frame = _G[tab:GetName():sub(1, -4)]
    local before, queue = GENERAL_CHAT_DOCK.selected, S.Queue
    GENERAL_CHAT_DOCK.selected = selected and frame or nil
    if lockdown then S.Queue = function() end end
    Report("layout")
    GENERAL_CHAT_DOCK.selected, S.Queue = before, queue
end
-- Blizzard's chrome fades (FCF_FadeInChatFrame, FCF_FadeOutChatFrame in
-- Blizzard_ChatFrameBase/Mainline/FloatingChatFrame.lua) set hasBeenFaded
-- and run UIFrameFadeIn or UIFrameFadeOut on the tab, from its alpha toward
-- its mouse-over or no-mouse alpha. Live reads those from the tab's own
-- fields; Forever reads them from ChatFrameUtil.GetTabAlphas, side tables
-- that only Forever's FCFTab_UpdateAlpha fills (Shared/ChatFrameUtil.lua),
-- so a field written on the tab never reaches a Forever fade. ChatState
-- reports the hover change, then every frame while the fade runs; the fade
-- ends at its end alpha (Blizzard_SharedXMLBase/FrameUtil.lua).
local foreverTabAlphas = {}
UIFrameFadeRemoveFrame = function() error("chat rewrote Blizzard's shared fade list") end
-- What the player reads: a held label ignores the tab frame's alpha.
local function Readable(tab)
    local label = tab.Text
    local alpha = label.alpha or 1
    if label.ignoreParent then return alpha end
    return alpha * tab:GetAlpha()
end
local function ChromeFade(frame, hovered, client)
    local tab = _G[frame:GetName() .. "Tab"]
    local mouseOverAlpha, noMouseAlpha = tab.mouseOverAlpha, tab.noMouseAlpha
    if client == "forever" then mouseOverAlpha, noMouseAlpha = unpack(foreverTabAlphas[tab]) end
    frame.hasBeenFaded = hovered or nil
    Report("hover", frame, hovered)
    tab:SetAlpha(hovered and mouseOverAlpha or noMouseAlpha)
    return Readable(tab)
end
FCF_OpenTemporaryWindow = function() end
FCF_OpenNewWindow = function() end
FCF_Close = function() end
FCF_StopDragging = function() end
FCFDock_SelectWindow = function() end
FCFTab_UpdateAlpha = function() end
FCFTab_UpdateColors = function() end
FCFDock_UpdateTabs = function() end
IsInInstance = function() return false end
-- Blizzard_SharedXML's link registry (both clients); Chat registers msufurl once.
local linkHandlers = {}
LinkUtil = { RegisterLinkHandler = function(kind, handler)
    assert(not linkHandlers[kind], "a link handler was registered twice")
    linkHandlers[kind] = handler
end }
CHAT_FRAME_FADE_OUT_TIME = 2.0
S.RestoreCVar = function() end
S.RefreshOwnedMovers = function() end
-- Styling alone never hooks the message path; the opt-in idle fade adds a
-- post-hook on AddMessage and follows Blizzard's chrome fade.
local messageHooks, hooksByFrame = 0, {}
local function closedHook() Report("windows") end
local messageTicks = {}
C_Timer = { After = function(delay, callback)
    assert(delay == 0, "unexpected timer before exercising idle fade")
    messageTicks[#messageTicks + 1] = callback
end }
local function FlushWindowUpdates()
    local pending = messageTicks
    messageTicks = {}
    for _, callback in ipairs(pending) do callback() end
end
FCF_IsChatWindowIndexActive = function(id)
    local frame = _G["ChatFrame" .. id]
    return frame and frame.nativeOpen ~= false
end
-- AddMessage keeps its secure post-hook (the wrapper reads as secure); no
-- global chat function and no other chat frame method is hooked.
hooksecurefunc = function(name, callback)
    assert(type(name) == "table", "chat hooked the global " .. tostring(name))
    assert(callback == "AddMessage", "chat hooked a native chat frame method other than AddMessage")
    messageHooks = messageHooks + 1
    assert(not hooksByFrame[name], "a permanent post-hook was installed twice")
    hooksByFrame[name] = true
end

function S.Install(id, module)
    if id == "chatComfort" then S.comfort = module return end
    if id == "chatMessenger" then S.messenger = module return end
    assert(id == "chat")
    S.module = module
end
function S.Queue() error("chat update should not poll or queue out of combat") end
assert(loadfile(root .. "/MSUF_Suite/Core/InventoryRules.lua"))("MSUF_Suite", NS)
NS.RGB = S.RGB
assert(loadfile(root .. "/MSUF_Suite/Core/GlowBorder.lua"))("MSUF_Suite", NS)
local private = { NS = NS, Suite = S }
-- The runtime files load in TOC order into one private table (Bootstrap only
-- fills it from _G.MSUFSuite, which this fixture passes in directly).
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local chatDefaults, catalogNS = Support.CatalogDefaults(root, "chat")
do
    local fonts = Support.LayerPlatform(root)
    S.OwnedElementLevel, S.ApplyHUDLayer = fonts.OwnedElementLevel, fonts.ApplyHUDLayer
    fonts.ResolveFont, fonts.GlobalFontPath = S.ResolveFont, S.GlobalFontPath
    NS.ResolveChatFont = fonts.ResolveChatFont
end
NS.ChatBubbleSources, NS.ChatSoundChannels = catalogNS.ChatBubbleSources, catalogNS.ChatSoundChannels
NS.ChatLineLimits = catalogNS.ChatLineLimits
NS.CompileChatPhrases = catalogNS.CompileChatPhrases
assert(catalogNS.TestChatPhrases(" WTS ; [gold] ", "Buy [GOLD]") == "[GOLD]")
assert(not catalogNS.TestChatPhrases("x.y", "xay"), "testing a phrase must not interpret Lua patterns")
NS.ValidChatTimestampFormat = catalogNS.ValidChatTimestampFormat
local CHAT_FILES = { "Bootstrap.lua", "Shared.lua", "HeaderClock.lua", "InputAnimation.lua", "Appearance.lua", "Comfort.lua", "MinimalChrome.lua", "FadeAnimation.lua", "Unread.lua", "Sidebar.lua", "Copy.lua", "History.lua", "HistoryBrowser.lua", "Fade.lua",
    "Notices.lua", "Messages.lua", "SpamFilter.lua", "Positions.lua", "Floating.lua", "ToolbarGeometry.lua", "Toolbar.lua", "CompleteMessages.lua", "Window.lua", "PreviewSnapshot.lua", "Preview.lua", "Bubbles.lua", "Controller.lua",
    "MessengerData.lua", "MessengerWindow.lua", "Messenger.lua" }
local tocFiles = Support.TocFiles(root, "MSUF_Suite_Chat")
assert(#tocFiles == #CHAT_FILES, "the Chat TOC must list " .. #CHAT_FILES .. " files")
for i = 1, #CHAT_FILES do
    assert(tocFiles[i] == CHAT_FILES[i], "Chat TOC order: expected " .. CHAT_FILES[i] .. " at " .. i)
end
-- The shared windows and copy dialog (MSUF_Suite_Modules/Dialogs.lua).
S.SetFont = S.SetFont or function(fontString, path, size, flags)
    fontString:SetFont(path or globalFont, size, flags or "")
    return flags
end
function S.SetStyledFont(label, path, size, outline, rendering, shadow, opacity, distance)
    S.SetFont(label, path, size, S.FontFlags(outline, rendering))
    local on = shadow and rendering ~= 3
    label:SetShadowColor(0, 0, 0, on and opacity / 100 or 0)
    label:SetShadowOffset(on and distance or 0, on and -distance or 0)
end
assert(loadfile(root .. "/MSUF_Suite_Modules/Dialogs.lua"))("MSUF_Suite_Modules", { Suite = S })
-- The shared tool window (ToolListWindow.lua): Disable only has to close the saved chat search it opened.
local closedTools = {}
S.ToolListWindow = { Close = function(owner) closedTools[#closedTools + 1] = owner end }
Support.Load(root, "MSUF_Suite_Chat", private, nil, { ["Bootstrap.lua"] = true })
local module = assert(S.module)
assert(module == private.Chat.M, "Controller.lua did not install the shared module table")
assert(S.comfort and S.comfort ~= module, "Chat behavior did not register independently")
assert(S.messenger and S.messenger ~= module, "Whisper messenger did not register independently")
local ctx = { callbacks = {}, combat = {}, restored = 0, original = {}, properties = {} }
function ctx:Event(event, fn, options)
    self.callbacks[event], self.combat[event] = fn, Support.InCombatOption(options) or nil
end
function ctx:RemoveEvent(event) self.callbacks[event], self.combat[event] = nil, nil end
function ctx:Property(frame, getter, setter, value)
    local owned = self.properties[frame] or {}
    self.properties[frame] = owned
    local record = owned[setter] or { getter = getter, before = frame[getter](frame) }
    owned[setter] = record
    frame[setter](frame, value)
    record.applied = frame[getter](frame)
end
-- As in Runtime.lua: only the applied value is undone, a later foreign one stays.
function ctx:RestoreProperty(frame, setter)
    local owned = self.properties[frame]
    local record = owned and owned[setter]
    if not record then return end
    if frame[record.getter](frame) == record.applied then frame[setter](frame, record.before) end
    owned[setter] = nil
end
function ctx:Alpha(frame, value) self:Property(frame, "GetAlpha", "SetAlpha", value) end
function ctx:UnprotectedProperty(frame, getter, setter, value)
    self:Property(frame, getter, setter, value)
    return true
end
-- The plain-field writer chat tabs once used (Context:Field, since removed
-- from MSUF_Suite_Modules/Runtime.lua). It stays in the fixture so a return to
-- field writes is judged by what each client's fade does with them; the
-- module must leave it unused.
ctx.fields = {}
function ctx:Field(frame, key, value)
    local record = self.fields[frame] or {}
    self.fields[frame] = record
    if record[key] == nil then record[key] = frame[key] end
    frame[key] = value
end
function ctx:RestoreFields(frame)
    local record = self.fields[frame]
    if record then for key, value in pairs(record) do frame[key] = value end; self.fields[frame] = nil end
end
ctx.anchors, ctx.points = {}, {}
function ctx:Anchor(frame, point, relative, relativePoint, x, y)
    self.anchors[frame] = self.anchors[frame] or { points = frame.points }
    frame:ClearAllPoints()
    frame:SetPoint(point, relative, relativePoint, x, y)
    self.points[frame] = { point = point, relative = relative, relativePoint = relativePoint, x = x, y = y }
end
function ctx:RestorePoints(frame)
    local record = self.anchors[frame]
    if record then frame.points, self.anchors[frame] = record.points, nil end
    self.points[frame] = nil
end
function ctx:HideControl(frame, hidden)
    if not frame then return end
    if hidden then
        self:Alpha(frame, 0)
        self:Property(frame, "IsMouseEnabled", "EnableMouse", false)
    else
        self:RestoreProperty(frame, "SetAlpha")
        self:RestoreProperty(frame, "EnableMouse")
    end
end
function ctx:Tuple(frame, getter, setter, ...)
    if lockdown then return end
    local record = self.original[frame] or {}
    self.original[frame] = record
    record[setter] = record[setter] or { before = { frame[getter](frame) } }
    frame[setter](frame, ...)
    record[setter].applied = { frame[getter](frame) }
end
function ctx:TextColor(frame, ...)
    if lockdown then
        local owned = self.original[frame] and self.original[frame].SetTextColor
        if owned then frame:SetTextColor(...); owned.applied = { ... } end
    else self:Tuple(frame, "GetTextColor", "SetTextColor", ...) end
end
function ctx:RestoreTuple(frame, setter)
    self.restored = self.restored + 1
    local record = self.original[frame]
    if record and record[setter] then frame[setter](frame, unpack(record[setter].before)); record[setter] = nil end
end
-- The runtime's contract (MSUF_Suite_Modules/Runtime.lua): the module never
-- reaches into the context's private tuple records.
function ctx:UpdateTupleBefore(frame, setter, index, current, explicit)
    local record = self.original[frame] and self.original[frame][setter]
    if not record then return false end
    if record.applied and (explicit or current ~= record.applied[index]) then record.before[index] = current end
    return true, unpack(record.before)
end
-- The shipped context timers (MSUF_Suite_Modules/Timers.lua) on the stub.
NS.Dispatch = NS.Dispatch or S.Dispatch
module.context = Support.ModuleTimers(root, S, NS)("chat", module, ctx)
module.active = true
-- The catalog defaults, as the controller hands them over, plus this test's look.
module.config = {
    panelColor = "0a1220", panelAlpha = 74, borderColor = "41627a", borderAlpha = 78,
    borderSize = 1, accentColor = "57c7df", accentAlpha = 88, tabAccent = true,
    tabActiveColor = "f4f7fb", tabInactiveColor = "aab5c2",
    tabPanel = true, sidebarPanel = true, sidebarWidth = 28,
    tabHeight = 24, tabBorderSize = 0, tabIndividualPanels = false,
    tabActiveAlpha = 80, tabInactiveAlpha = 50,
    inputPanel = true, inputColor = "0a1522", inputAlpha = 86, padding = 4,
    fontSize = 15, tabFontSize = 0,
    font = "", tabFont = "", fontOutline = 1, fontRendering = 3, fontShadow = 1,
    copyMessages = false,
}
for key, value in pairs(chatDefaults) do
    if module.config[key] == nil then module.config[key] = value end
end
if arg[4] == "geometry" then
    return { Chat = private.Chat, NS = NS, Suite = S, module = module, context = ctx, Frame = Frame,
        state = chatState, flush = FlushWindowUpdates, reports = reports,
        combat = function(on) inCombat, lockdown = on, on end }
end
inCombat, NS.startingBeforeLockdown = true, true
module:Enable()
assert(module.visuals[ChatFrame1] and module.visuals[ChatFrame1].input,
    "combat reload did not apply chat and input chrome before lockdown")
inCombat, NS.startingBeforeLockdown = false, nil
FlushWindowUpdates()
assert(#messageTicks == 0, "idle chat scheduled another timer")
do
    local chat, input = ChatFrame1, ChatFrame1EditBox
    local clickAnywhere = Frame("ChatFrame1ClickAnywhereButton")
    chat.clickAnywhereButton = clickAnywhere
    chat.fixtureRect, input.fixtureRect = { 5, 5, 294, 157 }, { 2, 6, 300, 32 }
    module.config.inputY = 38
    module:Refresh()
    FlushWindowUpdates()
    local point, relative, edge, x, y = input:GetPoint(1)
    assert(module.config.inputKeepLinksClear and not input:IsMouseClickEnabled() and not clickAnywhere:IsMouseClickEnabled(),
        "an idle input or the IM click surface still takes the chat link's click")
    assert(not input:IsMouseMotionEnabled() and not clickAnywhere:IsMouseMotionEnabled(),
        "chat link hover still belongs to the input surface")
    assert(point == "TOPLEFT" and relative == chat and edge == "BOTTOMLEFT" and x == -4 and y == 32,
        "link protection changed the saved input placement")
    Report("box", "focus", input)
    assert(not input:IsMouseClickEnabled(), "focus report wrote the native edit box inline")
    input:SetFocus()
    FlushWindowUpdates()
    assert(input:HasFocus() and input:IsMouseClickEnabled() and input:IsMouseMotionEnabled(),
        "mouse editing did not return after keyboard focus")
    Report("box", "release", input)
    input:ClearFocus()
    local originalQueue, queued = S.Queue, false
    S.Queue = function(moduleID) queued = moduleID == "chat" end
    inCombat = true
    FlushWindowUpdates()
    assert(queued and input:IsMouseClickEnabled(), "click protection changed the native editor in combat")
    inCombat = false
    S.Queue = originalQueue
    Report("geometry", chat)
    FlushWindowUpdates()
    assert(not input:IsMouseClickEnabled(), "click protection did not return after focus was lost")
    input.fixtureRect[2] = -32
    Report("geometry", chat)
    FlushWindowUpdates()
    assert(input:IsMouseClickEnabled(), "an editor outside the messages must remain clickable")
    module.config.inputKeepLinksClear, module.config.inputY = false, 0
    module:Refresh()
    FlushWindowUpdates()
    assert(clickAnywhere:IsMouseClickEnabled(), "disabling link protection did not return the native click surface")
    chat.clickAnywhereButton, chat.fixtureRect, input.fixtureRect = nil, nil, nil
    module.config.inputKeepLinksClear = true
end
do
    -- Retail profile at the bottom of the screen. In IM mode Blizzard leaves the
    -- inactive edit box shown at .35 alpha, clamped over the last messages.
    local c, v, input = module.config, module.visuals[ChatFrame1], ChatFrame1EditBox
    local padding, height, opacity, border = c.padding, c.inputHeight, c.inputAlpha, c.borderAlpha
    local function CheckArt(visible)
        assert(v.input:IsShown() == visible, "idle IM input covered the last messages")
        for i = 1, 4 do
            assert(v.inputEdges[i]:IsShown() == visible, "wrong input border visibility on side " .. i)
        end
        assert(v.panel:IsShown() and v.edges[4]:IsShown(), "typing changed the outer chat frame")
    end
    c.padding, c.inputHeight, c.inputAlpha, c.borderAlpha = 3, 28, 85, 100
    ChatFrame1.fixtureRect, input.fixtureRect = { 5, 3, 472, 200 }, { 2, 0, 478, 28 }
    NS.Client.isForever = true
    input:Show()
    input:SetAlpha(.35)
    module:Refresh()
    FlushWindowUpdates()
    CheckArt(false)
    assert(input:IsShown() and math.abs(input:GetAlpha() - .35) < .001, "native IM input was changed")
    for _, forever in ipairs({ true, false }) do
        NS.Client.isForever = forever
        Report("box", "show", input)
        CheckArt(false)
        input:SetFocus()
        Report("box", "focus", input)
        CheckArt(true)
        module:Refresh()
        FlushWindowUpdates()
        CheckArt(true)
        inCombat = true
        input:ClearFocus()
        Report("box", "release", input)
        CheckArt(false)
        inCombat = false
        Report("box", "focus", input)
        CheckArt(true)
        Report("box", "hide", input)
        CheckArt(false)
        FlushWindowUpdates()
    end
    ChatFrame1.fixtureRect, input.fixtureRect = nil, nil
    c.padding, c.inputHeight, c.inputAlpha, c.borderAlpha = padding, height, opacity, border
    input:SetAlpha(1)
    module:Refresh()
    FlushWindowUpdates()
end
-- Modern Dark's panel geometry must not depend on a previous native layout.
local nativeChatPoints, otherChatPoints = ChatFrame1.points, ChatFrame1Tab.points
module.config.lockWindowPosition, module.config.windowX, module.config.windowY = true, 12, 12
module:Refresh()
local placed = ChatFrame1.points[1]
assert(placed[1] == "BOTTOMLEFT" and placed[2] == UIParent and placed[3] == "BOTTOMLEFT"
    and placed[4] == 12 and placed[5] == 12, "profile did not anchor the main chat at the reference's screen margin")
assert(ChatFrame1Tab.points == otherChatPoints, "anchoring the main chat moved another window")
-- An imported position may only fit the original display. ChatState reports
-- resolution and scale changes through the same windows notification.
do
    local c, chat, oldClient = module.config, ChatFrame1, NS.Client.isForever
    local locked, width, height, side = c.lockWindowSize, c.windowWidth, c.windowHeight, c.sidebarSide
    c.lockWindowSize, c.windowWidth, c.windowHeight, c.sidebarSide = true, 320, 170, 2
    for _, forever in ipairs({ false, true }) do
        NS.Client.isForever = forever
        c.windowX, c.windowY = 1380.25, 740.5
        module:Refresh()
        UIParent:SetSize(960, 600)
        UIParent:SetScale(.75)
        Report("windows")
        FlushWindowUpdates()
        local _, parent, _, x, y = chat:GetPoint(1)
        assert(parent == UIParent and x == 720 - 320 - c.padding - c.sidebarWidth
            and y == 450 - 170 - private.Chat.SidebarTop(c, chat),
            "locked chat left the smaller scaled display")
        assert(not chat:IsClampedToScreen() and not private.Chat.WindowGeometryChanged(chat),
            "the recovered chat position is still considered displaced")
        assert(c.windowX == 1380.25 and c.windowY == 740.5, "screen recovery rewrote the profile")
        UIParent:SetSize(1920, 1080)
        UIParent:SetScale(1)
        Report("windows")
        FlushWindowUpdates()
        assert(chat.points[1][4] == c.windowX and chat.points[1][5] == c.windowY,
            "chat did not return to its saved position on the larger display")
        c.windowX, c.windowY = -300, -240
        module:Refresh()
        assert(chat.points[1][4] >= 0 and chat.points[1][5] >= 0 and c.windowX == -300 and c.windowY == -240,
            "negative imported position hid the window or changed the profile")
    end
    NS.Client.isForever = oldClient
    c.lockWindowSize, c.windowWidth, c.windowHeight, c.sidebarSide = locked, width, height, side
    c.windowX, c.windowY = 12, 12
    module:Refresh()
    FlushWindowUpdates()
end
-- Native chat refreshes during a Suite drag must not replay the old saved
-- anchor. Explicit refreshes still own commits, undo and discard.
S.editMode = true
ChatFrame1:ClearAllPoints()
ChatFrame1:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 78, 90)
for _, event in ipairs({ "UPDATE_CHAT_WINDOWS", "UPDATE_FLOATING_CHAT_WINDOWS" }) do
    ctx.callbacks[event](module, event)
    assert(ChatFrame1.points[1][4] == 78 and ChatFrame1.points[1][5] == 90,
        event .. " snapped a Suite chat drag to the old saved anchor")
end
temporaryHook()
assert(ChatFrame1.points[1][4] == 78, "temporary chat opening snapped a Suite drag")
newWindowHook()
assert(ChatFrame1.points[1][4] == 78, "new chat opening snapped a Suite drag")
ctx.callbacks.ADDON_LOADED(module, "ADDON_LOADED", "Blizzard_ChatFrame")
assert(ChatFrame1.points[1][4] == 78, "native addon refresh snapped a Suite drag")
module.config.windowX, module.config.windowY = 78, 90
module:Refresh()
assert(ChatFrame1.points[1][4] == 78 and ChatFrame1.points[1][5] == 90, "drag commit lost its position")
module.config.windowX, module.config.windowY = 12, 12
module:Refresh()
assert(ChatFrame1.points[1][4] == 12 and ChatFrame1.points[1][5] == 12, "explicit undo did not restore the saved anchor")
S.editMode = false
local anchorQueued, anchorQueue = {}, S.Queue
S.Queue = function(id) anchorQueued[#anchorQueued + 1] = id end
lockdown, module.config.windowX = true, 48
module:Refresh()
assert(ChatFrame1.points[1][4] == 12, "profile anchor changed during combat")
lockdown = false
module:Refresh()
assert(ChatFrame1.points[1][4] == 48, "deferred profile anchor did not refresh after combat")
module.config.lockWindowPosition = false
module:Refresh()
assert(ChatFrame1.points == nativeChatPoints, "leaving the profile anchor lost the native chat layout")
assert(#anchorQueued == 1 and anchorQueued[1] == "chat", "combat did not queue the profile anchor once")
S.Queue = anchorQueue
-- Chat moves frames (a geometry module), so its window listeners wait for
-- the end of combat; the friend count is plain text and also updates in
-- combat (the context's allowCombat). The message and bubble contracts
-- check their own listeners.
assert(module.geometry == true, "Chat is no longer a geometry module")
function ctx:CheckFriendEvents(wanted)
    for _, event in ipairs({ "FRIENDLIST_UPDATE", "BN_FRIEND_LIST_SIZE_CHANGED", "BN_FRIEND_ACCOUNT_ONLINE",
        "BN_FRIEND_ACCOUNT_OFFLINE", "BN_CONNECTED", "BN_DISCONNECTED" }) do
        if wanted then
            assert(ctx.callbacks[event] and ctx.combat[event] == true, event .. " does not also run in combat")
        else
            assert(not ctx.callbacks[event] and not ctx.combat[event], event .. " still bound without a friends counter")
        end
    end
end
ctx:CheckFriendEvents(true)
for _, event in ipairs({ "UPDATE_CHAT_WINDOWS", "UPDATE_FLOATING_CHAT_WINDOWS", "ADDON_LOADED" }) do
    assert(ctx.callbacks[event] and ctx.combat[event] == nil, event .. " runs in combat")
end
-- Regression: the dock texture must join the body and border exactly. The
-- dock itself is offset above ChatFrame1, so matching its own bounds leaves
-- the short right corner and the gap seen in the live client.
local function AssertJoinedDockShell()
    local shell = module.visuals[ChatFrame1]
    local strip = module.dockStrip
    local bodyLeft, bodyRight = shell.panel.points[1], shell.panel.points[2]
    local edgeLeft, edgeRight = shell.edges[1].points[1], shell.edges[1].points[2]
    local stripLeft, stripRight = strip.points[1], strip.points[2]
    assert(strip and strip.owner == GENERAL_CHAT_DOCK and strip:IsVisible()
        and strip.color[4] > 0,
        "Suite dock background disappears when the primary chat frame is hidden")
    assert(stripLeft[1] == "TOPLEFT" and stripLeft[2] == ChatFrame1 and stripLeft[3] == "TOPLEFT"
        and stripRight[1] == "BOTTOMRIGHT" and stripRight[2] == ChatFrame1
        and stripRight[3] == "TOPRIGHT" and stripLeft[4] == bodyLeft[4]
        and stripLeft[4] == edgeLeft[4] and stripRight[4] == bodyRight[4]
        and stripRight[4] == edgeRight[4] and stripLeft[5] == edgeLeft[5]
        and stripRight[5] == bodyLeft[5],
        "Suite tab strip leaves a gap or short corner beside the chat body")
end
assert(ChatFrame1.font[3] == "SLUG" and ChatFrame1.shadowColor[4] == 0,
    "default chat messages did not use Slug")
assert(ChatFrame1.font[1] == globalFont, "default chat font did not inherit MSUF Fonts")
assert(ChatFrame1Tab.Text.font[1] == globalFont and ChatFrame1Tab.Text.font[2] == 12,
    "native chat tab title did not inherit MSUF font and Blizzard's size")
assert(ctx.callbacks.UPDATE_CHAT_WINDOWS and ctx.callbacks.UPDATE_FLOATING_CHAT_WINDOWS
    and chatState.owners[module] and chatState.owners[module].windows and chatState.owners[module].layout,
    "chat does not follow Suite.ChatState's window and layout reports")
assert(not ctx.callbacks.CHAT_MSG_SAY and not ctx.callbacks.CHAT_MSG_CHANNEL)
assert(ChatFrame1.font[2] == 15)
assert(module.visuals[ChatFrame1].panel.shown and module.visuals[ChatFrame1].tabLine.shown)
assert(module.visuals[ChatFrame1].panel.owner == ChatFrame1
    and module.visuals[ChatFrame1].panel.points[1][5] == 0,
    "Suite chat body did not stay on the chat frame below its tabs")
AssertJoinedDockShell()
-- Blizzard's tab alphas feed UIFrameFade and its shared FADEFRAMES list
-- (FloatingChatFrame.lua; Forever keeps them in ChatFrameUtil side tables):
-- the Suite never writes them. The tab's regions ignore the tab frame's
-- alpha and hold the readable one, so no fade needs a Suite hook or poll.
-- Forever's FCFTab_UpdateAlpha gives the selected tab 1 and 0.4.
foreverTabAlphas[ChatFrame1Tab] = { 1, 0.4 }
assert(Readable(ChatFrame1Tab) >= 0.8, "ordinary chat tabs were left unreadably dim")
assert(ChromeFade(ChatFrame1, false, "forever") == 1 and ChromeFade(ChatFrame1, true, "forever") == 1,
    "Forever's chrome fade (ChatFrameUtil side-table alphas) left the tab unreadably dim")
assert(ChromeFade(ChatFrame1, false) == 1 and ChromeFade(ChatFrame1, true) == 1
    and ChatFrame1Tab.noMouseAlpha == 0.4 and ChatFrame1Tab.mouseOverAlpha == 1 and next(ctx.fields) == nil,
    "Blizzard's chrome fade left the tab unreadably dim or its fade fields were written")
assert(not chatState.owners[module].hover, "default chat asked for hover reads")
assert(not module.visuals[ChatFrame1].input.shown, "inactive input resurfaced after layout")
assert(module.visuals[ChatFrame1].sidebar.shown
    and module.visuals[ChatFrame1].headerRule.shown)
local sidebar = module.visuals[ChatFrame1]
assert(sidebar.sidebarFrame.shown and #sidebar.buttons == 7 and not sidebar.buttons[6].button.shown and not sidebar.buttons[7].button.shown, "MSUF sidebar did not replace the native buttons")
assert(sidebar.sidebarFrame.strata == "MEDIUM", "sidebar icons render behind native chat")
if S.OwnedElementLevel(30, 0) then
    local level = sidebar.sidebarFrame:GetFrameLevel()
    module.config.sidebarLayer = 30
    private.Chat.ApplySidebar(module, sidebar, ChatFrame1)
    assert(sidebar.sidebarFrame:GetFrameLevel() == S.OwnedElementLevel(30, 0), "sidebar ignored layer 30")
    module.config.sidebarLayer = -1
    private.Chat.ApplySidebar(module, sidebar, ChatFrame1)
    assert(sidebar.sidebarFrame:GetFrameLevel() == level, "Auto did not restore the chat-relative order")
end
assert(sidebar.sidebar.owner == sidebar.sidebarFrame and sidebar.sidebar.allPoints == sidebar.sidebarFrame,
    "sidebar background disappears when General is not the active tab")
assert(private.Chat.HeaderTop(module.config, ChatFrame1) == 24,
    "default chat header height changed")
assert(not ChatFrame1.Background.shown and not ChatFrame1TopLeftTexture.shown,
    "Blizzard frame chrome covers the MSUF panel")
assert(not ChatFrame1ButtonFrameBackground.shown,
    "Blizzard button frame covers the MSUF icons")
assert(ChatFrame1Tab.Left.alpha == 0 and ChatFrame1Tab.Text.alpha == 1
    and sidebar.tabLabel == ChatFrame1Tab.Text and sidebar.tabLabel.value == "General"
    and sidebar.tabLabel.color[4] == 1 and sidebar.tabLine.owner == ChatFrame1Tab
    and not sidebar.tabOverlay,
    "Suite must style the native tab title without drawing a duplicate")
assert(ChatFrame1EditBox.Left.alpha == 0, "native input art covers the MSUF input")
assert(sidebar.input.allPoints == ChatFrame1EditBox and ChatFrame1EditBox.points[1][2] == ChatFrame1
    and ChatFrame1EditBox:GetWidth() == ChatFrame1:GetWidth() + 2 * module.config.padding
    and sidebar.inputEdges[1].points[1][2] == sidebar.input,
    "input backdrop and border do not align with the chat panel width")
-- Another addon may give the tab a longer title and repaint Blizzard's native
-- color. Suite must keep that one FontString and recolor it after Blizzard.
ChatFrame1Tab.Text:SetText("General Chat")
ChatFrame1Tab.Text:SetTextColor(0.1, 0.2, 0.3, 1)
lockdown = true
tabColorsHook(ChatFrame1Tab, true)
lockdown = false
local activeR, activeG, activeB = S.RGB(module.config.tabActiveColor)
assert(sidebar.tabLabel == ChatFrame1Tab.Text and sidebar.tabLabel:GetText() == "General Chat"
    and not sidebar.tabOverlay and math.abs(sidebar.tabLabel.color[1] - activeR) < 0.001
    and math.abs(sidebar.tabLabel.color[2] - activeG) < 0.001
    and math.abs(sidebar.tabLabel.color[3] - activeB) < 0.001,
    "a renamed tab gained duplicate text or lost its configured color")
ChatFrame1Tab.Text:SetText("General")
module.config.messageSpacing = 6
module:Refresh()
assert(ChatFrame1:GetSpacing() == 6, "chat spacing was not applied to the native window")
module.config.messageSpacing = 0
module:Refresh()
assert(ChatFrame1:GetSpacing() == 2, "chat spacing did not restore the native value")
module.config.tabFontSize = 18
module:Refresh()
assert(ChatFrame1Tab.Text.font[1] == globalFont and ChatFrame1Tab.Text.font[2] == 18
    and sidebar.tabLabel == ChatFrame1Tab.Text and sidebar.tabLabel:GetText() == "General",
    "tab size changed ownership or replaced Blizzard's native title")
module.config.tabOutline, module.config.tabRendering, module.config.tabShadow = 3, 2, 2
module.config.tabShadowOpacity, module.config.tabShadowDistance = 60, 2
module:Refresh()
assert(ChatFrame1Tab.Text.font[3] == "THICKOUTLINE,MONOCHROME" and ChatFrame1Tab.Text.shadowColor[4] == .6
    and ChatFrame1Tab.Text.shadowOffset[1] == 2, "tab shadow did not follow its own rendering")
module.config.tabOutline, module.config.tabRendering, module.config.tabShadow = 1, 1, 1
module.config.tabFontSize = 0
module:Refresh()
assert(ChatFrame1Tab.Text.font[2] == 12, "tab size 0 did not follow Blizzard's tab size")
module.config.tabFont = "TestFont"
module:Refresh()
assert(ChatFrame1Tab.Text.font[1] == "Test.ttf" and ChatFrame1.font[1] == globalFont,
    "tab font choice changed message text or failed to style the native title")
module.config.tabFont = "__BLIZZARD_CHAT_FONT__"
module:Refresh()
assert(ChatFrame1Tab.Text.font[1] == "Fonts/FRIZQT__.TTF",
    "the Blizzard tab font choice did not restore its original face")
module.config.tabFont = ""
module:Refresh()
-- Numeric zero is truthy in Lua: the newly added border setting must not
-- activate separate 32px tab boxes over the original continuous dock strip.
assert(not sidebar.tabFill and not sidebar.tabEdges,
    "default chat styling gained individual tab boxes")
module.config.tabIndividualPanels = true
module.config.tabBorderSize = 1
module:Refresh()
assert(sidebar.tabFill.shown and sidebar.tabFill.height == 24
    and sidebar.tabFill.points[1][1] == "BOTTOMLEFT"
    and sidebar.tabFill.points[1][2] == ChatFrame1Tab
    and sidebar.tabFill.points[1][5] == -3
    and sidebar.tabEdges[1].points[1][2] == sidebar.tabFill,
    "opt-in tab panels escaped the Suite header row")
tabColorsHook(ChatFrame1Tab, false)
assert(sidebar.tabFill.color[4] == 0.5, "inactive tab opacity was lost")
tabColorsHook(ChatFrame1Tab, true)
assert(sidebar.tabFill.color[4] == 0.8, "active tab opacity was lost")
module.config.tabPanel = false
module:Refresh()
assert(not sidebar.tabFill.shown, "disabled tab strip kept its individual panel")
for _, edge in ipairs(sidebar.tabEdges) do assert(not edge.shown, "disabled tab strip kept its tab border") end
module.config.hideTabArt = true
module.config.tabClassColor = true
UnitClass = function() return "Evoker", "EVOKER" end
S.ClassRGB = function(class) assert(class == "EVOKER"); return .2, .58, .5 end
module:Refresh()
tabColorsHook(ChatFrame1Tab, true)
assert(ChatFrame1Tab.Left.alpha == 0 and ChatFrame1Tab.ActiveLeft.alpha == 0
    and not sidebar.tabFill.shown and sidebar.tabLabel.color[1] == .2,
    "floating chat tabs retained native boxes or lost class color")
do
    local c = module.config
    local old = c.panelAlpha
    c.panelAlpha, c.headerOpacity, c.headerColor, c.headerGradient = 0, 80, "001122", 30
    c.headerTint, c.headerDirection, c.headerLine, c.headerAccentColor = "aa0000", 5, 4, "00aa00"
    module:Refresh()
    local strip = assert(module.activeStrip, "missing independent chat heading")
    assert(strip.fill.surfaceEdges[1].shown and strip.fill.surfaceEdges[4].shown and strip.fill.line.shown)
    assert(not module.dockStrip.shown and not module.visuals[ChatFrame1].panel.shown)
    c.headerOpacity, c.headerBorderSize, c.headerBorderColor = 0, 2, "0000ff"
    module:Refresh()
    assert(strip.shown and strip.fill.line.shown and strip.fill.surfaceBorder[1].shown and not strip.fill.surfaceEdges[1].shown)
    local preview = {}
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Chat/ChatPreviewMotion.lua"))("MSUF_Suite_Options", preview)
    local sample = { parts = { activeStrip = strip, tabs = {}, messageLines = {} } }
    preview.ChatPreviewMotion.Wake(sample, false, { minimalChrome = true })
    assert(strip:GetAlpha() == 0, "an idle minimal chat sample kept the custom strip")
    preview.ChatPreviewMotion.Wake(sample, true, { minimalChrome = true })
    assert(strip:GetAlpha() == 1, "the preview failed to reveal the styled header")
    c.headerBorderSize = 0
    c.panelAlpha, c.headerOpacity, c.headerGradient, c.headerLine = old, 0, 0, 1
    module:Refresh()
    assert(not strip.shown and not module.activeStrip)
end
local savedPanelAlpha, savedMinimalChrome = module.config.panelAlpha, module.config.minimalChrome
module.config.panelAlpha, module.config.minimalChrome = 0, false
module:Refresh()
assert(ChatFrame1Tab.Left.alpha == 0 and ChatFrame1Tab.ActiveLeft.alpha == 0,
    "explicit native tab art hiding depended on panel opacity")
module.config.hideTabArt = false
module:Refresh()
local nativeBody, nativeInput = ChatFrame1.Background.shown, ChatFrame1EditBox.Left.alpha
assert(nativeBody, "transparent chat did not restore its native message background")
module.config.hideTabArt = true
module:Refresh()
assert(ChatFrame1.Background.shown == nativeBody and ChatFrame1EditBox.Left.alpha == nativeInput,
    "hiding tab art also claimed the message or input background")
module.config.panelAlpha, module.config.minimalChrome = savedPanelAlpha, savedMinimalChrome
assert(private.Chat.HeaderTop(module.config, ChatFrame1) == 0
    and sidebar.panel.points[1][5] == 0 and sidebar.edges[1].points[1][5] == 0,
    "floating native tab titles overlap the chat backdrop or top border")
local previousTabFont = module.config.tabFontSize
module.config.tabFontSize = 20
module:Refresh()
-- Native PTR/Forever dock Y=3, tab H=32, title center Y=-6.
local titleBottom = 3 + ChatFrame1Tab:GetHeight() / 2 - 6 - ChatFrame1Tab.Text.font[2] / 2
assert(titleBottom > sidebar.panel.points[1][5] + module.config.borderSize,
    "20px native chat title intersects the floating body border")
module.config.tabFontSize = previousTabFont
module.config.hideTabArt, module.config.tabClassColor = false, false
module.config.tabPanel = true
module.config.tabIndividualPanels = false
module.config.tabBorderSize = 0
module:Refresh()
assert(not sidebar.tabFill.shown, "turning individual tab panels off left a box")
for _, edge in ipairs(sidebar.tabEdges) do assert(not edge.shown, "turning individual panels off left a border") end
local textureCount = #textures
module.config.accentAlpha = 0
module:Refresh()
assert(not sidebar.tabLine.shown and not sidebar.headerRule.shown,
    "zero accent opacity left the chat accent visible")
module.config.accentAlpha = 35
module:Refresh()
assert(sidebar.tabLine.shown and sidebar.headerRule.shown
    and math.abs(sidebar.tabLine.color[4] - 0.35) < 0.001
    and math.abs(sidebar.headerRule.color[4] - 0.35) < 0.001
    and sidebar.headerRule.height == 2
    and #textures == textureCount,
    "accent opacity did not update the underline and full-width rule in place")
module.config.accentAlpha = 88
module:Refresh()
assert(sidebar.buttons[1].glyph.path == "Interface\\AddOns\\MSUF_Suite_Chat\\Media\\MSUFChatGlyphs.png",
    "MSUF glyph texture was replaced by a solid color")
UnitClass = function() return "Mage", "MAGE" end
S.ClassRGB = function(token)
    assert(token == "MAGE")
    return 0.2, 0.4, 0.8
end
module.config.sidebarClassColor = true
module:Refresh()
assert(math.abs(sidebar.buttons[1].glyph.color[1] - 0.2) < 0.01
    and math.abs(sidebar.friendCount.color[3] - 0.8) < 0.01,
    "sidebar icon and friend count did not use the player class color")
module.config.sidebarClassColor = false
module:Refresh()
assert(not sidebar.copyButton, "copy UI must be absent by default")
ChatFrame1.messages = {
    -- 12.x item links carry the named quality token |cnIQ<quality>:.
    "|cffaaaaaa[15:37]|r You receive loot: |cnIQ4:|Hitem:246771::::::::80:::::|h[Radiant Item]|h|r.",
    "|cffaaaaaa[15:38]|r First message",
    "secret",
    "|cff00ff00[15:39]|r |Hplayer:Mapko|h[Mapko]|h: Good point!",
}
module.config.copyMessages = true
module:Refresh()
assert(sidebar.copyButton and sidebar.copyButton.shown, "opt-in Copy button is missing")
local copyX, copyY = sidebar.copyButton.points[1][4], sidebar.copyButton.points[1][5]
module.config.copyButtonX, module.config.copyButtonY = 18, -12
module:Refresh()
assert(sidebar.copyButton.points[1][4] == copyX + 18
    and sidebar.copyButton.points[1][5] == copyY - 12,
    "Copy button X/Y settings did not move the button")
GameTooltip.forbidden = true
private.Chat.ShowTooltip(sidebar.copyButton, "blocked")
assert(GameTooltip.owner ~= sidebar.copyButton and GameTooltip.text ~= "blocked", "a forbidden chat tooltip was populated")
GameTooltip.forbidden = nil
sidebar.copyButton.scripts.OnEnter(sidebar.copyButton)
assert(GameTooltip.owner == sidebar.copyButton and GameTooltip.text == "Copy a recent chat message"
    and GameTooltip.shown, "the Copy button did not explain itself")
sidebar.buttons[2].button.scripts.OnLeave(sidebar.buttons[2].button)
assert(GameTooltip.shown, "leaving another button hid the Copy button's tooltip")
sidebar.copyButton.scripts.OnHide(sidebar.copyButton)
assert(not GameTooltip.shown, "hidden Copy button kept its tooltip")
sidebar.copyButton.scripts.OnEnter(sidebar.copyButton)
sidebar.copyButton.scripts.OnLeave(sidebar.copyButton)
assert(not GameTooltip.shown, "leaving the Copy button kept its tooltip")
sidebar.copyButton:Click("LeftButton")
assert(module.copyDialog and module.copyDialog.shown and module.copyDialog.rows[1].message == "[15:39] [Mapko]: Good point!"
    and module.copyDialog.rows[2].message == "[15:38] First message"
    and module.copyDialog.rows[3].message == "[15:37] You receive loot: [Radiant Item]."
    and not module.copyDialog.rows[4].shown, "copy chooser did not show recent public chat lines as plain text")
local copyDialog = module.copyDialog
local search = copyDialog.search
local function Search(query)
    search:SetText(query)
    search.scripts.OnTextChanged(search)
end
Search("RADIANT ITEM")
assert(copyDialog.rows[1].message == "[15:37] You receive loot: [Radiant Item]."
    and not copyDialog.rows[2].shown, "copy search did not match a readable item label")
copyDialog.copyAll:Click("LeftButton")
assert(copyDialog.allView.EditBox.text == table.concat({
    "[15:37] You receive loot: [Radiant Item].", "[15:38] First message", "[15:39] [Mapko]: Good point!",
}, "\n"), "copy all did not preserve chronological readable text while searching")
copyDialog.copyAll:Click("LeftButton")
assert(copyDialog.rows[1].shown and not copyDialog.rows[2].shown and copyDialog.search.shown,
    "returning from Copy all did not restore the search results")
Search("%w")
assert(not copyDialog.rows[1].shown, "copy search treated plain text as a Lua pattern")
Search("")
assert(copyDialog.movable and copyDialog.dragHandle.dragButton == "LeftButton"
    and copyDialog.dragHandle.scripts.OnDragStart and copyDialog.dragHandle.scripts.OnDragStop,
    "copy chooser title is not draggable")
copyDialog.dragHandle.scripts.OnDragStart(copyDialog.dragHandle)
assert(copyDialog.moving, "dragging the title did not move the chooser")
copyDialog.dragHandle.scripts.OnDragStop(copyDialog.dragHandle)
assert(not copyDialog.moving and copyDialog.shown, "releasing the title did not stop moving")
module.copyDialog.rows[1]:Click("LeftButton")
assert(module.copyDialog.edit.text == "[15:39] [Mapko]: Good point!"
    and module.copyDialog.edit.focused and module.copyDialog.edit.highlighted,
    "choosing a line did not prepare its text for Ctrl+C")
module.config.copyMessages = false
module:Refresh()
assert(not sidebar.copyButton.shown and not module.copyDialog.shown,
    "turning off Copy left the button or chooser visible")
assert(module.copyDialog.rows[1].message == nil and module.copyDialog.edit.text == "",
    "turning off Copy retained the selected chat text")
assert(QuickJoinToastButton.alpha == 0 and not QuickJoinToastButton.mouse)
assert(ChatFrameToggleVoiceMuteButton.alpha == 0 and not ChatFrameToggleVoiceMuteButton.mouse)
assert(sidebar.friendCount.value == "5", "friend count did not use the live Blizzard data")
-- S18-K4: a panel icon clicked without its secure delegate (the pointer
-- rested on it since before combat ended) never clicks Blizzard's button
-- from the Suite's code: the click attaches the delegate, and the delegate's
-- click opens the panel from secure code.
for index, native in ipairs({ QuickJoinToastButton, ChatFrameChannelButton, TextToSpeechButton }) do
    local icon = sidebar.buttons[index].button
    icon:Click("LeftButton")
    local attached = module.panelDelegate
    assert(not native.clicks and attached and attached.shown and attached.owner == icon
        and attached:GetAttribute("clickbutton") == native,
        "a panel icon clicked without its delegate clicked Blizzard's button from the Suite's code")
    SecureClick(attached, "LeftButton")
    assert(native.clicks == 1 and panelOpens[#panelOpens].button == native and panelOpens[#panelOpens].secure,
        "the attached delegate did not open the panel from secure code")
end
module.panelDelegate.scripts.OnLeave(module.panelDelegate)
sidebar.buttons[5].button:Click("LeftButton")
assert(ChatFrame1.scrolled == 1, "sidebar controls did not retain their actions")
-- The chat menu icon opens Blizzard's chat menu and a second click closes it;
-- Shift (the icon's drag) and other mouse buttons leave it alone, as on
-- Blizzard's own button.
local menuIcon = sidebar.buttons[4].button
NS.Client.isForever = true
menuIcon.scripts.OnEnter(menuIcon)
HardwareClick(menuIcon, "LeftButton")
assert(ChatFrameMenuButton:IsMenuOpen() and ChatFrameMenuButton.menuOpens == 1,
    "the sidebar's chat menu icon did not open Blizzard's chat menu")
HardwareClick(menuIcon, "LeftButton")
assert(not ChatFrameMenuButton:IsMenuOpen() and ChatFrameMenuButton.menuOpens == 1,
    "a second click on the chat menu icon did not close the menu")
shiftDown = true
ctx.callbacks.MODIFIER_STATE_CHANGED(module, "MODIFIER_STATE_CHANGED")
HardwareClick(menuIcon, "LeftButton")
local guard = menuIcon.menuGuard
assert(guard.shown and guard.dragButton == "LeftButton", "Shift did not reserve the menu icon for dragging")
guard.scripts.OnDragStart(guard)
assert(menuIcon.moving and not ChatFrameMenuButton.moving)
shiftDown = false
ctx.callbacks.MODIFIER_STATE_CHANGED(module, "MODIFIER_STATE_CHANGED")
assert(guard.shown, "releasing Shift interrupted a menu drag")
do
    local commit = S.CommitEditPosition
    menuIcon.GetCenter = function() return 23, 24 end
    sidebar.sidebarFrame.GetCenter = function() return 3, 5 end
    S.CommitEditPosition = function(_, offsets)
        assert(offsets.sidebarButton4Moved and offsets.sidebarButton4X == 20 and offsets.sidebarButton4Y == 19)
        menuIcon.saved = true
    end
    guard.scripts.OnDragStop(guard)
    S.CommitEditPosition = commit
end
assert(menuIcon.saved and not menuIcon.moving and not guard.shown)
HardwareClick(menuIcon, "RightButton")
assert(not ChatFrameMenuButton:IsMenuOpen() and ChatFrameMenuButton.menuOpens == 1,
    "a Shift press or another mouse button opened the chat menu")
-- Another docked tab hides ChatFrame1 and its menu button: Blizzard would
-- close the menu at once, so the icon does not open it.
ChatFrame1:Hide()
menuIcon.scripts.OnLeave(menuIcon)
menuIcon.scripts.OnEnter(menuIcon)
HardwareClick(menuIcon, "LeftButton")
ChatFrame1:Show()
menuIcon.scripts.OnLeave(menuIcon)
menuIcon.scripts.OnEnter(menuIcon)
assert(not guard.shown)
assert(not ChatFrameMenuButton:IsMenuOpen() and ChatFrameMenuButton.menuOpens == 1,
    "the chat menu opened for a hidden Blizzard menu button")
-- A mode transition under the pointer must keep the Gamepad UI guard in combat.
InputUtil = { IsGamepadUIEnabled = function() return true end }
lockdown = true
ctx.callbacks.INPUT_DEVICE_INTERFACE_TRANSITION(module, "INPUT_DEVICE_INTERFACE_TRANSITION")
HardwareClick(menuIcon, "LeftButton")
lockdown = false
menuIcon.scripts.OnLeave(menuIcon)
assert(not ctx.callbacks.MODIFIER_STATE_CHANGED and not ctx.callbacks.INPUT_DEVICE_INTERFACE_TRANSITION
    and not ctx.callbacks.GAME_PAD_ACTIVE_CHANGED)
NS.Client.isForever = false
-- Gamepad UI hides the micro menu, but its character button still accepts secure clicks.
do
    MSUFSuite = { Suite = S, Safety = NS.Safety, IsCombatLocked = NS.IsCombatLocked }
    dofile(root .. "/MSUF_Suite_Modules/MicroMenu.lua")
    MSUFSuite = nil
    CharacterMicroButton = Frame("CharacterMicroButton")
    function CharacterMicroButton:IsVisible() return false end
    function CharacterMicroButton:IsEnabled() return not self.disabled end
    CharacterMicroButton:SetScript("OnClick", PanelOnClick)
    S.ReadInfoSource = function() return .75 end
    module.config.sidebarGear = true
    module:Refresh()
    local gear, cover = sidebar.buttons[7].button, module.panelDelegate
    assert(gear.shown)
    gear.scripts.OnEnter(gear)
    assert(cover.shown and cover.owner == gear and cover:GetAttribute("clickbutton") == CharacterMicroButton,
        "Durability did not offer a secure character click under the Gamepad UI")
    SecureClick(cover, "LeftButton")
    assert(CharacterMicroButton.clicks == 1 and panelOpens[#panelOpens].secure)
    cover.scripts.OnLeave(cover)
    gear:Click("LeftButton")
    assert(cover.shown and cover.owner == gear and CharacterMicroButton.clicks == 1)
    gear.scripts.OnHide(gear)
    assert(not cover.shown and not cover.owner, "a hidden Durability icon kept its secure click target")
    CharacterMicroButton.disabled = true
    gear.scripts.OnEnter(gear)
    assert(not cover.shown, "Durability targeted a disabled character button")
    CharacterMicroButton.disabled = false
    inCombat = true
    gear.scripts.OnEnter(gear)
    gear:Click("LeftButton")
    assert(not cover.shown and CharacterMicroButton.clicks == 1 and printed[#printed] == NS.RestrictedNotice())
    inCombat, InputUtil = false, nil
    local toggled, toggle = nil, S.TogglePanel
    S.TogglePanel = function(panel) toggled = panel end
    gear.scripts.OnEnter(gear)
    gear:Click("LeftButton")
    assert(not cover.shown and toggled == "character", "Durability lost its mouse opener")
    gear.scripts.OnLeave(gear)
    S.TogglePanel, S.ReadInfoSource, module.config.sidebarGear = toggle, nil, false
    module:Refresh()
end
assert(not ChatFrameMenuButton:IsMenuOpen() and ChatFrameMenuButton.menuOpens == 1,
    "the chat menu icon opened Blizzard's menu under the Gamepad UI")
-- Hovering a sidebar button lights its glyph in the accent color and names it.
local channels = sidebar.buttons[2]
channels.button.scripts.OnEnter(channels.button)
assert(GameTooltip.owner == channels.button and GameTooltip.text == "Channels and voice" and GameTooltip.shown
    and channels.glyph.color[4] == 1 and channels.highlight.color[4] == 0.2,
    "sidebar hover did not show the button's tooltip and highlight")
channels.button.scripts.OnLeave(channels.button)
assert(not GameTooltip.shown and channels.glyph.color[4] == 0.94 and channels.highlight.color[4] == 0,
    "leaving a sidebar button kept its tooltip or highlight")
-- The panel icons (Friends, Channels, Text to speech) open Blizzard panels
-- through ShowUIPanel. Out of combat the icon under the pointer borrows one
-- secure delegate that clicks Blizzard's button from secure code; it keeps
-- the icon's hover look and tooltip and passes Shift-drags on.
panelOpens = {}
local friendsIcon = sidebar.buttons[1].button
friendsIcon.scripts.OnEnter(friendsIcon)
local delegate = module.panelDelegate
assert(delegate and delegate.template == "SecureActionButtonTemplate" and delegate.shown
    and delegate.owner == friendsIcon and delegate:GetAttribute("clickbutton") == QuickJoinToastButton
    and delegate:GetAttribute("useOnKeyDown") == false and delegate.parent == UIParent
    and delegate.level > friendsIcon:GetFrameLevel() and delegate.points[1][2] == friendsIcon,
    "hovering the Friends icon out of combat did not borrow the secure delegate")
assert(stateDrivers[delegate] and stateDrivers[delegate].values == "[combat] hide",
    "the secure delegate has no combat state driver")
assert(ctx.callbacks.PLAYER_REGEN_DISABLED and ctx.combat.PLAYER_REGEN_DISABLED == true,
    "the secure delegate is not let go at the start of combat")
delegate.mouseOver = true
friendsIcon.scripts.OnLeave(friendsIcon)
assert(friendsIcon.hovered and GameTooltip.shown and GameTooltip.owner == friendsIcon,
    "moving onto the secure delegate dropped the icon's hover look or tooltip")
local opens = #panelOpens
SecureClick(delegate, "LeftButton")
assert(#panelOpens == opens + 1 and panelOpens[#panelOpens].button == QuickJoinToastButton
    and panelOpens[#panelOpens].secure, "the Friends icon did not open Blizzard's panel from secure code")
shiftDown = true
delegate.scripts.OnDragStart(delegate)
assert(friendsIcon.moving and friendsIcon.dragging, "a Shift-drag on the delegate did not move the icon")
local saved = {}
S.CommitEditPosition = function(_, values)
    if lockdown then return false end
    for key, value in pairs(values) do saved[key] = value end
end
S.SetMany = function(...)
    if inCombat then return false end
    return S.CommitEditPosition(...)
end
friendsIcon.GetCenter = function() return 10, 20 end
sidebar.sidebarFrame.GetCenter = function() return 4, 6 end
inCombat = true
delegate.scripts.OnDragStop(delegate)
inCombat = false
shiftDown = false
assert(not friendsIcon.moving and saved.sidebarButton1X == 6 and saved.sidebarButton1Y == 14,
    "a Shift-drag through the delegate did not save the icon's place")
delegate.mouseOver = false
delegate.scripts.OnLeave(delegate)
assert(not delegate.shown and #delegate.points == 0 and not delegate.owner and not ctx.callbacks.PLAYER_REGEN_DISABLED
    and not friendsIcon.hovered and not GameTooltip.shown,
    "leaving the delegate did not let it go and end the icon's hover")
do
    local resumes, cancels = {}, 0
    NS.CombatGate = {
        RunOrDefer = function(key, callback) resumes[key] = callback end,
        Cancel = function(key) resumes[key], cancels = nil, cancels + 1 end,
    }
    private.Chat.ReleasePanelDelegate()
    assert(cancels == 0, "an idle delegate cancelled a combat job")
    friendsIcon.scripts.OnEnter(friendsIcon)
    inCombat = true
    ctx.callbacks.PLAYER_REGEN_DISABLED(module, "PLAYER_REGEN_DISABLED")
    ctx.callbacks.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
    assert(resumes["chat:sidebar-delegate"] and not delegate.owner, "the combat flag did not hold the delegate")
    private.Chat.ReleasePanelDelegate()
    assert(not next(resumes) and cancels == 1, "release left the sidebar combat job pending")
    inCombat = false
    friendsIcon.scripts.OnLeave(friendsIcon)
end
-- PLAYER_REGEN_DISABLED comes before the lockdown: the delegate lets go of
-- the sidebar then, and a panel icon clicked in combat refuses with the
-- restricted notice instead of calling ShowUIPanel from tainted code.
local channelsIcon = sidebar.buttons[2].button
channelsIcon.scripts.OnEnter(channelsIcon)
assert(delegate.shown and delegate.owner == channelsIcon
    and delegate:GetAttribute("clickbutton") == ChatFrameChannelButton, "the delegate did not move to Channels")
inCombat = true
ctx.callbacks.PLAYER_REGEN_DISABLED(module, "PLAYER_REGEN_DISABLED")
assert(not delegate.shown and #delegate.points == 0 and not delegate.owner,
    "the start of combat left the secure delegate on the sidebar")
lockdown = true
channelsIcon.scripts.OnEnter(channelsIcon)
assert(not delegate.shown and not delegate.owner, "the secure delegate was attached in combat")
local nativeClicks, printedCount = ChatFrameChannelButton.clicks, #printed
for _, index in ipairs({ 1, 2, 3 }) do
    local icon = sidebar.buttons[index].button
    icon.scripts.OnClick(icon, "LeftButton")
end
assert(ChatFrameChannelButton.clicks == nativeClicks and #panelOpens == opens + 1
    and #printed == printedCount + 3 and printed[#printed] == NS.RestrictedNotice(),
    "a panel icon clicked in combat called Blizzard's panel from tainted code")
channelsIcon.scripts.OnLeave(channelsIcon)
inCombat, lockdown = false, false
-- KS-3: a plain icon (no delegate) dragged across the combat start keeps
-- its new place: PLAYER_REGEN_DISABLED, before the lockdown, ends the drag
-- and saves it; the release in combat changes nothing.
local scrollIcon = sidebar.buttons[5].button
shiftDown = true
scrollIcon.scripts.OnDragStart(scrollIcon)
shiftDown = false
assert(scrollIcon.moving and ctx.callbacks.PLAYER_REGEN_DISABLED, "a plain icon drag does not watch the combat start")
scrollIcon.GetCenter = function() return 30, 40 end
inCombat = true
ctx.callbacks.PLAYER_REGEN_DISABLED(module, "PLAYER_REGEN_DISABLED")
lockdown = true
scrollIcon.scripts.OnDragStop(scrollIcon)
assert(not scrollIcon.moving and saved.sidebarButton5X == 26 and saved.sidebarButton5Y == 34
    and saved.sidebarButton5Moved == true, "a plain icon dragged across the combat start lost its new place")
inCombat, lockdown = false, false
-- The icon still under the pointer gets its delegate back after combat.
channelsIcon.scripts.OnEnter(channelsIcon)
inCombat = true
ctx.callbacks.PLAYER_REGEN_DISABLED(module, "PLAYER_REGEN_DISABLED")
assert(not delegate.owner, "combat kept the delegate on the sidebar")
inCombat = false
channelsIcon.mouseOver = true
ctx.callbacks.PLAYER_REGEN_ENABLED(module, "PLAYER_REGEN_ENABLED")
assert(delegate.shown and delegate.owner == channelsIcon, "the hovered icon did not get its delegate back after combat")
channelsIcon.mouseOver = false
delegate.mouseOver = false
delegate.scripts.OnLeave(delegate)
-- Friend events update the count in combat too; it caps at 99+ and keeps
-- the last public value when Blizzard's counts are unreadable.
BNGetNumFriends = function() return 90, 60 end
C_FriendList.GetNumOnlineFriends = function() return 40 end
ctx.callbacks.BN_FRIEND_ACCOUNT_ONLINE(module, "BN_FRIEND_ACCOUNT_ONLINE")
assert(sidebar.friendCount.value == "99+", "friend count did not cap at 99+")
BNGetNumFriends = function() return 5, "secret" end
ctx.callbacks.FRIENDLIST_UPDATE(module, "FRIENDLIST_UPDATE")
assert(sidebar.friendCount.value == "99+", "an unreadable friend count replaced the last public count")
BNGetNumFriends = function() return 5, 3 end
C_FriendList.GetNumOnlineFriends = function() return 2 end
ctx.callbacks.FRIENDLIST_UPDATE(module, "FRIENDLIST_UPDATE")
assert(sidebar.friendCount.value == "5", "friend count did not follow Blizzard's counts again")
assert(module.visuals[ChatFrame1].panel.color[1] < 0.1
    and module.visuals[ChatFrame1].panel.color[2] < 0.1
    and module.visuals[ChatFrame1].panel.color[3] < 0.2,
    "chat panel must use the dark preset color")
local edges = module.visuals[ChatFrame1].edges
assert(edges[1].height == 1 and edges[2].height == 1
    and edges[3].width == 1 and edges[4].width == 1,
    "border must be four narrow lines, not full-window overlays")
assert(edges[1].points[2][1] == "TOPRIGHT" and edges[2].points[2][1] == "BOTTOMRIGHT",
    "horizontal borders were anchored to the opposite corner")
local count = #textures
module:Refresh()
assert(#textures == count, "refresh created another visual layer")
-- Automatic height follows the native edit box and leaves its size alone.
ChatFrame1EditBox:SetHeight(60)
module:Refresh()
assert(sidebar.input.allPoints == ChatFrame1EditBox and ChatFrame1EditBox:GetHeight() == 60,
    "the input backdrop did not follow the native edit box")
ChatFrame1EditBox.height = nil
module:Refresh()
do
    local native, friends = QuickJoinToastButton, BNGetNumFriends
    QuickJoinToastButton = nil
    BNGetNumFriends = function() return 5, 4 end
    module:Refresh()
    assert(sidebar.sidebarFrame.shown and not sidebar.buttons[1].button:IsShown(), "missing Quick Join kept its sidebar button")
    ctx:CheckFriendEvents(false)
    assert(sidebar.friendCount.value == "5", "a hidden sidebar button received the new count")
    QuickJoinToastButton = native
    ctx.callbacks.ADDON_LOADED(module, "ADDON_LOADED", "Blizzard_QuickJoin")
    ctx:CheckFriendEvents(true)
    assert(sidebar.buttons[1].button:IsShown() and sidebar.friendCount.value == "6", "late Quick Join did not seed the sidebar")
    BNGetNumFriends = friends
    ctx.callbacks.FRIENDLIST_UPDATE(module, "FRIENDLIST_UPDATE")
end
module.config.sidebarPanel = false
module:Refresh()
ctx:CheckFriendEvents(false)
assert(not sidebar.sidebarFrame.shown and QuickJoinToastButton.alpha == 1 and QuickJoinToastButton.mouse,
    "turning off the sidebar did not restore native buttons")
assert(ChatFrameMenuButton:GetWidth() == 32 and ChatFrameMenuButton:GetHeight() == 32
    and ChatFrameMenuButton:GetFrameLevel() == 2 and select(2, ChatFrameMenuButton:GetPoint(1)) == ChatFrame1.buttonFrame
    and ChatFrameMenuButton.mouse and ChatFrameMenuButton.alpha == 1,
    "turning off the sidebar did not give the native menu back its hit area")
module.config.hideNativeButtons = true
module:Refresh()
assert(not ChatFrameMenuButton.mouse and ChatFrameMenuButton.alpha == 0)
module.config.sidebarPanel = true
do
    local alpha, friends = module.config.panelAlpha, BNGetNumFriends
    module.config.panelAlpha = 0
    module:Refresh()
    ctx:CheckFriendEvents(false)
    BNGetNumFriends = function() return 5, 4 end
    module.config.panelAlpha = alpha
    module:Refresh()
    ctx:CheckFriendEvents(true)
    assert(sidebar.friendCount.value == "6", "reopening the sidebar kept the old friends count")
    BNGetNumFriends = friends
    ctx.callbacks.FRIENDLIST_UPDATE(module, "FRIENDLIST_UPDATE")
end
assert(ChatFrameMenuButton.mouse and ChatFrameMenuButton.alpha == 0
    and select(2, ChatFrameMenuButton:GetPoint(1)) == menuIcon, "the native menu stayed muted on re-enable")
module.config.hideNativeButtons = false
module:Refresh()
module.config.fontSize = 0
module.config.fontRendering = 1
module.config.tabAccent = false
module:Refresh()
assert(ChatFrame1.font[2] == 12 and ctx.restored > 0)
assert(not module.visuals[ChatFrame1].tabLine.shown)
module.config.font, module.config.fontOutline = "TestFont", 3
module.config.fontRendering, module.config.fontShadow = 2, 2
module.config.fontShadowOpacity, module.config.fontShadowDistance = 60, 2
module:Refresh()
assert(ChatFrame1.font[1] == "Test.ttf" and ChatFrame1.font[2] == 12
    and ChatFrame1.font[3] == "THICKOUTLINE,MONOCHROME"
    and ChatFrame1.shadowColor[4] == 0.6 and ChatFrame1.shadowOffset[1] == 2,
    "chat font effects were not applied")
-- Blizzard's chat menu resizes the font we set. With size 0 that size stays,
-- an explicit size still wins, and size 0 then follows Blizzard's size again.
ChatFrame1:SetFont(ChatFrame1.font[1], 16, ChatFrame1.font[3])
module:Refresh()
assert(ChatFrame1.font[2] == 16, "font size 0 reverted Blizzard's chat font size")
module.config.fontSize = 20
module:Refresh()
assert(ChatFrame1.font[2] == 20, "an explicit chat font size did not apply")
module.config.fontSize = 0
module:Refresh()
assert(ChatFrame1.font[2] == 16 and storedSizes[1] == 16, "font size 0 did not return to Blizzard's chat font size")
-- A Suite size is kept in Blizzard's store, so it survives a reload; size 0
-- hands the restored size back to it. The tab menu's Font Size (SetFont plus
-- the store, no event) becomes the Suite size; Blizzard reloading its store
-- does not.
local setSize = S.Set
S.Set = function(id, key, value)
    assert(id == "chat" and key == "fontSize", "adopting a menu size wrote another setting")
    module.config[key] = value
    module:Refresh()
    return true
end
module.config.fontSize = 15
module:Refresh()
assert(storedSizes[1] == 15 and ChatFrame1.font[2] == 15, "the Suite chat size was not kept in Blizzard's store")
ChatFrame1:SetFont(ChatFrame1.font[1], 18, ChatFrame1.font[3])
storedSizes[1] = 18
Report("windows")
assert(module.config.fontSize == 18 and ChatFrame1.font[2] == 18 and storedSizes[1] == 18,
    "a size picked in Blizzard's chat tab menu was not kept")
module.config.fontSize = 0
module:Refresh()
assert(ChatFrame1.font[2] == 18 and storedSizes[1] == 18, "release undid a Blizzard tab menu choice")
module.config.fontSize = 18
module:Refresh()
storedSizes[1] = 12
ChatFrame1:SetFont(ChatFrame1.font[1], 12, ChatFrame1.font[3])
ctx.callbacks.UPDATE_CHAT_WINDOWS(module, "UPDATE_CHAT_WINDOWS")
Report("windows")
assert(module.config.fontSize == 18 and ChatFrame1.font[2] == 18 and storedSizes[1] == 18,
    "Blizzard reloading its chat window store replaced the Suite size")
module.config.fontSize = 0
module:Refresh()
assert(ChatFrame1.font[2] == 12 and storedSizes[1] == 12,
    "releasing the Suite size left Blizzard's store apart from the restored size")
S.Set = setSize
-- A reload recreates the history module and its context. Both the native
-- store and the label initially hold the Suite size from the last session.
for _, changed in ipairs({ 20, 22, 12 }) do
    module.config.fontSize = 20
    module:Refresh()
    assert(MSUFSuiteChatHistory.fontSizes[1] == 12 and storedSizes[1] == 20)
    local after = { NS = NS, Suite = S, Chat = { M = module, ChatWindow = private.Chat.ChatWindow } }
    assert(loadfile(root .. "/MSUF_Suite_Chat/History.lua"))("MSUF_Suite_Chat", after)
    after.Chat.SyncStoredFontSizes(module, false)
    local record = ctx.original[ChatFrame1].SetFont
    record.before[2] = 20
    module.config.fontSize = changed
    after.Chat.SyncStoredFontSizes(module, true)
    ctx:Tuple(ChatFrame1, "GetFont", "SetFont", ChatFrame1.font[1], changed, ChatFrame1.font[3])
    module.config.fontSize = 0
    after.Chat.SyncStoredFontSizes(module, false)
    assert(record.before[2] == 12 and storedSizes[1] == 12 and not MSUFSuiteChatHistory.fontSizes[1],
        "reload lost the original chat size or retained its override")
    module:Refresh()
    assert(ChatFrame1.font[2] == 12)
end
-- A window whose size was never picked stores 0: Blizzard shows its default
-- size for it, and the client refuses a font height of 0. The release after a
-- reload gives that default back, with and without a font record.
CHAT_FRAME_DEFAULT_FONT_SIZE = 18
local nativeSetFont = ChatFrame1.SetFont
function ChatFrame1:SetFont(path, size, flags)
    assert(size > 0, "SetFont(): Invalid font height (0): height must be > 0")
    nativeSetFont(self, path, size, flags)
end
for _, owned in ipairs({ true, false }) do
    storedSizes[1] = 0
    module.config.fontSize = 20
    module:Refresh()
    assert(MSUFSuiteChatHistory.fontSizes[1] == 0 and storedSizes[1] == 20)
    local after = { NS = NS, Suite = S, Chat = { M = module, ChatWindow = private.Chat.ChatWindow } }
    assert(loadfile(root .. "/MSUF_Suite_Chat/History.lua"))("MSUF_Suite_Chat", after)
    local record = ctx.original[ChatFrame1].SetFont
    if owned then
        after.Chat.SyncStoredFontSizes(module, false)
        record.before[2] = 20
    else
        ctx.original[ChatFrame1].SetFont = nil
    end
    module.config.fontSize = 0
    after.Chat.SyncStoredFontSizes(module, false)
    module:Refresh()
    assert(#reports == 0, reports[1])
    assert(ChatFrame1.font[2] == 18 and storedSizes[1] == 18 and not MSUFSuiteChatHistory.fontSizes[1],
        "the default chat size was not given back after a reload")
    ctx.original[ChatFrame1].SetFont = record
end
ChatFrame1.SetFont = nativeSetFont
ChatFrame1:SetFont(ChatFrame1.font[1], 16, ChatFrame1.font[3])
module:Refresh()
module.config.fontRendering = 3
module:Refresh()
assert(ChatFrame1.font[3] == "OUTLINE,SLUG" and ChatFrame1.shadowColor[4] == 0
    and ChatFrame1.shadowOffset[1] == 0, "Slug must suppress native chat shadow")
module.config.font, module.config.fontOutline = "__BLIZZARD_CHAT_FONT__", 1
module.config.fontRendering, module.config.fontShadow = 1, 1
module:Refresh()
assert(ChatFrame1.font[1] == "Fonts/FRIZQT__.TTF" and ChatFrame1.font[2] == 16 and ChatFrame1.font[3] == ""
    and ChatFrame1.shadowColor[4] == 0, "chat text ownership did not restore Blizzard's font and size")
module.config.font = ""
globalFont = "MSUF-Changed.ttf"
module:Refresh()
assert(ChatFrame1.font[1] == globalFont and ChatFrame1.font[2] == 16,
    "MSUF's changed global font did not update chat while keeping Blizzard's chat size")
assert(ChatFrame1Tab.Text.font[1] == globalFont and ChatFrame1Tab.Text.font[2] == 12,
    "MSUF's changed global font did not update the native tab title")
-- Both existing tabs and new ones created behind the AFK screen must
-- inherit UIParent's zero alpha, without touching Blizzard's fade values.
assert(ChatFrame1Tab.Text.ignoreParent, "first chat tab not held before AFK")
NS.afkCoverVisible = true
for _, notify in pairs(NS.afkCoverListeners or {}) do notify(true) end
assert(not ChatFrame1Tab.Text.ignoreParent, "General bypassed the AFK cover")
ChatFrame2 = Frame("ChatFrame2")
ChatFrame2:SetHeight(180)
ChatFrame2.isDocked = 1
-- Synthetic second static tab covers the native title selection contract;
-- Retail's additional tabs use the dynamic path exercised by ChatFrame3.
ChatFrame2.isStaticDocked = true
ChatFrame2.editBox = Frame("ChatFrame2EditBox")
ChatFrame2Tab = Frame("ChatFrame2Tab")
ChatFrame2Tab.Left = Texture()
ChatFrame2Tab.Text = ChatFrame2Tab:CreateFontString()
ChatFrame2Tab.Text:SetText("Combat Log")
CHAT_FRAMES[2] = "ChatFrame2"
temporaryHook()
assert(module.visuals[ChatFrame2], "new Blizzard chat window was not styled")
assert(module.visuals[ChatFrame2].tabLabel == ChatFrame2Tab.Text
    and module.visuals[ChatFrame2].tabLabel.value == "Combat Log"
    and not module.visuals[ChatFrame2].tabOverlay,
    "Combat Log gained duplicate tab text")
assert(not ChatFrame2Tab.Text.ignoreParent and not ChatFrame1Tab.Text.ignoreParent,
    "late Combat Log or a reapplied General tab bypassed the AFK cover")
NS.afkCoverVisible = false
for _, notify in pairs(NS.afkCoverListeners or {}) do notify(false) end
assert(ChatFrame1Tab.Text.ignoreParent and ChatFrame2Tab.Text.ignoreParent,
    "dismissing the AFK cover did not restore both chat tabs")
-- Retail whisper targets can be secret. The temporary whisper tab must keep
-- Blizzard's native title without copying its text. Temporary windows are
-- frames past the built-in ones (ChatFrame2 is always the combat log).
ChatFrame11 = Frame("ChatFrame11")
ChatFrame11.isDocked = 1
ChatFrame11.editBox = Frame("ChatFrame11EditBox")
ChatFrame11Tab = Frame("ChatFrame11Tab")
ChatFrame11Tab.Left = Texture()
ChatFrame11Tab.Text = ChatFrame11Tab:CreateFontString()
ChatFrame11.chatType = "WHISPER"
ChatFrame11.isTemporary = true
ChatFrame11Tab.Text:SetText("secret")
-- Native temporary tab layout (FloatingChatFrame.lua/xml, live/forever):
-- Left starts at -2 with width16; Text starts another10px beyond its right.
ChatFrame11Tab.conversationIcon = Texture()
ChatFrame11Tab.Left:SetSize(16, 32)
ChatFrame11Tab.Left:SetPoint("BOTTOMLEFT", ChatFrame11Tab, "BOTTOMLEFT", -2, 0)
ChatFrame11Tab.Text:SetPoint("LEFT", ChatFrame11Tab.Left, "RIGHT", 10, -6)
ChatFrame11Tab.Text:SetWidth(60)
ChatFrame11Tab:SetWidth(90)
CHAT_FRAMES[11] = "ChatFrame11"
temporaryHook()
assert(ChatFrame11Tab.Text.value == "secret" and ChatFrame11Tab.Text.alpha == 1
    and ChatFrame11Tab.Left.alpha == 0
    and not module.visuals[ChatFrame11].tabOverlay,
    "a secret whisper target lost Blizzard's native title")
ChatFrame11.chatType = "BN_WHISPER"
temporaryHook()
assert(ChatFrame11Tab.Text.alpha == 1 and not module.visuals[ChatFrame11].tabOverlay,
    "a Battle.net whisper lost Blizzard's visible native tab")
-- Blizzard reuses a closed temporary window for the next conversation.
ChatFrame11.chatType = "WHISPER"
ChatFrame11Tab.Text:SetText("Mapko")
temporaryHook()
assert(module.visuals[ChatFrame11].tabLabel.value == "Mapko"
    and ChatFrame11Tab.Text.alpha == 1 and ChatFrame11Tab.Left.alpha == 0
    and not module.visuals[ChatFrame11].tabOverlay,
    "a reused whisper tab kept its previous title")
-- Padding must leave the whole native whisper button clickable, including
-- its LEFT-anchored name. Native dynamic tabs own their width and overflow
-- slots; do not measure secret names or grow beyond those allocated slots.
module.config.tabPadding = 1
temporaryHook()
assert(ChatFrame11Tab:GetWidth() >= 54, "Mapko is drawn beyond the whisper click target")
local whisperExtent = ChatFrame11Tab.Text.GetUnboundedStringWidth
local whisperText = ChatFrame11Tab.Text.GetText
ChatFrame11Tab.Text.GetUnboundedStringWidth = function() error("measured a whisper name") end
ChatFrame11Tab.Text.GetText = function() error("copied a whisper name") end
local whisperLabelPoint = ChatFrame11Tab.Text.points[1]
for _, chatType in ipairs({ "WHISPER", "BN_WHISPER" }) do
    ChatFrame11.chatType = chatType
    for _, padding in ipairs({ 1, 6, 15, 24 }) do
        module.config.tabPadding = padding
        temporaryHook()
        assert(ChatFrame11Tab:GetWidth() == 90,
            "tab padding shrank the whisper name hit area or grew beyond its dock slot")
        -- The name's right edge (24+60) and the icon both fit the button.
        assert(ChatFrame11Tab:GetWidth() >= 84 and ChatFrame11Tab.Text.points[1] == whisperLabelPoint,
            "native whisper title is outside its unchanged click target")
        -- A narrow/overflowing dock assigns a fresh slot and clips its text.
        ChatFrame11Tab.Text:SetWidth(2)
        ChatFrame11Tab:SetWidth(32)
        dockTabsHook(GENERAL_CHAT_DOCK)
        assert(ChatFrame11Tab:GetWidth() == 32,
            "whisper padding overrode a narrow native dock slot")
        ChatFrame11Tab.Text:SetWidth(60)
        ChatFrame11Tab:SetWidth(90)
        dockTabsHook(GENERAL_CHAT_DOCK)
        assert(ChatFrame11Tab:GetWidth() == 90,
            "whisper name lost its clickable width after dock layout")
    end
end
module.config.tabPadding = 0
module:Refresh()
ChatFrame11Tab.Text.GetUnboundedStringWidth = whisperExtent
ChatFrame11Tab.Text.GetText = whisperText
assert(#reports == 0, "whisper padding read a secret name: " .. tostring(reports[1]))
CHAT_FRAMES[11] = nil
assert(module.visuals[ChatFrame2].tabLabel.value == "Combat Log"
    and ChatFrame2Tab.Text.alpha == 1 and ChatFrame2Tab.Left.alpha == 0,
    "the combat log tab lost Blizzard's native title")
CombatLogQuickButtonFrame_Custom = Frame("CombatLogQuickButtonFrame_Custom")
CombatLogQuickButtonFrame_Custom:SetHeight(24)
CombatLogQuickButtonFrame_CustomTexture = Texture()
ChatFrame2.CombatLogQuickButtonFrame = CombatLogQuickButtonFrame_Custom
ctx.callbacks.ADDON_LOADED(module, "ADDON_LOADED", "Blizzard_CombatLog")
assert(private.Chat.HeaderTop(module.config, ChatFrame2) == 51
    and CombatLogQuickButtonFrame_CustomTexture.alpha == 0,
    "Combat Log filter row did not join the MSUF header")
CombatLogQuickButtonFrame_Custom:SetHeight(math.huge)
module:Refresh()
assert(private.Chat.HeaderTop(module.config, ChatFrame2) == 24, "an unreadable Combat Log row height reached the chat header")
CombatLogQuickButtonFrame_Custom:SetHeight(24)
module:Refresh()
GENERAL_CHAT_DOCK.selected = ChatFrame2
module.config.tabAccent = true
local panelColorUpdates = sidebar.panel.colorUpdates
ChatFrame1:Hide()
selectHook()
assert(module.visuals[ChatFrame2].tabLine.shown and not sidebar.tabLine.shown,
    "selected tab accent did not follow Blizzard tab selection")
assert(module.visuals[ChatFrame2].tabLabel.color[4] == 1,
    "selected Combat Log tab is dimmed")
assert(sidebar.tabLabel.color[4] == 1 and sidebar.panel.colorUpdates == panelColorUpdates,
    "selecting a chat tab unnecessarily restyled the whole chat panel")
assert(sidebar.sidebar.shown and sidebar.sidebarFrame.shown
    and sidebar.sidebarFrame.points[1][2] == ChatFrame2
    and sidebar.sidebarFrame.points[1][5] == 51,
    "the MSUF sidebar did not follow the selected docked tab")
SELECTED_CHAT_FRAME = ChatFrame2
selectHook()
assert(sidebar.panel.colorUpdates == panelColorUpdates,
    "changing the active chat target restyled the whole panel")
ChatFrame1:Show()
GENERAL_CHAT_DOCK.selected = ChatFrame1
SELECTED_CHAT_FRAME = ChatFrame1
selectHook()
assert(sidebar.sidebarFrame.points[1][2] == ChatFrame1 and sidebar.tabLine.shown,
    "switching back to General lost the MSUF shell")
GENERAL_CHAT_DOCK.selected = ChatFrame2
SELECTED_CHAT_FRAME = ChatFrame2
selectHook()
assert(sidebar.sidebarFrame.points[1][2] == ChatFrame2
    and module.visuals[ChatFrame2].tabLine.shown
    and sidebar.panel.colorUpdates == panelColorUpdates,
    "switching again to Combat Log lost the MSUF shell")
ChatFrame3 = Frame("ChatFrame3")
ChatFrame3.isDocked = 1
ChatFrame3.editBox = Frame("ChatFrame3EditBox")
ChatFrame3Tab = Frame("ChatFrame3Tab")
ChatFrame3Tab.Left = Texture()
ChatFrame3Tab.Text = ChatFrame3Tab:CreateFontString()
ChatFrame3Tab.Text:SetText("Loot")
CHAT_FRAMES[3] = "ChatFrame3"
GENERAL_CHAT_DOCK.selected = ChatFrame3
newWindowHook()
assert(module.visuals[ChatFrame3] and module.visuals[ChatFrame3].panel.shown
    and private.Chat.HeaderTop(module.config, ChatFrame3) == 24
    and ChatFrame3Tab.Text.value == "Loot" and ChatFrame3Tab.Text:GetAlpha() == 1
    and ChatFrame3Tab.Left.alpha == 0 and not module.visuals[ChatFrame3].tabOverlay
    and sidebar.sidebarFrame.points[1][2] == ChatFrame3,
    "a newly opened dynamic chat tab lost Blizzard's native title")
-- tabGap spaces the docked tabs of each row after Blizzard laid them out.
GENERAL_CHAT_DOCK.DOCKED_CHAT_FRAMES = { ChatFrame1, ChatFrame2, ChatFrame3 }
module.config.tabGap = 6
module:Refresh()
local gapPoint = ChatFrame2Tab.points and ChatFrame2Tab.points[1]
assert(gapPoint and gapPoint[1] == "LEFT" and gapPoint[2] == ChatFrame1Tab and gapPoint[3] == "RIGHT"
    and gapPoint[4] == 7 and not ctx.anchors[ChatFrame3Tab] and not ctx.anchors[ChatFrame1Tab],
    "docked tabs did not keep the chosen gap within their row")
module.config.tabGap = 0
module:Refresh()
assert(not ctx.anchors[ChatFrame2Tab], "turning the tab gap off kept the moved tab")
do
    local C, dock = private.Chat, GENERAL_CHAT_DOCK
    local selected, original = dock.selected, ChatFrame2Tab.points
    dock.selected, COMBATLOG = ChatFrame1, ChatFrame2
    ChatFrame2Tab:Show()
    ChatFrame2Tab:ClearAllPoints()
    ChatFrame2Tab:SetPoint("LEFT", ChatFrame1Tab, "RIGHT", 1, 0)
    local frames, content = dock.DOCKED_CHAT_FRAMES, ChatFrame2:IsShown()
    local previousScale = ChatFrame2Tab:GetScale()
    ChatFrame2Tab:SetScale(.9)
    ChatFrame1Tab.forbidden = true
    assert(not S.ChatCanHideCombatLog(), "a forbidden General tab was offered as an anchor")
    ChatFrame1Tab.forbidden = nil
    local primary = ChatFrame1Tab
    ChatFrame1Tab = "secret"
    assert(not S.ChatCanHideCombatLog(), "a secret General tab was used as an anchor")
    ChatFrame1Tab = primary
    local eligible, current = S.ChatCanHideCombatLog()
    assert(eligible and not current, "a docked combat log is missing in Delete chat tabs")
    COMBATLOG = nil
    assert(not S.ChatCanHideCombatLog(), "slot 2 without the Blizzard log was offered for hiding")
    COMBATLOG = ChatFrame2
    ChatFrame2.isDocked = "secret"
    assert(not S.ChatCanHideCombatLog(), "a restricted window was offered for hiding")
    ChatFrame2.isDocked = 1
    module.config.hideCombatLogTab = true
    C.DockGeometry()
    local function Hidden()
        local point, parent, edge, x = ChatFrame2Tab:GetPoint(1)
        assert(not ChatFrame2Tab:IsShown() and point == "RIGHT" and parent == ChatFrame1Tab and edge == "RIGHT" and x == 0,
            "the hidden combat log left a gap or click target")
        assert(dock.selected == ChatFrame1 and frames == dock.DOCKED_CHAT_FRAMES and frames[2] == ChatFrame2
            and ChatFrame2.isDocked == 1 and ChatFrame2:IsShown() == content, "hiding the tab changed the native chat")
    end
    Hidden()
    ChatFrame2Tab:Show()
    ChatFrame2Tab:ClearAllPoints()
    ChatFrame2Tab:SetPoint("LEFT", ChatFrame1Tab, "RIGHT", 1, 0)
    -- Native FCFDock_UpdateTabs shows and repositions every tab. While
    -- locked there must be no Suite callback needed to keep it collapsed.
    assert(ChatFrame2Tab:GetScale() <= .001 and not ChatFrame2Tab:IsMouseClickEnabled()
        and not ChatFrame2Tab:IsMouseMotionEnabled(), "native reflow revived the hidden combat log in combat")
    module.config.tabGap = 5
    dockTabsHook(dock)
    Hidden()
    dock.selected = ChatFrame2
    dockTabsHook(dock)
    assert(select(2, S.ChatCanHideCombatLog()) and ChatFrame2Tab:IsShown() and select(4, ChatFrame2Tab:GetPoint(1)) == 6,
        "gamepad selection stranded the log")
    dock.selected = ChatFrame1
    dockTabsHook(dock)
    Hidden()
    local queue, queued = S.Queue, 0
    S.Queue = function() queued = queued + 1 end
    local fallback = SELECTED_DOCK_FRAME
    dock.selected, SELECTED_DOCK_FRAME, inCombat = nil, nil, true
    C.UpdateCompactHeight(module.visuals[ChatFrame1])
    assert(queued == 1, "compact height lost the General fallback")
    dock.selected = ChatFrame2
    C.UpdateCompactHeight(module.visuals[ChatFrame1])
    assert(queued == 1, "compact height queued a nonselected tab")
    dock.selected, SELECTED_DOCK_FRAME, inCombat, queued = ChatFrame1, fallback, false, 0
    local forbidden = NS.Safety.CanAnchor
    NS.Safety.CanAnchor = function() error("combat touched tab geometry") end
    inCombat = true
    module.config.hideCombatLogTab = false
    assert(not S.ChatCanHideCombatLog())
    C.DockGeometry()
    lockdown = true
    C.DockGeometry()
    inCombat, lockdown = false, false
    S.Queue, NS.Safety.CanAnchor = queue, forbidden
    assert(queued == 2, "combat bypassed the existing layout gate")
    Hidden()
    module.config.tabGap = 0
    C.DockGeometry()
    assert(ChatFrame2Tab:IsShown() and select(4, ChatFrame2Tab:GetPoint(1)) == 1 and ChatFrame2Tab:GetScale() == .9
        and ChatFrame2Tab:IsMouseClickEnabled() and ChatFrame2Tab:IsMouseMotionEnabled(), "Add did not restore the original tab")
    module.config.hideCombatLogTab = true
    C.DockGeometry()
    ChatFrame2.isDocked = nil
    C.DockGeometry()
    assert(not S.ChatCanHideCombatLog() and ChatFrame2Tab:IsShown(), "an undocked combat log stayed hidden")
    ChatFrame2.isDocked = 1
    C.DockGeometry()
    Hidden()
    C.ReleaseCombatLogTab()
    assert(ChatFrame2Tab:IsShown() and not ctx.anchors[ChatFrame2Tab] and ChatFrame2Tab:GetScale() == .9
        and ChatFrame2Tab:IsMouseMotionEnabled(), "disable left the tab hidden or shifted")
    ChatFrame2Tab:SetScale(previousScale)
    module.config.hideCombatLogTab, dock.selected, ChatFrame2Tab.points = false, selected, original
end
do
    local dock = GENERAL_CHAT_DOCK
    local previousScrollFrame, previousHeight = dock.scrollFrame, module.config.tabHeight
    local child, scrollFrame = Frame("GeneralDockScrollChild"), Frame("GeneralDockScrollFrame")
    function dock:GetBottom() return 100 end
    function child:GetBottom() return 101.5 end
    function scrollFrame:GetScrollChild() return child end
    dock.scrollFrame = scrollFrame
    ChatFrame3Tab:SetPoint("LEFT", child, "LEFT", 0, -1)
    module.config.tabHeight = 18
    module:Refresh()
    local point, relative, edge, x, y = ChatFrame3Tab:GetPoint(1)
    assert(point == "BOTTOMLEFT" and relative == child and edge == "BOTTOMLEFT" and x == 0
        and child:GetBottom() + y == dock:GetBottom(), "Loot / Trade is above the shared tab row")
    local alignedPoints = ChatFrame3Tab.points
    dockTabsHook(dock)
    assert(ChatFrame3Tab.points == alignedPoints, "unchanged dock layout rewrote the tab anchor")
    ChatFrame3Tab:ClearAllPoints()
    ChatFrame3Tab:SetPoint("LEFT", child, "LEFT", 0, -1)
    local queue, deferred = S.Queue, false
    S.Queue = function(id) if id == "chat" then deferred = true end end
    lockdown = true
    dockTabsHook(dock)
    lockdown = false
    S.Queue = queue
    assert(deferred and ChatFrame3Tab:GetPoint(1) == "LEFT", "the joined header did not defer its layout in combat")
    dockTabsHook(dock)
    assert(ChatFrame3Tab:GetPoint(1) == "BOTTOMLEFT", "native dock layout knocked the tab out of alignment")
    module.config.tabPanel = false
    module:Refresh()
    point, relative, edge, x, y = ChatFrame3Tab:GetPoint(1)
    assert(point == "LEFT" and relative == child and edge == "LEFT" and x == 0 and y == -1,
        "turning off the joined header did not restore the native dynamic tab")
    ChatFrame3Tab:ClearAllPoints()
    module.config.tabPanel, module.config.tabHeight, dock.scrollFrame = true, previousHeight, previousScrollFrame
    module:Refresh()
end
-- Blizzard stores isDocked as 1 or nil (FCFDock_AddChatFrame and
-- FCFDock_RemoveChatFrame); a floating window's tab is always selected
-- (FCFTab_UpdateColors(tab, not isDocked or ...), FloatingChatFrame.lua).
ChatFrame3.isDocked = nil
GENERAL_CHAT_DOCK.selected, SELECTED_CHAT_FRAME = ChatFrame1, ChatFrame1
module:Refresh()
assert(module.visuals[ChatFrame3].tabLine.shown and module.visuals[ChatFrame1].tabLine.shown
    and not module.visuals[ChatFrame2].tabLine.shown,
    "a floating chat window's tab was painted as an unselected docked tab")
ChatFrame3.isDocked = 1
GENERAL_CHAT_DOCK.selected, SELECTED_CHAT_FRAME = ChatFrame3, ChatFrame2
module:Refresh()
-- tabPadding widens each tab to its title plus the padding on both sides.
-- Blizzard's FCFDock_UpdateTabs sizes the docked tabs again on every dock
-- layout, a tab click included (PanelTemplates_TabResize: tab:SetWidth); the
-- padded width must come back after it, and in combat once combat ends.
local nativeTabWidth = ChatFrame1Tab:GetWidth()
module.config.tabPadding = 6
module:Refresh()
local function Padded(tab) return tab.Text:GetUnboundedStringWidth() + 12 end
assert(ChatFrame1Tab:GetWidth() == Padded(ChatFrame1Tab) and ChatFrame3Tab:GetWidth() == Padded(ChatFrame3Tab),
    "tab text padding did not widen the tabs")
ChatFrame1Tab:SetWidth(40)
ChatFrame3Tab:SetWidth(40)
dockTabsHook(GENERAL_CHAT_DOCK)
assert(ChatFrame1Tab:GetWidth() == Padded(ChatFrame1Tab) and ChatFrame3Tab:GetWidth() == Padded(ChatFrame3Tab),
    "Blizzard's dock layout (a tab click) dropped the tab text padding")
local queued, queue = {}, S.Queue
S.Queue = function(id) queued[#queued + 1] = id end
lockdown = true
ChatFrame1Tab:SetWidth(40)
dockTabsHook(GENERAL_CHAT_DOCK)
lockdown = false
S.Queue = queue
assert(queued[1] == "chat" and #queued == 1, "a dock layout in combat did not bring the tab text padding back after combat")
module:Refresh() -- the combat queue replays the module refresh
module.config.tabPadding = 0
module:Refresh()
assert(ChatFrame1Tab:GetWidth() == nativeTabWidth, "turning tab text padding off kept the padded width")
dockTabsHook(GENERAL_CHAT_DOCK)
assert(ChatFrame1Tab:GetWidth() == nativeTabWidth, "Blizzard's dock layout padded a tab with padding off")
-- An in-combat dock layout re-anchors every docked tab 1 px apart
-- (FCFDock_UpdateTabs); a tab gap without padding comes back after combat.
module.config.tabGap = 6
module:Refresh()
queued, queue = {}, S.Queue
S.Queue = function(id) queued[#queued + 1] = id end
lockdown = true
dockTabsHook(GENERAL_CHAT_DOCK)
lockdown = false
S.Queue = queue
assert(queued[1] == "chat" and #queued == 1, "a dock layout in combat dropped the tab gap until a later dock update")
module.config.tabGap = 0
module:Refresh()
-- A chat window that fails to style is reported; the later windows are styled.
assert(#reports == 0, "chat styling raised: " .. tostring(reports[1]))
ChatFrame4 = Frame("ChatFrame4")
ChatFrame4.isDocked = 1
ChatFrame4.isTemporary = true
ChatFrame4.chatType = "WHISPER"
ChatFrame4.editBox = Frame("ChatFrame4EditBox")
ChatFrame4Tab = Frame("ChatFrame4Tab")
ChatFrame4Tab.Left = ChatFrame4Tab:CreateTexture()
ChatFrame4Tab.Text = ChatFrame4Tab:CreateFontString()
ChatFrame4Tab.Text:SetText("secret")
ChatFrame4Tab.conversationIcon = ChatFrame4Tab:CreateTexture()
ChatFrame4Tab.Text:SetPoint("LEFT", ChatFrame4Tab.Left, "RIGHT", 10, -6)
ChatFrame4Tab.noMouseAlpha = 0.2
ChatFrame4Tab.mouseOverAlpha = 0.6
-- Forever's FCFTab_UpdateAlpha gives an unselected tab 0.6 and 0.2.
foreverTabAlphas[ChatFrame4Tab] = { 0.6, 0.2 }
ChatFrame4Tab:SetAlpha(0.2)
CHAT_FRAMES[4] = "ChatFrame4"
local getName = ChatFrame2.GetName
ChatFrame2.GetName = function() error("another addon replaced a chat frame part") end
temporaryHook()
ChatFrame2.GetName = getName
assert(#reports == 1 and module.visuals[ChatFrame4] and module.visuals[ChatFrame4].panel.shown,
    "a chat window that failed to style stopped the later windows")
do
    local tab, label = ChatFrame4Tab, ChatFrame4Tab.Text
    local restoreHeight = module.config.tabHeight
    -- One whisper exposes no usable title anchor. Its neighbour still does.
    CHAT_FRAMES[11] = "ChatFrame11"
    local other = ChatFrame11Tab
    local getPoint = label.GetPoint
    label.GetPoint = function() return "LEFT", tab.Left, "RIGHT", "secret", "secret" end
    module.config.tabHeight = 18
    temporaryHook()
    label.GetPoint = getPoint
    local function TitleY(button)
        return button.Left:GetHeight() * .5 + select(5, button.Text:GetPoint(1))
    end
    assert(TitleY(other) == ChatFrame1Tab:GetHeight() * .5 - 5, "the readable whisper moved off the General row")
    assert(TitleY(tab) == TitleY(other), "restricted whisper is above its neighbour by " .. (TitleY(tab) - TitleY(other)))
    CHAT_FRAMES[11] = nil
    local point, relative, edge, x, y = label:GetPoint(1)
    assert(point == "LEFT" and relative == tab.Left and edge == "RIGHT" and x == 10
        and relative:GetHeight() * .5 + y == tab:GetHeight() * .5 - 5,
        "the new whisper title ignored the shared baseline or lost its icon spacing")
    local alpha, minimal, hideArt = module.config.panelAlpha, module.config.minimalChrome, module.config.hideTabArt
    module.config.panelAlpha, module.config.minimalChrome, module.config.hideTabArt = 0, false, false
    module:Refresh()
    assert(tab.Left:GetHeight() == 32 and TitleY(tab) == 4, "visible native art or its title shifted")
    module.config.panelAlpha, module.config.minimalChrome, module.config.hideTabArt = alpha, minimal, hideArt
    module:Refresh()
    assert(TitleY(tab) == 4 and select(5, label:GetPoint(1)) == -6, "switching back applied the offset twice")
    local dock = GENERAL_CHAT_DOCK
    local oldScrollFrame, oldDocked = dock.scrollFrame, dock.DOCKED_CHAT_FRAMES
    local child, scrollFrame = Frame(), Frame()
    function child:GetBottom() return 101.5 end
    function scrollFrame:GetScrollChild() return child end
    dock.scrollFrame, dock.DOCKED_CHAT_FRAMES = scrollFrame, { ChatFrame1, ChatFrame2, ChatFrame4 }
    tab:SetPoint("LEFT", child, "LEFT", 0, -1)
    temporaryHook()
    assert(tab:GetPoint(1) == "BOTTOMLEFT", "a whisper opening as the first dynamic tab stayed above the row")
    module.config.tabPanel = false
    module:Refresh()
    assert(select(5, label:GetPoint(1)) == -6 and tab.Left:GetHeight() == 32 and tab:GetPoint(1) == "LEFT",
        "turning off the joined header did not restore the native whisper anchors")
    tab:ClearAllPoints()
    dock.scrollFrame, dock.DOCKED_CHAT_FRAMES = oldScrollFrame, oldDocked
    module.config.tabPanel = true
    module.config.tabHeight = restoreHeight
    module:Refresh()
end
assert(ChatFrame4Tab.Text:GetAlpha() == 1 and ChatFrame4Tab.Left.alpha == 0
    and not module.visuals[ChatFrame4].tabOverlay,
    "a new whisper window hid its native tab")
assert(ChatFrame4Tab.noMouseAlpha == 0.2 and ChatFrame4Tab.mouseOverAlpha == 0.6
    and Readable(ChatFrame4Tab) == 1 and ChatFrame4Tab.Text.ignoreParent and ChatFrame4Tab.Left.ignoreParent,
    "an idle whisper tab remained too dark to find")
assert(ChromeFade(ChatFrame4, true, "forever") == 1 and ChromeFade(ChatFrame4, false, "forever") == 1,
    "Forever's chrome fade (ChatFrameUtil side-table alphas) dimmed the whisper tab")
assert(ChromeFade(ChatFrame4, true) == 1 and ChromeFade(ChatFrame4, false) == 1
    and ChatFrame4Tab.noMouseAlpha == 0.2 and ChatFrame4Tab.mouseOverAlpha == 0.6,
    "Blizzard's chrome fade dimmed the whisper tab or its fade fields were written")
-- Regression: selecting a new whisper hides the primary chat frame. The Suite
-- body must follow the selected window; the dock strip must remain on the
-- Blizzard dock; and no replacement overlay may intercept its native tab.
GENERAL_CHAT_DOCK.selected = ChatFrame4
SELECTED_CHAT_FRAME = ChatFrame4
ChatFrame1:Hide()
selectHook()
assert(not sidebar.panel:IsVisible() and module.visuals[ChatFrame4].panel:IsVisible()
    and module.visuals[ChatFrame4].panel.owner == ChatFrame4
    and module.visuals[ChatFrame4].panel.color[4] > 0
    and sidebar.sidebarFrame.points[1][2] == ChatFrame4,
    "selecting a whisper removed the Suite chat body or sidebar")
AssertJoinedDockShell()
assert(ChatFrame4Tab:IsMouseEnabled() and ChatFrame4Tab.Text:GetAlpha() == 1
    and Readable(ChatFrame4Tab) >= 0.8 and not module.visuals[ChatFrame4].tabOverlay,
    "selected whisper tab is hidden, dimmed or covered")
ChatFrame4Tab:Click("LeftButton")
assert(ChatFrame4Tab.clicks == 1, "selected whisper tab cannot be clicked")
-- The corner must remain joined after the user changes Suite padding.
module.config.padding = 9
module:Refresh()
AssertJoinedDockShell()
assert(module.dockStrip.points[1][4] == -9 and module.dockStrip.points[2][4] == 9,
    "Suite dock strip did not follow the changed padding")
module.config.padding = 4
module:Refresh()
AssertJoinedDockShell()
ChatFrame4.chatType = "BN_WHISPER"
temporaryHook()
assert(ChatFrame4Tab.Text:GetAlpha() == 1 and ChatFrame4Tab.Left.alpha == 0
    and not module.visuals[ChatFrame4].tabOverlay,
    "Battle.net whisper title was hidden by Suite tab styling")
ChatFrame4.chatType = "WHISPER"
-- Blizzard resets these fields on dock changes. Its post-hook must restore
-- the Suite minimum without affecting the title or message path.
ChatFrame4Tab.noMouseAlpha = 0.2
ChatFrame4Tab.mouseOverAlpha = 0.6
ChatFrame4Tab:SetAlpha(0.2)
tabAlphaHook(ChatFrame4)
assert(ChatFrame4Tab.noMouseAlpha == 0.2 and Readable(ChatFrame4Tab) == 1,
    "Blizzard's tab update dimmed the whisper again")
FlushWindowUpdates()
assert(messageHooks == 0, "chat styling without message tools hooked the message path")
do
    Constants.ChatFrameConstants.MaxChatWindows = 10
    ChatFrame4.isTemporary, ChatFrame4.nativeOpen = nil, false
    ChatFrame11.isTemporary, ChatFrame11.inUse = true, false
    ChatTypeInfo = {}
    module.config.coloredUnreadTabs = true
    module:Refresh()
    FlushWindowUpdates()
    assert(hooksByFrame[ChatFrame1], "primary chat never installed its observer")
    assert(not hooksByFrame[ChatFrame4] and not hooksByFrame[ChatFrame11], "closed slot was hooked")
    CHAT_FRAMES[11] = "ChatFrame11"
    CHAT_FRAMES[4] = "ChatFrame4"
    ChatFrame4.nativeOpen = true
    newWindowHook()
    assert(not hooksByFrame[ChatFrame4], "synchronous hook could enter a permanent pop-out copy")
    ChatFrame11.inUse = true
    ctx.callbacks.UPDATE_CHAT_WINDOWS(module, "UPDATE_CHAT_WINDOWS")
    assert(not hooksByFrame[ChatFrame11], "a native window event hooked inside Blizzard's whisper setup")
    newWindowHook()
    assert(hooksByFrame[ChatFrame11], "the window report missed the open whisper")
    temporaryHook()
    assert(hooksByFrame[ChatFrame11], "first live whisper missed the message observer")
    assert(#messageTicks == 1, "window notifications did not coalesce")
    FlushWindowUpdates()
    assert(hooksByFrame[ChatFrame4] and #messageTicks == 0, "permanent pop-out discovery or idle jobs regressed")
    ChatFrame11.inUse = false
    closedHook(ChatFrame11)
    ChatFrame11.inUse = true
    temporaryHook()
    FlushWindowUpdates()
    assert(#messageTicks == 0, "reusing a whisper slot started recurring work")
    module.config.coloredUnreadTabs = false
    ChatFrame4.isTemporary, ChatFrame4.nativeOpen = true, nil
    Constants.ChatFrameConstants.MaxChatWindows = 1
    module:Refresh()
    FlushWindowUpdates()
end
-- An idle-faded window keeps its faded tab when Blizzard updates the tab's
-- alpha; turning the fade off hands back the window and the Suite minimum.
local fadeTimers = {}
GetTime = function() return 0 end
C_Timer = { After = function(_, callback) fadeTimers[#fadeTimers + 1] = callback end }
module.config.idleSeconds, module.config.idleAlpha = 5, 20
module:Refresh()
GetTime = function() return 10 end
for _, callback in ipairs(fadeTimers) do callback() end
assert(math.abs(ChatFrame4Tab:GetAlpha() - 0.2) < 0.001 and math.abs(ChatFrame4:GetAlpha() - 0.2) < 0.001,
    "the idle fade did not fade the window and its tab")
-- Temporary whisper inputs are outside the Suite fade.
assert(ChatFrame4.editBox:GetAlpha() == 1, "the idle fade touched a temporary input")
-- A temporary whisper box holds a secret tell target: its focus is never
-- followed, only the permanent windows' boxes are (ChatState box reports).
Report("box", "focus", ChatFrame4.editBox)
assert(not module.visuals[ChatFrame4].inputFocused, "a temporary whisper box drove the idle fade")
Report("box", "release", ChatFrame4.editBox)
tabAlphaHook(ChatFrame4)
assert(math.abs(ChatFrame4Tab:GetAlpha() - 0.2) < 0.001, "Blizzard's tab update undid the idle fade")
-- The sidebar sits on the selected whisper window (PlaceSidebar) and fades
-- with it: a line into the hidden primary window leaves it faded, a line
-- into the window it sits on wakes it.
local sidebarFrame = sidebar.sidebarFrame
assert(sidebarFrame.points[1][2] == ChatFrame4 and math.abs(sidebarFrame:GetAlpha() - 0.2) < 0.001,
    "the sidebar did not fade with the window it sits on")
private.Chat.ChatActivity(ChatFrame1)
assert(math.abs(sidebarFrame:GetAlpha() - 0.2) < 0.001,
    "a line into the hidden primary window woke the sidebar of the selected window")
private.Chat.ChatActivity(ChatFrame4)
assert(sidebarFrame:GetAlpha() == 1, "a line into the window the sidebar sits on left it faded")
-- A dock selection moves the sidebar, and its fade, to the selected window.
GENERAL_CHAT_DOCK.selected, SELECTED_CHAT_FRAME = ChatFrame3, ChatFrame3
selectHook()
GetTime = function() return 30 end
for _, callback in ipairs(fadeTimers) do callback() end
assert(sidebarFrame.points[1][2] == ChatFrame3 and math.abs(sidebarFrame:GetAlpha() - 0.2) < 0.001,
    "the sidebar did not fade with the newly selected window")
private.Chat.ChatActivity(ChatFrame4)
assert(math.abs(sidebarFrame:GetAlpha() - 0.2) < 0.001, "the previous window still woke the sidebar")
private.Chat.ChatActivity(ChatFrame3)
assert(sidebarFrame:GetAlpha() == 1, "the newly selected window did not wake the sidebar")
GENERAL_CHAT_DOCK.selected, SELECTED_CHAT_FRAME = ChatFrame4, ChatFrame4
selectHook()
-- Without sidebar and header tools the strip behind the tabs changes its window with the selection, too.
do
    local config, strip = module.config, module.dockStrip
    local sidebarPanel, headerToolbar = config.sidebarPanel, config.headerToolbar
    config.sidebarPanel, config.headerToolbar = false, false
    module:Refresh()
    GENERAL_CHAT_DOCK.selected, SELECTED_CHAT_FRAME = ChatFrame3, ChatFrame3
    selectHook()
    local shown = strip:GetAlpha()
    GetTime = function() return 50 end
    for _, callback in ipairs(fadeTimers) do callback() end
    assert(math.abs(strip:GetAlpha() - 0.2) < 0.001, "the tab strip did not fade with the selected window")
    private.Chat.ChatActivity(ChatFrame4)
    assert(math.abs(strip:GetAlpha() - 0.2) < 0.001, "a line into the previous window woke the tab strip")
    private.Chat.ChatActivity(ChatFrame3)
    assert(strip:GetAlpha() == shown, "a line into the selected window left the tab strip faded")
    GENERAL_CHAT_DOCK.selected, SELECTED_CHAT_FRAME = ChatFrame4, ChatFrame4
    selectHook()
    config.sidebarPanel, config.headerToolbar = sidebarPanel, headerToolbar
end
module.config.idleSeconds = 0
module:Refresh()
assert(Readable(ChatFrame4Tab) == 1 and ChatFrame4Tab.Text.ignoreParent and ChatFrame4:GetAlpha() == 1,
    "turning the fade off kept the window faded")
local speechIcon = sidebar.buttons[3].button
speechIcon.scripts.OnEnter(speechIcon)
assert(module.panelDelegate.shown and module.panelDelegate:GetAttribute("clickbutton") == TextToSpeechButton,
    "the Text to speech icon did not borrow the secure delegate")
do
    local dock = GENERAL_CHAT_DOCK
    local oldFrames, oldSelected = dock.DOCKED_CHAT_FRAMES, dock.selected
    local oldScroll, oldOverflow = dock.scrollFrame, dock.overflowButton
    local oldLeft, oldRight, oldBottom, oldTop = dock.GetLeft, dock.GetRight, dock.GetBottom, dock.GetTop
    local primary = module.visuals[ChatFrame1]
    local oldCopy, oldClock = primary.copyButton, primary.headerClock
    local oldFrameRight, oldFrameTop = ChatFrame1.GetRight, ChatFrame1.GetTop
    local oldDockPoint, oldDockWidth = dock.points, dock.width
    local first, second, third, other = Frame("TestWhisper1"), Frame("TestWhisper2"), Frame("TestWhisper3"), Frame("TestPetLog")
    local function Bounds(frame, left, right, bottom, top)
        function frame:GetLeft() return left end
        function frame:GetRight() return right end
        function frame:GetBottom() return bottom end
        function frame:GetTop() return top end
    end
    for index, frame in ipairs({ first, other, second, third }) do
        frame.isTemporary, frame.isDocked = true, true
        frame.chatType = ({ "WHISPER", "PET_BATTLE_COMBAT_LOG", "BN_WHISPER", "WHISPER" })[index]
        local tab = Frame(frame.name .. "Tab")
        _G[tab.name] = tab
        Bounds(tab, (index - 1) * 60, index * 60, 0, 22)
    end
    dock.DOCKED_CHAT_FRAMES, dock.selected = { ChatFrame1, first, other, second, third }, ChatFrame1
    dock.scrollFrame, dock.overflowButton = Frame(), Frame()
    dock.overflowButton:Hide()
    dock:ClearAllPoints()
    dock:SetPoint("BOTTOMLEFT", ChatFrame1, "TOPLEFT", 0, 0)
    dock:SetWidth(300)
    Bounds(dock, 0, 300, 0, 26)
    function ChatFrame1:GetRight() return 300 end
    function ChatFrame1:GetTop() return 0 end
    dock.overflowButton:SetWidth(18)
    Bounds(dock.scrollFrame, 0, 245, 0, 22)
    local secureCount = #secureButtons
    local function CheckDock(right, overflow)
        dockTabsHook(dock)
        assert(not module.whisperArrows and #secureButtons == secureCount,
            "whisper layout created a second navigation control")
        assert(dock:GetLeft() + dock:GetWidth() == right,
            "whisper dock must use all space up to the next header control")
        assert(dock.overflowButton:IsShown() == overflow, "Suite changed native overflow visibility")
    end
    CheckDock(300, false)
    local copy = Frame()
    Bounds(copy, 215, 261, 1, 20)
    primary.copyButton = copy
    CheckDock(213, false)
    dock.overflowButton:Show()
    CheckDock(213, true)
    local clock = Frame()
    Bounds(clock, 160, 212, 1, 20)
    primary.headerClock = clock
    CheckDock(158, true)
    Bounds(copy, 265, 311, 29, 48)
    clock:Hide()
    CheckDock(300, true)
    local tabX, tabHeight = module.config.tabX, module.config.tabHeight
    module.config.tabX, module.config.tabHeight = -40, 18
    local function DockLeft() return select(4, dock:GetPoint(1)) or 0 end
    dock.GetLeft = DockLeft
    dock.scrollFrame.GetLeft = DockLeft
    CheckDock(300 + module.config.padding - 40, true)
    module.config.tabX, module.config.tabHeight = tabX, tabHeight
    local savedHint, savedGamepad = dock.RightTabHint, S.GamepadUI
    dock.RightTabHint, S.GamepadUI = Frame(), function() return true end
    dock.RightTabHint:SetWidth(32)
    Bounds(copy, 95, 141, 1, 20)
    CheckDock(93, true)
    dock.RightTabHint, S.GamepadUI = savedHint, savedGamepad
    -- Battle.net alone must still leave the native selector clear of Copy.
    dock.DOCKED_CHAT_FRAMES = { ChatFrame1, other, second }
    CheckDock(93, true)
    dock.overflowButton:Hide()
    primary.copyButton = oldCopy
    CheckDock(300, false)
    dock.DOCKED_CHAT_FRAMES, dock.selected = oldFrames, oldSelected
    primary.headerClock = oldClock
    dockTabsHook(dock)
    assert(not module.toolbarDockOwned and dock:GetWidth() == 300, "closing whispers did not release the reserved dock width")
    ChatFrame1.GetRight, ChatFrame1.GetTop = oldFrameRight, oldFrameTop
    dock.points, dock.width = oldDockPoint, oldDockWidth
    dock.scrollFrame, dock.overflowButton = oldScroll, oldOverflow
    dock.GetLeft, dock.GetRight, dock.GetBottom, dock.GetTop = oldLeft, oldRight, oldBottom, oldTop
    for _, frame in ipairs({ first, second, third, other }) do _G[frame.name .. "Tab"] = nil end
end
-- The controller (Suite.lua Stop) clears active before Disable.
module.active = false
module:Disable()
assert(ChatFrame4Tab.Left:GetHeight() == 32 and ChatFrame11Tab.Left:GetHeight() == 32,
    "disabling Chat left a whisper background resized")
assert(#closedTools == 1 and type(closedTools[1]) == "table", "disabling Chat left the saved chat search open")
assert(not module.panelDelegate.shown and not module.panelDelegate.owner and not ctx.callbacks.PLAYER_REGEN_DISABLED,
    "disabling Chat left the secure delegate on the sidebar")
local function Near(alpha, wanted) return math.abs(alpha - wanted) < 0.001 end
assert(ChatFrame4Tab.noMouseAlpha == 0.2 and ChatFrame4Tab.mouseOverAlpha == 0.6
    and Near(ChatFrame4Tab:GetAlpha(), 0.2) and Near(ChromeFade(ChatFrame4, true), 0.6)
    and Near(ChromeFade(ChatFrame4, false), 0.2) and Near(ChromeFade(ChatFrame4, true, "forever"), 0.6)
    and Near(ChromeFade(ChatFrame4, false, "forever"), 0.2) and next(ctx.fields) == nil,
    "disabling Chat did not restore Blizzard's whisper-tab fading")
assert(not module.visuals[ChatFrame1].panel.shown and not module.visuals[ChatFrame2].panel.shown
    and not module.visuals[ChatFrame3].panel.shown and not module.dockStrip.shown)
assert(not module.visuals[ChatFrame1].input.shown)
assert(not module.visuals[ChatFrame1].sidebar.shown)
assert(not sidebar.sidebarFrame.shown and QuickJoinToastButton.alpha == 1 and QuickJoinToastButton.mouse)
assert(ChatFrame1Tab.Text.font[1] == "Fonts/FRIZQT__.TTF" and ChatFrame1Tab.Text.font[2] == 12,
    "disabling Chat did not restore Blizzard's native tab font")
assert(ChatFrame1.Background.shown and ChatFrame1TopLeftTexture.shown
    and ChatFrame1ButtonFrameBackground.shown,
    "disabling chat did not restore Blizzard chrome")
assert(ChatFrame1Tab.Left.alpha == 1 and ChatFrame1Tab.noMouseAlpha == 0.4
    and ChatFrame1Tab.Text.alpha == 1 and ChatFrame1EditBox.Left.alpha == 1
    and CombatLogQuickButtonFrame_CustomTexture.alpha == 1,
    "disabling chat did not restore Blizzard tab/input")
-- The real window painter must match Glass's compact, frameless layout.
-- Keep native message animation off in this chrome-only fixture.
local reportedBefore = #reports
local nativeHeightBeforeImm, nativeWidthBeforeImm = ChatFrame1Tab:GetHeight(), ChatFrame1Tab:GetWidth()
GENERAL_CHAT_DOCK.selected, SELECTED_CHAT_FRAME = ChatFrame1, ChatFrame1
for key, value in pairs(catalogNS.ChatLookPresets[7]) do module.config[key] = value end
module.config.idleSeconds, module.config.messageFading, module.config.coloredUnreadTabs = 0, false, false
module.active = true
module:Enable()
local minimal = module.visuals[ChatFrame1]
module.config.hideNativeButtons = true
module:Refresh()
assert(QuickJoinToastButton.alpha == 0 and not QuickJoinToastButton.mouse and not sidebar.sidebarFrame.shown,
    "minimal chat kept the native buttons or created an unwanted sidebar")
module.config.hideNativeButtons = false
module:Refresh()
assert(QuickJoinToastButton.alpha == 1 and QuickJoinToastButton.mouse,
    "chat button toggle did not restore native ownership")
assert(not minimal.headerRule.shown, "minimal chat retained the full-width separator")
assert(minimal.tabLine.points[1][1] == "TOPLEFT" and minimal.tabLine.height == 1,
    "minimal selected-tab marker is not above its native tab")
assert(ChatFrame1Tab:GetHeight() == 20 and ChatFrame1Tab:GetWidth() == minimal.tabLabel:GetUnboundedStringWidth() + 30,
    "minimal native tabs are not compact")
assert(ChatFrame1Tab.Text.font[1] == "Fonts/FRIZQT__.TTF" and ChatFrame1.font[1] == "Fonts/FRIZQT__.TTF"
    and ChatFrame1.font[2] == 12, "Immersive retained the global condensed font")
assert(minimal.gradientLeft.alpha == 0 and module.dockStrip.alpha == 0, "idle chat retained its dark rectangle")
assert(module.dockStrip.gradient[3].a == 0 and minimal.gradientLeft.gradient[2].a == 0.4,
    "minimal background did not fade black from left to right")
ChromeFade(ChatFrame1, true, "forever")
assert(minimal.gradientLeft.alpha == 1 and module.dockStrip.alpha == 1, "hover did not reveal minimal art")
module:Refresh()
assert(minimal.gradientLeft.alpha == 1, "refresh lost the active hover")
ChromeFade(ChatFrame1, false, "forever")
assert(minimal.gradientLeft.alpha == 0 and module.dockStrip.alpha == 0, "pointer leave kept minimal art")
GENERAL_CHAT_DOCK.selected, SELECTED_CHAT_FRAME = ChatFrame3, ChatFrame3
selectHook()
local secondary = module.visuals[ChatFrame3]
foreverTabAlphas[ChatFrame3Tab] = { 1, 0.4 }
ChromeFade(ChatFrame3, true, "forever")
ChromeFade(ChatFrame1, false, "forever")
assert(secondary.gradientLeft.alpha == 1 and secondary.gradientLeft.shown and not secondary.panel.shown
    and module.dockStrip.alpha == 1,
    "hover in the selected secondary window did not retain its dock background")
GENERAL_CHAT_DOCK.selected, SELECTED_CHAT_FRAME = ChatFrame1, ChatFrame1
selectHook()
assert(module.dockStrip.alpha == 0, "tab selection retained the old window's background")
ChromeFade(ChatFrame3, false, "forever")
assert(secondary.gradientLeft.alpha == 0 and not secondary.gradientLeft.shown and not secondary.gradientRight.shown
    and not secondary.panel.shown, "idle minimalChrome did not hide chat background textures")
for key, value in pairs(catalogNS.ChatLookPresets[2]) do module.config[key] = value end
module:Refresh()
assert(minimal.headerRule.shown and minimal.panel.alpha == 1 and minimal.panel.shown and module.dockStrip.alpha == 1,
    "normal look did not restore its panel and separator")
assert(ChatFrame1.font[1] == globalFont and ChatFrame1Tab.Text.font[1] == globalFont,
    "leaving Immersive retained its native font override")
assert(ChatFrame1Tab:GetHeight() == nativeHeightBeforeImm and ChatFrame1Tab:GetWidth() == nativeWidthBeforeImm,
    "normal preset did not restore pre-Immersive native dimensions")
assert(minimal.tabLine.points[1][1] == "BOTTOMLEFT" and minimal.tabLine.height == 2,
    "normal look retained the minimal tab marker")
assert(module.dockStrip.gradient[2].a == module.dockStrip.gradient[3].a
    and module.dockStrip.gradient[3].a == math.min(100, module.config.panelAlpha + 12) / 100,
    "normal look retained the transparent dock gradient")
-- Exercise an already visible window, without rebuilding it or reloading the UI.
do
    for _, name in ipairs({ "midnight", "foreverGlass", "cleanModern", "modernUI2010", "midnightDark" }) do
        assert(catalogNS.SuiteLooks.ApplyToConfig("chat", module.config, name), "Chat did not adopt " .. name)
        module:Refresh()
        local function CheckPaint(texture, color, alpha)
            local r, g, b = S.RGB(color)
            local paint = texture.color
            assert(paint[1] == r and paint[2] == g and paint[3] == b and paint[4] == alpha / 100, "stale Chat paint for " .. name)
        end
        CheckPaint(minimal.panel, module.config.panelColor, module.config.panelAlpha)
        CheckPaint(minimal.headerRule, module.config.accentColor, module.config.accentAlpha)
        if name == "modernUI2010" then
            assert(module.config.accentColor == "1785d1" and module.config.borderColor == "000000")
        end
    end
end
do
    local saved = {}
    for key, value in pairs(module.config) do saved[key] = value end
    for key, value in pairs(catalogNS.ChatLookPresets[9]) do module.config[key] = value end
    module.config.windowHeight, module.config.lockWindowSize, module.config.toolbarLocked = 142, true, true
    local thumb = {}
    ChatFrame1.ScrollBar = { Track = { Thumb = thumb } }
    local previousCVar, previousUtil = C_CVar, ChatFrameUtil
    NS.Client.isForever = true
    ChatFrameUtil = { AddMessageEventFilter = function() end, RemoveMessageEventFilter = function() end }
    C_CVar = { GetCVar = function() return "none" end }
    module:Refresh()
    local tools = module.toolbar
    assert(tools:IsShown() and tools.alpha == 1 and #tools.social == 3)
    assert(minimal.caption.firstTextFont and minimal.caption.firstTextFont[2] == 10,
        "Modern RPG set the Chat caption before applying its font")
    assert(minimal.caption.value == "Chat" and minimal.caption.shown and minimal.headerRule.shown)
    assert(minimal.thumb.shown and minimal.thumb.points[1][2] == thumb)
    assert(minimal.panel.points[1][5] == 52 and minimal.headerRule.points[1][5] == 5)
    assert(tools.buttons[2].action == "search" and tools.buttons[4].symbol.atlas == "GM-icon-settings")
    assert(tools.buttons[1]:IsShown() and not tools.buttons[3]:IsShown())
    local search = tools.buttons[2]
    local opened, previous = false, module.OpenHistory
    module.OpenHistory = function(_, whispers) opened = whispers == false end
    search.scripts.OnClick(search)
    module.OpenHistory = previous
    assert(opened)
    ChromeFade(ChatFrame1, false, "forever")
    assert(tools.alpha == 1 and minimal.panel.alpha == 1, "idle hid the RPG toolbar")
    module.config.windowHeight, module.config.tabHeight, module.config.tabFontSize = 96, 20, 11
    module:Refresh()
    for _, frame in ipairs({ ChatFrame1, ChatFrame2 }) do
        local v = module.visuals[frame]
        local left, right = v.tabLine.points[1], v.tabLine.points[2]
        assert(left[1] == "TOPLEFT" and left[2] == v.tabLabel and left[3] == "BOTTOMLEFT" and left[5] <= -3
            and right[1] == "TOPRIGHT" and right[2] == v.tabLabel and right[3] == "BOTTOMRIGHT"
            and right[5] == left[5] and v.tabLine.height == 1, "Wayfarer underline crosses the native tab title")
    end
    assert(minimal.panel.points[1][5] == 30 and tools.buttons[2] == search)
    module.config.windowHeight = 80
    module:Refresh()
    assert(minimal.panel.points[1][5] == 30 and tools.buttons[2] == search)
    -- "Use class color for sidebar icons" colors the sidebar alone, never the header's icons, on or switched off again.
    for _, classColor in ipairs({ true, false }) do
        module.config.sidebarPanel, module.config.sidebarClassColor = classColor, classColor
        module:Refresh()
        if classColor then assert(math.abs(minimal.buttons[1].glyph.color[1] - 0.2) < 0.01) end
        for _, entry in ipairs(tools.social) do
            local icon, glyph = entry.button, entry.glyph
            local rest = table.concat(glyph.color, " ")
            for _, fighting in ipairs({ false, true }) do
                inCombat = fighting
                icon.scripts.OnEnter(icon)
                assert(math.abs(glyph.color[1] - 0.2) > 0.01 and math.abs(entry.highlight.color[1] - 0.2) > 0.01,
                    "a header icon took the sidebar's class color under the pointer")
                if fighting then icon.scripts.OnLeave(icon) else module.panelDelegate.scripts.OnLeave(module.panelDelegate) end
                assert(table.concat(glyph.color, " ") == rest, "a header icon looks different after the pointer left it")
            end
            inCombat = false
        end
    end
    do
        ctx:CheckFriendEvents(true)
        local old, friends = minimal.friendCount.value, BNGetNumFriends
        BNGetNumFriends = function() return 5, 4 end
        inCombat = true
        ctx.callbacks.FRIENDLIST_UPDATE(module, "FRIENDLIST_UPDATE")
        inCombat = false
        assert(tools.social[1].count.value == "6" and minimal.friendCount.value == old,
            "a header-only friends event must update only the social header")
        BNGetNumFriends = friends
        ctx.callbacks.FRIENDLIST_UPDATE(module, "FRIENDLIST_UPDATE")
    end
    do
        local native, friends = QuickJoinToastButton, BNGetNumFriends
        QuickJoinToastButton, module.config.sidebarPanel = nil, true
        module:Refresh()
        assert(not minimal.buttons[1].button:IsShown() and tools.social[1].button:IsShown(),
            "missing Quick Join must hide only the sidebar button")
        ctx:CheckFriendEvents(true)
        local old = minimal.friendCount.value
        BNGetNumFriends = function() return 5, 4 end
        inCombat = true
        ctx.callbacks.FRIENDLIST_UPDATE(module, "FRIENDLIST_UPDATE")
        inCombat = false
        assert(tools.social[1].count.value == "6" and minimal.friendCount.value == old,
            "the visible header must update independently of missing Quick Join")
        QuickJoinToastButton, BNGetNumFriends, module.config.sidebarPanel = native, friends, false
        module:Refresh()
    end
    -- The three header icons keep hover-only tools awake, on the icon itself (combat) and on its secure delegate.
    module.config.toolbarHoverOnly = true
    module:Refresh()
    local settings = tools.buttons[4]
    local function Awake(alpha, count, label)
        assert(tools.alpha == alpha and (module.toolbarHoverCount or 0) == count, label)
    end
    Awake(0, 0, "hover-only tools show without a pointer")
    minimal.buttons[1].button.scripts.OnEnter(minimal.buttons[1].button)
    Awake(0, 0, "a sidebar button counted as a header tool")
    minimal.buttons[1].button.scripts.OnLeave(minimal.buttons[1].button)
    for _, entry in ipairs(tools.social) do
        local icon = entry.button
        for _, fighting in ipairs({ false, true }) do
            inCombat = fighting
            settings.scripts.OnEnter(settings)
            icon.scripts.OnLeave(icon)
            Awake(1, 1, "an icon the pointer never entered ended another tool's hover")
            settings.scripts.OnLeave(settings)
            icon.scripts.OnEnter(icon)
            Awake(1, 1, "a header icon left the hover-only tools invisible")
            local cover = not fighting and module.panelDelegate
            if cover then
                assert(cover.owner == icon)
                cover.mouseOver = true
                icon.scripts.OnLeave(icon)
                Awake(1, 1, "moving onto the icon's own delegate hid the tools")
                cover.mouseOver = false
                cover.scripts.OnLeave(cover)
            else
                icon.scripts.OnLeave(icon)
            end
            Awake(0, 0, "leaving a header icon kept the tools awake")
        end
    end
    local icon = tools.social[1].button
    icon.scripts.OnEnter(icon)
    module.config.separateHeader = false
    inCombat = false
    module:Refresh()
    Awake(0, 0, "a header icon that went away with its header kept the tools awake")
    module.config.separateHeader = true
    module:Refresh()
    icon.scripts.OnEnter(icon)
    module.config.headerToolbar = false
    module:Refresh()
    module.config.headerToolbar = true
    module:Refresh()
    Awake(0, 0, "switching the header off kept a hover")
    icon.scripts.OnEnter(icon)
    Awake(1, 1, "a header icon stayed deaf after the header came back")
    module.panelDelegate.scripts.OnLeave(module.panelDelegate)
    module.config.toolbarHoverOnly = false
    module:Refresh()
    module.config.separateHeader = false
    module:Refresh()
    assert(not minimal.caption.shown and not minimal.thumb.shown and not tools.social[1].button:IsShown())
    assert(search.action == "copy" and tools.buttons[3]:IsShown())
    module.config = saved
    ChatFrame1.ScrollBar = nil
    module:Refresh()
    C_CVar, ChatFrameUtil = previousCVar, previousUtil
    NS.Client.isForever = false
end
module.active = false
module:Disable()
assert(#reports == reportedBefore, "minimal window lifecycle reported an error: " .. tostring(reports[reportedBefore + 1]))
-- Header clock: native localized time, one minute deadline and no hidden work.
do
    local task, reads = nil, 0
    local nativeTimestamps, beforeTimestamps = "[%H:%M]", nil
    function ctx:CVar(key, value)
        assert(key == "showTimestamps" and value == "none")
        beforeTimestamps = beforeTimestamps or nativeTimestamps
        nativeTimestamps = value
    end
    S.RestoreCVar = function(owner, key)
        assert(owner == "chat")
        if key ~= "showTimestamps" then return end
        if beforeTimestamps then nativeTimestamps, beforeTimestamps = beforeTimestamps, nil end
    end
    TIME_TWELVEHOURAM, TIME_TWELVEHOURPM = "%d:%02d AM", "%d:%02d PM"
    S.ReadInfoSource = function(key)
        reads = reads + 1
        if key == "clockTime" then return 9, 28 end
        if key == "clockStamp" then return 125 end
    end
    S.NextMinute = function(realm, computer)
        assert(realm and not computer, "a realm clock waits for the computer's minute")
        return 55
    end
    S.ScheduleDataTick = function(owner, delay, callback)
        assert(owner == "chat-header-clock")
        task = { delay = delay, callback = callback }
        function task:Cancel() self.cancelled = true end
        return task
    end
    module.config.headerClock, module.config.headerClock24Hour = true, false
    module.config.hideNativeTimestamps = true
    module.active = true
    ChatFrame1:Show()
    -- A refused tab font must fall back (S.SetFont), or SetText raises "Font not set".
    local fontSetter, fonted = S.SetFont, {}
    S.SetFont = function(fontString, ...)
        fonted[fontString] = true
        return fontSetter(fontString, ...)
    end
    module:Enable()
    S.SetFont = fontSetter
    assert(#reports == reportedBefore, "header clock styling raised: " .. tostring(reports[#reports]))
    local clock = module.visuals[ChatFrame1].headerClock
    assert(fonted[clock], "the header clock set its font without the fallback setter")
    assert(clock:IsShown() and clock:GetText() == "9:28 AM" and task.delay == 55)
    assert(nativeTimestamps == "none", "native message timestamps remain beside the header clock")
    assert(clock.shadowOffset[1] == 1 and clock.shadowOffset[2] == -1)
    assert(private.Chat.ClockText(module.config, 0, 0) == "12:00 AM")
    assert(private.Chat.ClockText(module.config, 12, 0) == "12:00 PM")
    module.config.headerClock24Hour = true
    private.Chat.RefreshClocks()
    assert(clock:GetText() == "09:28")
    private.Chat.ApplyClock(module.visuals[ChatFrame1], ChatFrame1, module.config, 0)
    assert(clock:GetText() == "09:28", "restyling a visible window cleared its clock")
    assert(clock.points[1][5] > 0, "header clock overlaps messages without a tab-strip background")
    newWindowHook()
    assert(clock:GetText() == "09:28" and not task.cancelled, "new window did not refresh the clock")
    -- Hidden windows keep their minute tick: a window shown again by a tab
    -- switch shows the current time without a Show hook on Blizzard's frame.
    for frame in pairs(module.visuals) do frame:Hide() end
    S.ReadInfoSource = function(key)
        reads = reads + 1
        if key == "clockTime" then return 9, 29 end
        if key == "clockStamp" then return 125 end
    end
    private.Chat.RefreshClocks()
    assert(not task.cancelled and clock:GetText() == "09:29", "a hidden window's clock fell behind")
    ChatFrame1:Show()
    assert(not ChatFrame1.hooks, "the header clock hooked Blizzard's chat frame")
    module.config.headerClock = false
    module:Refresh()
    assert(not clock:IsShown() and task.cancelled, "disabled header clock kept painting")
    module.active = false
    module:Disable()
    assert(nativeTimestamps == "[%H:%M]", "disabling chat did not restore native timestamps")
end
-- The header clock waits for the minute of the clock it shows (the real DataSources.lua): the realm is at second 5, the
-- computer at second 50.
do
    local delay
    local label = { SetText = function(self, text) self.text = text end }
    local G = setmetatable({ GetTime = function() return 0 end, GetServerTime = function() return 125 end, GetGameTime = function() return 9, 28 end,
        date = function(format) return os.date("!" .. format, 1700000090) end }, { __index = _G })
    local suite = { Finite = function(v) return type(v) == "number" end, Public = function() return true end }
    local config = { headerClock = true, headerClock24Hour = true, headerClockLocalTime = true }
    local P = { NS = { IsSecret = function() return false end }, Suite = suite,
        Chat = { M = { active = true, config = config, visuals = { { headerClock = label } } } } }
    setfenv(assert(loadfile(root .. "/MSUF_Suite_Modules/DataSources.lua")), G)("MSUF_Suite_Modules", P)
    suite.ScheduleDataTick = function(_, wait) delay = wait; return { Cancel = function() end } end
    setfenv(assert(loadfile(root .. "/MSUF_Suite_Chat/HeaderClock.lua")), G)("MSUF_Suite_Chat", P)
    P.Chat.RefreshClocks()
    assert(label.text == "22:14" and delay == 10, "the local header clock waits " .. tostring(delay) .. " s for its next minute")
    config.headerClockLocalTime = false
    P.Chat.RefreshClocks()
    assert(label.text == "09:28" and delay == 55, "the realm header clock waits " .. tostring(delay) .. " s for its next minute")
end
-- Disabling Chat must hide shaped tab and input outline rings as well as fills.
do
    local prevShape, prevSkin = NS.Shape, NS.Skin
    local geo = { path = "rounded.tga", slice = { 4, 4, 4, 4 }, border = { path = "ring.tga", slice = { 4, 4, 4, 4 } } }
    NS.Shape = {
        Family = function() return "rounded" end,
        Strength = function() return 2 end,
        Size = function() return 2 end,
        Lean = function() return 1 end,
        IsExplicit = function() return true end,
    }
    NS.Skin = {
        GetWindowShape = function() return geo end,
        GetOwnedControlGeometry = function() return geo end,
        ShapeOwnedTexture = function(tex, g) tex.shapeGeometry = g end,
        MaskOwnedWindow = function(_, mask, g) return { active = g ~= nil, geometry = g } end,
        PaintRoundedWindowOutline = function(frame, art) return art or Frame("RoundedOutline") end,
    }
    local prevTabInd, prevTabPanel, prevTabBorder, prevInputPanel, prevInputAlpha, prevBorderSize, prevBorderAlpha =
        module.config.tabIndividualPanels, module.config.tabPanel, module.config.tabBorderSize,
        module.config.inputPanel, module.config.inputAlpha, module.config.borderSize, module.config.borderAlpha
    module.config.tabIndividualPanels, module.config.tabPanel, module.config.tabBorderSize = true, true, 2
    module.config.inputPanel, module.config.inputAlpha, module.config.borderSize, module.config.borderAlpha = true, 80, 2, 80
    ChatFrame1EditBox:SetFocus()
    module.active = true
    module:Enable()
    local vis = module.visuals[ChatFrame1]
    assert(vis and vis.tabEdges and vis.tabEdges.ring and vis.tabEdges.ring:IsShown(),
        "rounded tab outline ring must show when Chat is enabled")
    assert(vis.inputEdges and vis.inputEdges.ring and vis.inputEdges.ring:IsShown(),
        "rounded input outline ring must show while typing")
    ChatFrame1EditBox:ClearFocus()
    Report("box", "release", ChatFrame1EditBox)
    assert(not vis.input:IsShown() and not vis.inputEdges.ring:IsShown(), "idle rounded input stayed visible")
    ChatFrame1EditBox:SetFocus()
    Report("box", "focus", ChatFrame1EditBox)
    assert(vis.input:IsShown() and vis.inputEdges.ring:IsShown(), "rounded input did not return on focus")
    module.active = false
    module:Disable()
    assert(not vis.tabEdges.ring:IsShown(), "disabling Chat left the shaped tab outline ring shown")
    assert(not vis.inputEdges.ring:IsShown(), "disabling Chat left the shaped input outline ring shown")
    module.active = true
    module:Enable()
    assert(vis.tabEdges.ring:IsShown() and vis.inputEdges.ring:IsShown(),
        "re-enabling Chat did not repaint shaped tab and input outline rings")
    -- Releasing chat while focused must discard the previous session's fallback.
    local hasFocus = ChatFrame1EditBox.HasFocus
    module.active = false
    module:Disable()
    ChatFrame1EditBox:ClearFocus()
    ChatFrame1EditBox.HasFocus = function() return "secret" end
    module.active = true
    module:Enable()
    assert(not vis.input:IsShown() and not vis.inputEdges.ring:IsShown(), "stale focus survived disable")
    inCombat, lockdown = true, true
    Report("box", "focus", ChatFrame1EditBox)
    assert(vis.input:IsShown() and vis.inputEdges.ring:IsShown(), "focus event lost during lockdown")
    local writes, original = 0, {}
    local function CountWrites(texture)
        local set = texture.SetShown
        original[texture] = set
        texture.SetShown = function(self, value)
            writes = writes + 1
            return set(self, value)
        end
    end
    CountWrites(vis.input)
    CountWrites(vis.inputEdges.ring)
    for i = 1, 4 do CountWrites(vis.inputEdges[i]) end
    Report("box", "release", ChatFrame1EditBox)
    assert(not vis.input:IsShown() and not vis.inputEdges.ring:IsShown(), "secret release left rounded input")
    assert(writes == 2, "rounded input release touched inactive edges: " .. writes)
    local beforeHide = writes
    Report("box", "hide", ChatFrame1EditBox)
    assert(writes == beforeHide, "hide repeated the release paint")
    Report("box", "focus", ChatFrame1EditBox)
    assert(writes == beforeHide + 2, "rounded input focus touched inactive edges")
    for texture, set in pairs(original) do texture.SetShown = set end
    inCombat, lockdown = false, false
    ChatFrame1EditBox.HasFocus = hasFocus
    module.active = false
    module:Disable()
    ChatFrame1EditBox:ClearFocus()
    module.config.tabIndividualPanels, module.config.tabPanel, module.config.tabBorderSize = prevTabInd, prevTabPanel, prevTabBorder
    module.config.inputPanel, module.config.inputAlpha, module.config.borderSize, module.config.borderAlpha =
        prevInputPanel, prevInputAlpha, prevBorderSize, prevBorderAlpha
    NS.Shape, NS.Skin = prevShape, prevSkin
end
-- Every runtime file starts with the shared private-table header, and
-- Suite-created regions go through the shared S.CreateTexture/S.CreateFontString.
for i = 2, #CHAT_FILES do
    local file = CHAT_FILES[i]
    local sourceFile = assert(io.open(root .. "/MSUF_Suite_Chat/" .. file, "rb"))
    local source = sourceFile:read("*a"):gsub("\r", "")
    sourceFile:close()
    local first, _, third = source:match("^([^\n]*)\n([^\n]*)\n([^\n]*)\n")
    assert(first == "local _, P = ...", file .. " does not start with the Chat file header")
    if file == "Shared.lua" then
        assert(source:find("\nlocal C = {}\nP.Chat = C\n", 1, true), "Shared.lua does not create P.Chat")
    else
        assert(file == "Comfort.lua" or file == "Messenger.lua" or third == "local C = P.Chat",
            file .. " does not read P.Chat in its header")
    end
    assert(not source:find(":CreateTexture%(") and not source:find(":CreateFontString%("),
        file .. " creates regions without S.CreateTexture/S.CreateFontString")
    -- Retail and WoW Forever always have the APIs, widget methods and frames
    -- Chat calls (GameTooltip, the chat templates' tab, Text and editBox),
    -- and the FCF_* hook targets exist at login on both clients.
    source = source:gsub("%-%-[^\n]*", "")
    local guarded = source:match("type%(([^)]*)%)%s*[~=]=%s*\"function\"") or source:match("([%w_]+%.GetName) and")
        or source:match("if not (_G%.GameTooltip)") or source:match("if (_G%.GameTooltip) then")
        or source:match("(NUM_CHAT_WINDOWS)") or source:match("(GetFontString)")
    assert(not guarded, file .. " guards " .. tostring(guarded) .. " as if a client lacked it")
    assert(file == "Controller.lua" or file == "Comfort.lua" or file == "Messenger.lua" or not source:find("S.Install(", 1, true),
        file .. " installs the module")
end
print("Chat styling, whisper tab and joined dock regression, native font restore and event-only refresh passed")
