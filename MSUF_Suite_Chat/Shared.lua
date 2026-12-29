local _, P = ...
local NS, S = P.NS, P.Suite
local IN_COMBAT = { inCombat = true }
-- Native chat styling. The Chat files share the private table below and load
-- in TOC order, with Controller installing M. Native chrome updates when
-- windows, tabs or settings change. Optional message tools and speech bubbles
-- process their own events only while enabled. Changes to Blizzard frames go
-- through the module context, so Disable hands back exactly what it changed.
local C = {}
P.Chat = C
local M = {
    visuals = setmetatable({}, { __mode = "k" }), tabs = setmetatable({}, { __mode = "k" }),
}
C.M = M
local WHITE = "Interface\\Buttons\\WHITE8X8"
-- Blizzard's FloatingBorderedFrame parts, shared by every chat window and by
-- its button frame: Background is a parent key, the border textures carry
-- the frame's name.
local BORDERED_PARTS = {
    "Background", "TopLeftTexture", "BottomLeftTexture", "TopRightTexture",
    "BottomRightTexture", "LeftTexture", "RightTexture", "TopTexture", "BottomTexture",
}
local RGB, Finite = S.RGB, S.Finite

-- HasFocus can return a secret boolean. Focus hooks keep the last known
-- state available when the native query is restricted.
function C.OwnFocus(frame)
    local focused = frame.editBox:HasFocus()
    local visual = M.visuals[frame]
    if S.Public(focused) then
        if visual then visual.inputFocused = focused end
        return focused
    end
    return visual ~= nil and visual.inputFocused == true
end

-- In Classic chat mode the General box can edit the selected dock tab.
function C.InputHasFocus(frame)
    if C.OwnFocus(frame) then return true end
    local primary = ChatFrame1
    if primary ~= frame and frame == C.DockSelection() then
        local docked, mainDocked = frame.isDocked, primary.isDocked
        if S.Public(docked) and docked and S.Public(mainDocked) and mainDocked then return C.OwnFocus(primary) end
    end
    return false
end

function C.ChatInUse(visual, focused)
    if visual.hovered or visual.toolbarHovered then return true end
    if focused ~= nil then return focused end
    return C.InputHasFocus(visual.frame)
end

-- Idle fading must not take ownership of chrome that hover already controls.
function C.HoverChrome(visual)
    return M.config.minimalChrome or M.config.compactChat and visual and visual.frame ~= ChatFrame2
end

-- Cold presentation can use the reload's unlocked frame. Chat actions
-- and combat event handlers continue to use the unit combat flag.
function C.LayoutLocked()
    if NS.startingBeforeLockdown then return NS.IsCombatLocked() end
    return NS.InCombat()
end

-- Hides (own) or restores a bordered frame's chrome through the context.
function C.OwnBorderedParts(context, frame, own)
    local name = frame:GetName()
    for i = 1, #BORDERED_PARTS do
        local suffix = BORDERED_PARTS[i]
        local texture = frame[suffix] or _G[name .. suffix]
        if texture then
            if own then
                context:Property(texture, "IsShown", "SetShown", false)
            else
                context:RestoreProperty(texture, "SetShown")
            end
        end
    end
end

function S.ChatCanCreateTab()
    return not NS.InCombat() and FCF_CanOpenNewWindow()
end

-- Blizzard opens and closes its chat windows only from a secure click. Run
-- from Suite code, FCF_OpenNewWindow and FCF_PopInWindow would leave the last
-- used edit box and the windows' channel lists tainted: replies and channel
-- lines then fail in dungeons and raids until a reload. This macro opens the
-- menu of Blizzard's General tab, which creates a tab and asks for its name.
S.ChatTabMenuMacro = "/click ChatFrame1Tab RightButton"

local function FilterPanel()
    local panel = ChatConfigFrame
    if panel and not NS.Safety.IsForbidden(panel) then return panel end
end

function C.RefreshTabFilters(selectedClosed)
    if not S.CanOpenNativeWindow() then return end
    local panel = FilterPanel()
    if not panel or not panel:IsShown() then return end
    local manager = panel.ChatTabManager
    if selectedClosed then manager:UpdateSelection(DEFAULT_CHAT_FRAME:GetID()) end
    manager:UpdateTabDisplay()
end

