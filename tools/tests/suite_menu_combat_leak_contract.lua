-- Closed Suite Options pages must not leak events, skin registry listeners, or
-- OnUpdate scripts into combat, and ChatState must ignore combat clicks outside chat.
local root = assert(arg[1]):gsub("\\", "/"):gsub("/$", "")
local flavor = arg[2] or "Mainline"
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local MW = assert(loadfile(Support.HostRoot(root) .. "/tools/tests/menu_core_world.lua"))()
local P, mw = Support.MenuOptions(root, flavor)
local M, world = mw.M, mw.world
local widgets = world.widgets
local Suite, runtime = mw.env.MSUFSuite, M.MenuRuntime
local skin = {}

local checks = 0
local function Check(ok, message)
    checks = checks + 1
    if not ok then error("suite_menu_combat_leak_contract: " .. message, 2) end
end

local function SnapshotVisibility()
    local vis = {}
    for _, frame in ipairs(widgets.frames) do
        vis[frame] = frame:IsVisible() == true
    end
    return vis
end

local function PropagateVisibility(before)
    local toHide, toShow = {}, {}
    for _, frame in ipairs(widgets.frames) do
        local now = frame:IsVisible() == true
        local prev = before[frame] == true
        if prev and not now then
            toHide[#toHide + 1] = frame
        elseif now and not prev then
            toShow[#toShow + 1] = frame
        end
    end
    for i = 1, #toHide do MW.FireScript(toHide[i], "OnHide") end
    for i = 1, #toShow do MW.FireScript(toShow[i], "OnShow") end
end

local function OptionsEvents()
    local found = {}
    for _, frame in ipairs(widgets.frames) do
        if frame.events and next(frame.events) then
            local handler = frame:GetScript("OnEvent")
            local src = handler and debug.getinfo(handler, "S").source or ""
            if src:find("MSUF_Suite_Options", 1, true) then
                for event in pairs(frame.events) do
                    found[#found + 1] = (src:match("[^/\\]+$") or src) .. ":" .. event
                end
            end
        end
    end
    table.sort(found)
    return found
end

local function OptionsSkinListeners()
    local found = {}
    for _, fn in pairs(skin.Registry.listeners) do
        local src = debug.getinfo(fn, "S").source
        if src:find("MSUF_Suite_Options", 1, true) then
            found[#found + 1] = src:match("[^/\\]+$") or src
        end
    end
    table.sort(found)
    return found
end

local function VisibleOptionsOnUpdates()
    local found = {}
    for _, frame in ipairs(widgets.frames) do
        local upd = frame:GetScript("OnUpdate")
        if upd and frame:IsVisible() then
            local src = debug.getinfo(upd, "S").source or ""
            if src:find("MSUF_Suite_Options", 1, true) then
                found[#found + 1] = src:match("[^/\\]+$") or src
            end
        end
    end
    table.sort(found)
    return found
end

local tip = mw.env.GameTooltip
function tip:SetOwner(owner) self.owner = owner end
function tip:AddLine() end
function tip:IsOwned(owner) return self:IsShown() and self.owner == owner end

M.GetContentMetrics = function() return 1300, 900 end
M.Theme.ReducedMotionEnabled = function() return true end
if widgets.Methods then
    widgets.Methods.SetDataProvider = widgets.Methods.SetDataProvider or function() end
    widgets.Methods.SetMultiLine = widgets.Methods.SetMultiLine or function() end
    widgets.Methods.SetMaxLetters = widgets.Methods.SetMaxLetters or function() end
    widgets.Methods.SetAutoFocus = widgets.Methods.SetAutoFocus or function() end
    widgets.Methods.SetCountInvisibleLetters = widgets.Methods.SetCountInvisibleLetters or function() end
end
Suite.Suite.Start()

-- MenuOptions does not load the skin engine. Use its real TOC and registry.
mw.env.MSUFSuiteSkinDB = {}
mw.env.PixelUtil = {
    GetPixelToUIUnitFactor = function() return 1 end,
    GetNearestPixelSize = function(size, scale, minimum) return math.max(minimum or 0, math.floor(size * scale + .5)) / scale end,
}
for _, file in ipairs(Support.TocFiles(root, "MSUF_Suite_Skin", world.client.tocSuffix or flavor)) do
    assert(world:LoadFile(root .. "/MSUF_Suite_Skin/" .. file, "MSUF_Suite_Skin", skin))
end
assert(Suite.Skin.EnsureEngine() and Suite.Skin.LoadedEngine() == skin and skin.DB, "skin engine did not load")
assert(skin.Theme.SetAppearance("reduceMotion", true)) -- Blocks the window animation chip and gives it a tooltip.

local function OpenPage(key)
    Check(M.pages and M.pages[key], "missing target page: " .. key)
    local before = SnapshotVisibility()
    Check(M.Open(key) ~= false, "could not open " .. key)
    PropagateVisibility(before)
    mw:RunTimers(500)
end

local function OpenSkinAndHover()
    OpenPage("suite_skin")
    local ui = P.EditorRegistry.Module("skinning").nav.ui
    local preview = ui and ui.skinPreview
    Check(preview and preview.section:IsVisible(), "Skinning preview did not open")
    Check(skin.Registry.listeners[preview] and #OptionsSkinListeners() > 0, "visible Skinning preview has no detectable listener")
    for _, row in ipairs(ui.skinLooks.rows) do
        for _, chip in ipairs(row.items) do
            if chip.item and chip.item.key == "skin:theme.windowAnimations" and chip:IsVisible() then
                MW.FireScript(chip, "OnEnter")
                Check(tip:IsOwned(chip), "blocked animation chip did not show its tooltip")
                return chip
            end
        end
    end
    error("missing visible window animation chip")
end

local function CloseMenu()
    local before = SnapshotVisibility()
    M.HideSlashMenuAndMinibar(mw.win)
    PropagateVisibility(before)
    mw:RunTimers(1000)
    Check(not mw.win:IsShown(), "menu window stayed shown after close")

    local events = OptionsEvents()
    Check(#events == 0, "Suite options frames still listen after close: " .. table.concat(events, ", "))
    local listeners = OptionsSkinListeners()
    Check(#listeners == 0, "Suite options skin.Registry listeners leaked after close: " .. table.concat(listeners, ", "))
    local updates = VisibleOptionsOnUpdates()
    Check(#updates == 0, "Suite options OnUpdate scripts still visible after close: " .. table.concat(updates, ", "))
    Check(runtime:PendingTaskCount() == 0, "pending menu tasks survived close: " .. runtime:PendingTaskCount())
end

tip:Hide()
local chip = OpenSkinAndHover()
MW.FireScript(chip, "OnLeave")
Check(not tip:IsShown(), "leaving the chip did not hide its own tooltip")
CloseMenu()

-- A page switch isolates the chip's OnHide from the host window's cleanup.
OpenSkinAndHover()
OpenPage("suite_tooltips")
Check(not tip:IsShown(), "hiding Skinning did not hide its own tooltip")
Check(#OptionsSkinListeners() == 0, "hidden Skinning preview still listens after switching pages")

chip = OpenSkinAndHover()
tip:SetOwner(mw.env.UIParent, "ANCHOR_NONE")
tip:Show()
MW.FireScript(chip, "OnLeave")
Check(tip:IsOwned(mw.env.UIParent), "leaving the chip hid an unrelated tooltip")
OpenPage("suite_damageMeter")
Check(tip:IsOwned(mw.env.UIParent), "hiding Skinning hid an unrelated tooltip")
OpenPage("suite_minimap")
CloseMenu()

-- ChatState combat click silence: clicks outside chat must not arm the follower OnUpdate.
local chatFrames = {}
local chatEnv = {
    Public = function(v) return v ~= "secret" end,
    IsSecret = function(v) return v == "secret" end,
    Finite = function(v) return type(v) == "number" and v - v == 0 end,
    Safety = { IsForbidden = function() return false end },
    Client = { SupportsEvent = function() return true end },
    Dispatch = function(fn, ...) fn(...) end,
}
local prevCreate, prevReg, prevTime, prevMouse, prevConst, prevChatFrames, prevDock, prevCF1, prevEB1 =
    CreateFrame, EventRegistry, GetTime, IsMouseButtonDown, Constants, CHAT_FRAMES, GENERAL_CHAT_DOCK, ChatFrame1, ChatFrame1EditBox
local now = 10
GetTime = function() return now end
IsMouseButtonDown = function() return false end
Constants = { ChatFrameConstants = { MaxChatWindows = 10 } }
local prevWindowInfo = GetChatWindowInfo
GetChatWindowInfo = function() return "General", 14 end
CreateFrame = function()
    local f = { shown = true, events = {} }
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f:SetScript(k, v) self[k] = v end
    function f:RegisterEvent(e) self.events[e] = true end
    chatFrames[#chatFrames + 1] = f
    return f
end
EventRegistry = { RegisterCallback = function() end }
ChatFrame1 = {
    shown = true, over = false,
    IsShown = function(self) return self.shown end,
    IsMouseOver = function(self) return self.over end,
    GetSize = function() return 400, 200 end,
    GetNumPoints = function() return 0 end,
}
ChatFrame1EditBox = {
    shown = false, over = false,
    GetName = function() return "ChatFrame1EditBox" end,
    IsShown = function(self) return self.shown end,
    IsMouseOver = function(self) return self.over end,
    GetNumPoints = function() return 0 end,
}
ChatFrame1.editBox = ChatFrame1EditBox
CHAT_FRAMES = { "ChatFrame1" }
GENERAL_CHAT_DOCK = { IsShown = function() return true end, IsMouseOver = function() return false end }

assert(loadfile(root .. "/MSUF_Suite/Core/ChatState.lua"))("MSUF_Suite", chatEnv)
local watchOwner = {}
chatEnv.ChatState.Watch(watchOwner, { windows = function() end })
local follower, evFrame = chatFrames[1], chatFrames[2]
for _ = 1, 40 do
    now = now + 0.05
    if follower.shown then follower.OnUpdate(follower, 0.05) end
end
Check(not follower.shown, "ChatState follower did not settle to idle")
evFrame.OnEvent(evFrame, "GLOBAL_MOUSE_DOWN")
evFrame.OnEvent(evFrame, "GLOBAL_MOUSE_UP")
Check(not follower.shown, "ChatState woke follower OnUpdate on mouse click outside chat")
ChatFrame1.over = true
evFrame.OnEvent(evFrame, "GLOBAL_MOUSE_DOWN")
Check(follower.shown, "ChatState failed to arm follower when clicking inside chat")
chatEnv.ChatState.Unwatch(watchOwner)

CreateFrame, EventRegistry, GetTime, IsMouseButtonDown, Constants, CHAT_FRAMES, GENERAL_CHAT_DOCK, ChatFrame1, ChatFrame1EditBox =
    prevCreate, prevReg, prevTime, prevMouse, prevConst, prevChatFrames, prevDock, prevCF1, prevEB1
GetChatWindowInfo = prevWindowInfo

print(string.format("Suite combat menu leak contract (%s): %d checks passed", flavor, checks))
