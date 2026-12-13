-- Suite.Safety.HookScript (MSUF_Suite/Core/Platform.lua) against a client
-- model of HookScript: on a script without a handler it is SetScript
-- (warcraft.wiki.gg API ScriptRegion HookScript), and that handler runs inside
-- the Blizzard code that shows, hides or resizes the frame. On WoW Forever the
-- bank's OnShow opens the bags and then calls the protected
-- C_Bank.PurchaseBankTab (Gethe forever 733304dd, Camelot/BankFrame.lua
-- PurchaseFirstSlot): a skin handler on a bag child made it forbidden.
-- Also pins that the skin and the bag caption hook OnShow, OnHide and
-- OnSizeChanged of foreign frames only through this helper.
local root = assert(arg[1], "repository root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

local Frame = {}
Frame.__index = Frame

local function NewFrame(parent, native)
    local frame = setmetatable({ parent = parent, shown = true, scripts = {}, children = {}, width = 10, height = 10 }, Frame)
    if parent then parent.children[#parent.children + 1] = frame end
    for script, handler in pairs(native or {}) do frame.scripts[script] = handler end
    return frame
end

function Frame:GetParent() return self.parent end
function Frame:IsForbidden() return false end
function Frame:GetScript(script) return self.scripts[script] end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return self.shown and (self.parent == nil or self.parent:IsVisible()) end

-- The client's rule: without a handler the hook becomes the handler.
function Frame:HookScript(script, hook)
    local prior = self.scripts[script]
    if not prior then
        self.scripts[script] = hook
        self.addonHandlers = (self.addonHandlers or 0) + 1
        return
    end
    self.scripts[script] = function(...)
        prior(...)
        hook(...)
    end
end

-- A visibility change reaches the frame and its locally shown descendants.
local function Deliver(frame, script)
    local handler = frame.scripts[script]
    if handler then handler(frame) end
    for _, child in ipairs(frame.children) do
        if child.shown then Deliver(child, script) end
    end
end

local function SetVisible(frame, shown)
    local before = frame:IsVisible()
    frame.shown = shown
    local after = frame:IsVisible()
    if before ~= after then Deliver(frame, after and "OnShow" or "OnHide") end
end

function Frame:Show() SetVisible(self, true) end
function Frame:Hide() SetVisible(self, false) end
function Frame:SetShown(shown) SetVisible(self, shown == true) end

local function Resize(frame, width, height)
    if width == frame.width and height == frame.height then return end
    frame.width, frame.height = width, height
    local handler = frame.scripts.OnSizeChanged
    if handler then handler(frame, width, height) end
end

function Frame:SetSize(width, height) Resize(self, width, height) end
function Frame:SetWidth(width) Resize(self, width, self.height) end
function Frame:SetHeight(height) Resize(self, self.width, height) end

function hooksecurefunc(target, name, hook)
    local original = target[name]
    target[name] = function(...)
        original(...)
        hook(...)
    end
end

function securecallfunction(callback, ...)
    return callback(...)
end

local function ReadFile(path)
    local file = assert(io.open(root .. "/" .. path, "rb"))
    local text = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return text
end

local Suite = assert(loadfile(root .. "/tools/fixtures/core_public_values.lua"))()
local HookScript = Suite.Safety.HookScript
Check(ReadFile("MSUF_Suite/Appearance/Safety.lua"):find("Safety.HookScript = owner.Safety.HookScript", 1, true),
    "the skin's Safety module hands out the core helper")

-- A Blizzard window with native OnShow and OnHide (BankFrameTemplate,
-- ContainerFrameTemplate), a plain container and an item button without them.
local nativeShows = 0
local window = NewFrame(nil, { OnShow = function() nativeShows = nativeShows + 1 end, OnHide = function() end })
local container = NewFrame(window)
local button = NewFrame(container)
local shown, hidden, resized = {}, {}, {}
local function OnShown(frame) shown[#shown + 1] = frame end
local function OnHidden(frame) hidden[#hidden + 1] = frame end
local function OnResized(frame, width) resized[#resized + 1] = { frame = frame, width = width } end
HookScript(button, "OnShow", OnShown)
HookScript(button, "OnHide", OnHidden)
HookScript(button, "OnSizeChanged", OnResized)
Check(button:GetScript("OnShow") == nil and button:GetScript("OnHide") == nil
    and button:GetScript("OnSizeChanged") == nil and button.addonHandlers == nil,
    "a script without a native handler gets no Suite handler that Blizzard's show, hide or resize would run")
Check(container.addonHandlers == nil and window.addonHandlers == nil, "no ancestor gets a Suite handler in its place")

window:Hide()
Check(#hidden == 1 and hidden[1] == button, "the window's native hide reaches the child")
window:Show()
Check(#shown == 1 and shown[1] == button and nativeShows == 1, "the window's native show reaches the child")
container:Hide()
Check(#hidden == 2, "an ancestor without a handler hides the child through its Hide")
container:SetShown(true)
Check(#shown == 2, "an ancestor without a handler shows the child through its SetShown")
button:Hide()
button:Hide()
Check(#hidden == 3, "the child's own Hide is one change, a repeated Hide none")
window:Hide()
Check(#hidden == 3, "a child that is already hidden hears nothing when the window closes")
window:Show()
Check(#shown == 2, "a child hidden on its own stays hidden when the window opens")
button:SetShown(true)
Check(#shown == 3 and #hidden == 3, "the child's own SetShown shows it")

button:SetSize(20, 20)
button:SetWidth(30)
button:SetHeight(40)
Check(#resized == 3 and resized[1].frame == button and resized[1].width == nil,
    "each size setter reaches an OnSizeChanged follower with the frame")

HookScript(button, "OnShow", OnShown)
button:Hide()
button:Show()
Check(#shown == 4, "a pooled frame's renewed hook with the same callback follows once")

local after = 0
HookScript(window, "OnShow", function() after = nativeShows end)
window:Hide()
window:Show()
Check(after == nativeShows and window.addonHandlers == nil, "a native handler keeps the plain post-hook after Blizzard's code")

-- BankFrame:OnShow opens inventories before the first purchase on Forever.
-- No setter in that call may acquire a Suite hook, even through a child.
for _, name in ipairs({ "BankFrame", "ContainerFrameCombinedBags", "ContainerFrame1",
    "ContainerFrame6", "ContainerFrame7", "StaticPopup1", "StaticPopup4", "PlayerSpellsFrame", "MenuProxyTemplate" }) do
    local sheet = NewFrame(nil, { OnShow = function() end, OnHide = function() end })
    if name == "MenuProxyTemplate" then sheet.layoutType = name else _G[name] = sheet end
    local holder = NewFrame(sheet)
    local click = NewFrame(holder)
    local transitions, sizes = 0, 0
    local function Changed() transitions = transitions + 1 end
    HookScript(click, "OnShow", Changed)
    HookScript(click, "OnHide", Changed)
    for _, node in ipairs({ sheet, holder, click }) do
        HookScript(node, "OnSizeChanged", function() sizes = sizes + 1 end)
        for _, key in ipairs({ "Show", "Hide", "SetShown", "SetSize", "SetWidth", "SetHeight" }) do
            Check(node[key] == Frame[key], name .. " registered a layout method hook on " .. key)
        end
        node:SetSize(1, 1)
        Check(not node.addonHandlers and sizes == 0, name .. " added a missing script")
    end
    sheet:Hide()
    sheet:Show()
    Check(transitions == 2, name .. " lost its existing visibility handlers")
    _G[name] = nil
end

-- CommunitiesFrame (native OnShow and OnHide) holds MaximizeMinimizeButtonFrameTemplate
-- (native OnShow only), whose buttons have neither (SharedUIPanelTemplates.xml).
-- The client shows the parent before its child: the toggle, then its button.
local order = {}
local function Log(text) return function() order[#order + 1] = text end end
local host = NewFrame(nil, { OnShow = Log("host"), OnHide = Log("host hide") })
local toggle = NewFrame(host, { OnShow = Log("toggle") })
local maximize = NewFrame(toggle)
HookScript(toggle, "OnShow", Log("toggle hook"))
HookScript(toggle, "OnHide", Log("toggle hidden"))
HookScript(maximize, "OnHide", Log("button hidden"))
HookScript(maximize, "OnShow", Log("button shown"))
Check(host.addonHandlers == nil and toggle.addonHandlers == nil and maximize.addonHandlers == nil,
    "a partly native parent chain gets no Suite handler")
host:Hide()
host:Show()
Check(table.concat(order, ", ") == "host hide, toggle hidden, button hidden, host, toggle, toggle hook, button shown",
    "parent-first visibility order changed: " .. table.concat(order, ", "))
order = {}
toggle:Hide()
toggle:Show()
Check(table.concat(order, ", ") == "toggle hidden, button hidden, toggle, toggle hook, button shown",
    "the toggle's own hide or show lost its order: " .. table.concat(order, ", "))

-- Addon-owned options frames (owned = true) attach directly without ancestor
-- FollowVisibility hooks, while foreign frames without owned keep the safe path.
local ownedRoot = NewFrame(nil)
local ownedChild = NewFrame(ownedRoot)
local ownedShows = 0
HookScript(ownedChild, "OnShow", function() ownedShows = ownedShows + 1 end, true)
Check(ownedChild:GetScript("OnShow") ~= nil and ownedRoot.addonHandlers == nil,
    "owned=true did not attach directly to the owned options frame")
ownedRoot:Hide()
ownedRoot:Show()
Check(ownedShows == 1, "owned=true direct OnShow hook did not fire")

-- Every OnShow, OnHide and OnSizeChanged hook in the skin goes through the
-- helper; the only exceptions hook frames the skin creates or press scripts.
local exceptions = {
    ["Rendering/WindowControlDelegate.lua"] = 'owner:HookScript("OnHide", OwnerHidden)', -- the skin's own cell or tab
}
-- A script named by a variable may be one of them.
local FOLLOWED = { ['"OnShow"'] = true, ['"OnHide"'] = true, ['"OnSizeChanged"'] = true }
local scanned, raw = 0, {}
for line in ReadFile("MSUF_Suite_Skin/MSUF_Suite_Skin_Mainline.toc"):gmatch("[^\n]+") do
    local path = line:match("^([%w_\\]+%.lua)%s*$")
    if path and not path:find("^Libs\\") then
        path = path:gsub("\\", "/")
        scanned = scanned + 1
        local number = 0
        for text in (ReadFile("MSUF_Suite_Skin/" .. path) .. "\n"):gmatch("([^\n]*)\n") do
            number = number + 1
            local call = text:match("[%w_%.]+:HookScript%([^,]+,[^%)]*")
            local script = call and call:match(":HookScript%(([^,]+),")
            local followed = script and (FOLLOWED[script] or not script:find('^"'))
            if followed and not (exceptions[path] and text:find(exceptions[path], 1, true)) then
                raw[#raw + 1] = path .. ":" .. number .. ": " .. text:gsub("^%s+", "")
            end
        end
    end
end
Check(scanned > 100, "the skin's TOC lists its files")
Check(#raw == 0, "raw HookScript on OnShow, OnHide or OnSizeChanged:\n" .. table.concat(raw, "\n"))
local caption = ReadFile("MSUF_Suite_Bags/BagCaption.lua")
Check(not caption:find(':HookScript%("OnShow"') and not caption:find(':HookScript%("OnHide"'),
    "the bag caption follows Blizzard's X and the bag window through the helper")

print(("suite_safety_hookscript_contract: %d checks passed"):format(checks))