-- Chat moves frames (a geometry module), so a listener waits for the end of
-- combat unless it is registered here (the context's allowCombat). These
-- handlers touch only text, sounds and speech bubbles, never a protected
-- frame.
function C.ListenInCombat(context, event, callback)
    context:Event(event, callback, IN_COMBAT)
end

function C.Fill(owner, layer)
    local texture = S.CreateTexture(owner, nil, layer)
    texture:SetTexture(WHITE)
    return texture
end

-- Suite fills a Shapes geometry slices (C.ShapeFill) take colour on their vertices, so the shape stays.
local sliced = setmetatable({}, { __mode = "k" })
function C.Color(texture, r, g, b, alpha)
    if sliced[texture] then texture:SetVertexColor(r, g, b, alpha) else texture:SetColorTexture(r, g, b, alpha) end
end

function C.Tint(texture, hex, alpha)
    local r, g, b = RGB(hex)
    C.Color(texture, r, g, b, alpha / 100)
end

-- Slices a Suite fill to a Skin geometry (C.PanelShape, C.ControlShape; edge: its 1 px outline) once per geometry,
-- nil gives it back square. A change leaves it clear for the caller's next colour; true when it changed.
function C.ShapeFill(texture, geometry, edge)
    if sliced[texture] == geometry then return false end
    sliced[texture] = geometry
    NS.Skin.ShapeOwnedTexture(texture, geometry, edge)
    if geometry then texture:SetVertexColor(0, 0, 0, 0) else texture:SetColorTexture(0, 0, 0, 0) end
    return true
end

local INPUT_SHAPES = { [2] = "square", [3] = "rounded", [4] = "slanted" }

-- The Skin round panel (panelRound, a legacy key of the chat target) rounds a plain fill without a border only.
function C.RoundPanel(c)
    return c.panelRound and not c.panelGradient and c.borderSize == 0 and (c.panelTexture or "") == ""
end

-- The chat's family in the chat settings `c`: its own Shape, else square while the Skin draws its round panel, so its
-- users keep today's square controls, else the global family.
local function Family(c)
    local Shape = NS.Shape
    if C.RoundPanel(c) and (c.uiShape == 1 or not c.uiShape and not Shape.IsExplicit("chat")) then return "square" end
    return Shape.Family("chat", c.uiShape)
end

-- The chat's family (settings `c`, live or the menu sample's) as a Skin window shape (most: corners at most that
-- many px) or control shape; nil while square. `override` (inputShape choice index) overrides the control's family.
function C.PanelShape(most, c)
    local Shape = NS.Shape
    local family = Family(c)
    if family == "square" then return nil end
    local size = c.uiShape and Shape.Strength(family) or Shape.Size("chat")
    return NS.Skin.GetWindowShape(family, size, Shape.Lean("chat"), most)
end

function C.ControlShape(height, c, override)
    local family = INPUT_SHAPES[override] or Family(c)
    if family == "square" or not S.Finite(height) or height <= 0 then return nil end
    return NS.Skin.GetOwnedControlGeometry(height, family, NS.Shape.Lean("chat"))
end

-- A class token's color as "rrggbb", or nil while the token or its color is
-- unreadable. Shared by the sidebar icons and the group-name coloring.
function C.ClassHex(token)
    if not S.Public(token) then return end
    local r, g, b = S.ClassRGB(token)
    if not (Finite(r) and Finite(g) and Finite(b)) then return end
    return string.format("%02x%02x%02x", math.floor(r * 255 + 0.5),
        math.floor(g * 255 + 0.5), math.floor(b * 255 + 0.5))
end

-- Both clients compare ERR_FRIEND_ONLINE_SS verbatim for whisper routing.
-- Wait for SYSTEM delivery. Index the local guild roster lazily, never on a
-- chat tick or a presence change. A short name must identify just one member.
local guildClasses, guildCount, guildRequested
function C.ClearGuildClasses()
    guildClasses, guildCount, guildRequested = nil, nil, nil
end

-- Like Blizzard_Calendar, warm a missing roster once when the feature starts.
function C.WarmGuildRoster()
    if guildRequested then return end
    local joined = IsInGuild()
    if not S.Public(joined) or not joined then return end
    local total = GetNumGuildMembers()
    if Finite(total) and total == 0 then
        guildRequested = true
        C_GuildInfo.GuildRoster()
    end
end

local function GuildClass(target)
    local total = GetNumGuildMembers()
    if not Finite(total) or total < 1 then return end
    if not guildClasses or total ~= guildCount then
        local classes = {}
        for i = 1, total do
            local full, _, _, _, _, _, _, _, _, _, token = GetGuildRosterInfo(i)
            full = S.PublicText(full)
            if full then
                local short = full:match("^[^-]+")
                local class = S.PublicText(token) or false
                if full ~= short then classes[full] = class end
                if short then
                    if classes[short] == nil then classes[short] = class else classes[short] = false end
                end
            end
        end
        guildClasses, guildCount = classes, total
    end
    return guildClasses[target]
end

function C.ColorOnlineName(text)
    local target, start, label, finish = text:match("|Hplayer:([^|:]+)|h%[()([^|%]]+)()%]|h")
    if not target or not S.PublicText(ERR_FRIEND_ONLINE_SS)
        or ERR_FRIEND_ONLINE_SS:format(target, label) ~= text then return text end
    local class = GuildClass(target)
    local hex = class and C.ClassHex(class)
    if not hex then return text end
    return text:sub(1, start - 1) .. "|cff" .. hex .. label .. "|r" .. text:sub(finish)
end

function C.ShowTooltip(owner, text)
    if NS.Safety.IsForbidden(GameTooltip) then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(text)
    GameTooltip:Show()
end

-- The shared tooltip is hidden only while owner still owns it.
function C.HideTooltip(owner)
    NS.Safety.HideOwnedTooltip(owner)
end

-- Blizzard_CombatLog gives only the combat log window (ChatFrame2) its
-- filter row, the same field Blizzard's own chat layout reads.
local function CombatLogBar(frame)
    return frame.CombatLogQuickButtonFrame
end
C.CombatLogBar = CombatLogBar

-- Height of the tab strip above a window: the combat log filter row joins it.
-- Keep the dock's native tabs above the framed tool area. The message
-- viewport itself stays free, including when a docked tab replaces ChatFrame1.
function C.SeparateHeight(config)
    if not config.headerToolbar or not config.separateHeader then return 0 end
    return config.lockWindowSize and config.windowHeight and config.windowHeight < 100 and 30 or 52
end

C.COPY_WIDTH, C.COPY_HEIGHT = 46, 19
local COPY_RIGHT = 4

-- Keep Copy relative to the window, independent of the dock's final lift.
local function SeparateCopyTop(c, height)
    local y = height + 4 + (c.tabHeight or 24) + (c.tabPanelGap or 0) - 3 + (c.copyButtonY or 0)
    return y > 0 and math.max(y, height + C.COPY_HEIGHT + 2) or y
end

function C.PlaceCopyButton(button, frame, c, top, docked)
    local y
    if c.headerToolbar and c.separateHeader and docked then
        y = SeparateCopyTop(c, C.SeparateHeight(c))
    else
        y = math.max(21, top) - 3 + (c.copyButtonY or 0)
    end
    button:ClearAllPoints()
    button:SetPoint("TOPRIGHT", frame, "TOPRIGHT", (c.copyButtonX or 0) - COPY_RIGHT, y)
end

function C.DockLift(config)
    local height = C.SeparateHeight(config)
    if height == 0 then return 0 end
    local lift = height + 4
    if config.copyMessages and (config.copyButtonX or 0) - COPY_RIGHT - C.COPY_WIDTH < (config.tabX or 0) + 2 then
        -- Static tabs never shrink. Clear Copy vertically, including the native 32px tab hit area.
        local y = SeparateCopyTop(config, height)
        local offset = config.tabY or 0
        local row = lift + offset
        if y + 3 > row and y - C.COPY_HEIGHT < row + 3 + math.max(32, config.tabHeight or 24) + 2 then
            lift = y + 3 - offset
        end
    end
    return lift
end
S.ChatHeaderLift = C.DockLift

function C.HeaderTop(config, frame, preview, forInput)
    local tools = config.headerToolbar and (preview or frame == ChatFrame1 or frame.isDocked)
    if not config.tabPanel and not tools then return config.hideTabArt and 0 or config.padding end
    local top = (config.tabHeight or 24) + (config.tabPanelGap or 0)
    if tools and config.separateHeader then
        top = top + C.DockLift(config)
    elseif tools and C.ToolbarWrap(config, frame) then
        top = top + 24
    end
    local quickBar = CombatLogBar(frame)
    if quickBar then
        local height = quickBar:GetHeight()
        if Finite(height) and height > 0 then top = top + height + 3 end
    end
    -- Copy can clear the tabs but still occupy the upper input's default anchor.
    if forInput and tools and config.separateHeader and config.copyMessages then
        top = math.max(top, SeparateCopyTop(config, C.SeparateHeight(config)))
    end
    return top
end

-- The docked window whose tab is selected; GENERAL_CHAT_DOCK exists from the
-- start on both clients (FloatingChatFrame.xml).
function C.DockSelection()
    return _G.GENERAL_CHAT_DOCK.selected or _G.SELECTED_DOCK_FRAME
end
