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
    if type(target) == "string" then target, name, hook = _G, target, name end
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
do
    local old, owner, other = GameTooltip, {}, {}
    local tip = { owner = owner }
    function tip:IsForbidden() return self.blocked end
    function tip:IsOwned(widget) assert(not self.blocked) return self.owner == widget end
    function tip:Hide() self.owner = nil end
    GameTooltip = tip
    Suite.Safety.HideOwnedTooltip(other)
    Check(tip.owner == owner, "foreign tooltip closed")
    tip.blocked = true
    Suite.Safety.HideOwnedTooltip(owner)
    Check(tip.owner == owner, "forbidden tooltip closed")
    tip.blocked = false
    Check(Suite.Safety.IsTooltipOwned(owner) == true and Suite.Safety.IsTooltipOwned(other) == false,
        "IsTooltipOwned did not distinguish owned vs foreign tooltip")
    Suite.Safety.HideOwnedTooltip(owner)
    Check(tip.owner == nil, "owned tooltip not released")
    -- GATE-1 & W23-5: nil GameTooltip and secret IsOwned return stay safe.
    GameTooltip = nil
    Check(Suite.Safety.IsTooltipOwned(owner) == false, "nil GameTooltip reported owned")
    Suite.Safety.HideOwnedTooltip(owner)
    local oldSecret, secretVal, secretChecks = issecretvalue, {}, 0
    issecretvalue = function(v)
        secretChecks = secretChecks + 1
        return rawequal(v, secretVal)
    end
    local secretSuite = assert(loadfile(root .. "/tools/fixtures/core_public_values.lua"))()
    issecretvalue = oldSecret
    local function CheckDenied(frame, budget)
        GameTooltip = frame
        secretChecks = 0
        Check(not secretSuite.Safety.IsTooltipOwned(owner), "inaccessible tooltip reported owned")
        Check(secretChecks == budget, "redundant secret check on owner lookup")
        secretChecks = 0
        secretSuite.Safety.HideOwnedTooltip(owner)
        Check(secretChecks == budget, "redundant secret check on hide")
    end
    CheckDenied(nil, 1)
    CheckDenied(secretVal, 1)
    tip.blocked = true
    CheckDenied(tip, 3)
    tip.blocked = false
    tip.owner = owner
    tip.IsOwned = function() return secretVal end
    GameTooltip = tip
    Check(secretSuite.Safety.IsTooltipOwned(owner) == false, "secret IsOwned treated as owned")
    secretSuite.Safety.HideOwnedTooltip(owner)
    Check(tip.owner == owner, "secret IsOwned closed GameTooltip")
    function tip:IsOwned(widget)
        GameTooltip = { Hide = function() error("hid a tooltip whose owner was never checked") end }
        return self.owner == widget
    end
    Suite.Safety.HideOwnedTooltip(owner)
    Check(tip.owner == nil, "the checked tooltip was not released")
    GameTooltip = old
end
Check(ReadFile("MSUF_Suite/Appearance/Safety.lua"):find("Safety.HookScript = owner.Safety.HookScript", 1, true),
    "the skin's Safety module hands out the core helper")

-- A cached window commonly has many descendants observing only OnShow.
-- Hidden ancestors still update visibility, without dispatching empty lists.
do
    local old, token = issecretvalue, {}
    issecretvalue = function(value) return rawequal(token, value) end
    local core = assert(loadfile(root .. "/tools/fixtures/core_public_values.lua"))()
    issecretvalue = old
    local parent = NewFrame(nil, { OnShow = function() end, OnHide = function() end })
    local callbacks, reads, publicCalls = 0, 0, 0
    local child
    for i = 1, 50 do
        child = NewFrame(parent)
        function child:IsVisible()
            reads = reads + 1
            if self.restricted then return token end
            return self.parent.shown
        end
        core.Safety.HookScript(child, "OnShow", function() callbacks = callbacks + 1 end)
    end
    reads = 0
    child.restricted = true
    local public = core.Public
    core.Public = function(...) publicCalls = publicCalls + 1 return public(...) end
    for i = 1, 10 do parent:Hide() parent:Show() end
    child.restricted = false
    parent:Hide()
    parent:Show()
    Check(reads == 1100 and callbacks == 540, "visibility relay lost an edge or consumed a secret")
    Check(publicCalls == 0, "visibility watchers entered the Lua public wrapper on every signal")
end

-- The three visibility setters share subscribers. Native scripts and
-- partially available setter sets must keep their own delivery paths.
do
    local original, hooks = hooksecurefunc, {}
    local parent = NewFrame()
    local partial = NewFrame()
    partial.SetShown = false
    hooksecurefunc = function(object, method, handler)
        if object == parent or object == partial then
            local installed = hooks[object] or {}
            hooks[object] = installed
            Check(not installed[method], "a setter was hooked twice")
            installed[method] = handler
        end
        return original(object, method, handler)
    end
    local a, b, late = NewFrame(parent, { OnShow = function() end }), NewFrame(parent), NewFrame(parent)
    local order, reads = "", 0
    function b:IsVisible() reads = reads + 1 return parent.shown end
    local function Third() order = order .. "c" end
    HookScript(a, "OnHide", function()
        order = order .. "a"
        HookScript(late, "OnHide", Third)
    end)
    HookScript(b, "OnHide", function() order = order .. "b" end)
    local installed = hooks[parent]
    Check(installed.Show and installed.Show == installed.Hide and installed.Hide == installed.SetShown,
        "identical visibility subscribers allocated separate dispatchers")
    reads = 0
    parent:Hide()
    Check(order == "ab" and reads == 1, "shared parent delivered twice or extended the active pass")
    parent:Show()
    parent:SetShown(false)
    Check(order == "ababc" and reads == 3, "one-sided visibility or registration order changed")
    local first, second = NewFrame(partial), NewFrame(partial)
    local one, two = 0, 0
    HookScript(first, "OnHide", function() one = one + 1 end)
    Check(not hooks[partial].SetShown, "a missing method was hooked")
    partial.SetShown = Frame.SetShown
    HookScript(second, "OnHide", function() two = two + 1 end)
    partial:SetShown(false)
    Check(one == 0 and two == 1, "a late setter changed the original subscriptions")
    partial:Show()
    partial:Hide()
    Check(one == 1 and two == 2, "original methods lost their observers")
    hooksecurefunc = original
end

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
local microBar = ReadFile("MSUF_Suite_Skin/Adapters/OwnedMicroBar.lua")
Check(microBar:find('bar = CreateFrame("Frame", BAR_NAME, healthGate)', 1, true)
    and microBar:find("Visibility.Attach(OwnedMicroBar, bar, healthGate)", 1, true),
    "the visibility hook must observe the skin's own micro bar")
local exceptions = {
    ["MSUF_Suite_Skin/Adapters/OwnedMicroBarVisibility.lua"] = 'bar:HookScript("OnShow", OnBarShow)',
    ["MSUF_Suite_Skin/Rendering/WindowControlDelegate.lua"] = 'owner:HookScript("OnHide", OwnerHidden)', -- the skin's own cell or tab
}
-- A script named by a variable may be one of them.
local FOLLOWED = { ['"OnShow"'] = true, ['"OnHide"'] = true, ['"OnSizeChanged"'] = true }
-- The helper passes these through; a hook needs a GetScript check (this or the previous line).
local STATE = { ['"OnVerticalScroll"'] = true, ['"OnScrollRangeChanged"'] = true, ['"OnEnable"'] = true, ['"OnDisable"'] = true }
local function ScanHooks(path, raw, stateScripts)
    local number, previous = 0, ""
    for text in (ReadFile(path) .. "\n"):gmatch("([^\n]*)\n") do
        number = number + 1
        local call = text:match("[%w_%.]+:HookScript%([^,]+,[^%)]*")
        local script = call and call:match(":HookScript%(([^,]+),")
        local followed = script and (FOLLOWED[script] or not script:find('^"'))
        local unguarded = stateScripts and script and STATE[script] and not (previous .. text):find('"GetScript"', 1, true)
        if (followed or unguarded) and not (exceptions[path] and text:find(exceptions[path], 1, true)) then
            raw[#raw + 1] = path .. ":" .. number .. ": " .. text:gsub("^%s+", "")
        end
        previous = text
    end
end
local scanned, raw = 0, {}
for line in ReadFile("MSUF_Suite_Skin/MSUF_Suite_Skin_Mainline.toc"):gmatch("[^\n]+") do
    local path = line:match("^([%w_\\]+%.lua)%s*$")
    if path and not path:find("^Libs\\") then
        scanned = scanned + 1
        ScanHooks("MSUF_Suite_Skin/" .. path:gsub("\\", "/"), raw)
    end
end
Check(scanned > 100, "the skin's TOC lists its files")
Check(#raw == 0, "raw HookScript on OnShow, OnHide or OnSizeChanged:\n" .. table.concat(raw, "\n"))
-- Modules that hooked Blizzard frames without those handlers (MailFrame,
-- Minimap, BagsBar, the zoom buttons, BossBanner) use the helper or a method hook.
raw = {}
for _, path in ipairs({ "MSUF_Suite_QualityOfLife/ParallelWindows.lua", "MSUF_Suite_QualityOfLife/BonusRollConfirm.lua",
    "MSUF_Suite_QualityOfLife/QuietPopups.lua", "MSUF_Suite_QualityOfLife/Navigation/NavigationMap.lua",
    "MSUF_Suite_QualityOfLife/Navigation/NavigationHUDMarkers.lua", "MSUF_Suite_Bags/NativeBagBar.lua",
    "MSUF_Suite_CharacterPanel/Routing.lua", "MSUF_Suite_Minimap/Elements.lua", "MSUF_Suite_Minimap/Input.lua",
    "MSUF_Suite_Skin/Rendering/LegacyScrollMotion.lua", "MSUF_Suite_Skin/Adapters/AddonListMotion.lua" }) do
    ScanHooks(path, raw, true)
end
Check(#raw == 0, "raw HookScript on a Blizzard frame without that handler:\n" .. table.concat(raw, "\n"))
for _, file in ipairs({ "Text", "AuraDisplay", "CastAppearance", "CastGlowStyle", "Decor", "EasyFeatures", "Extensions" }) do
    local source = ReadFile("MSUF_Suite_Nameplates/" .. file .. ".lua")
    Check(not source:find('cast:HookScript("OnHide"', 1, true) and not source:find('health:HookScript("OnShow"', 1, true)
        and not source:find('native:HookScript("On', 1, true), "scriptless native nameplate hook in " .. file)
end
for file, target in pairs({ UnitTooltipVitals = "bar", ItemReference = "close", TooltipComparisonLayout = "frame",
    ItemTooltipCard = "tip", TooltipDetails = "BuffFrameTooltip" }) do
    local source = ReadFile("MSUF_Suite_Tooltips/" .. file .. ".lua")
    Check(not source:find(target .. ':HookScript("OnShow"', 1, true), "scriptless tooltip show handler in " .. file)
    if target == "bar" or target == "close" then
        Check(not source:find(target .. ':HookScript("OnHide"', 1, true), "scriptless tooltip hide handler in " .. file)
    end
end
local caption = ReadFile("MSUF_Suite_Bags/BagCaption.lua")
Check(not caption:find(':HookScript%("OnShow"') and not caption:find(':HookScript%("OnHide"'),
    "the bag caption follows Blizzard's X and the bag window through the helper")

-- Keep Blizzard windows open: MailFrame has OnHide and OnEvent but no OnShow
-- (Blizzard_MailFrame/MailFrame.xml). A Suite OnShow there ran inside
-- PlayerInteractionFrameManager's show and blocked PerformEmote.
UIParent = NewFrame(nil)
local mail = NewFrame(UIParent, { OnHide = function() end, OnEvent = function() end })
mail.shown = false
function mail:IsProtected() return true end
local parallel, deferred = nil, 0
UIPanelWindows, UISpecialFrames, MailFrame = { MailFrame = { area = "left" } }, {}, mail
function ShowUIPanel() end
function HideUIPanel() end
function CreateFrame()
    return { RegisterEvent = function() end, UnregisterEvent = function() end, UnregisterAllEvents = function() end,
        SetScript = function() end, SetShown = function() end, Hide = function() end }
end
EventRegistry = { RegisterCallback = function() end }
C_Timer = { After = function() deferred = deferred + 1 end }
local QoL = {
    Client = { isForever = false },
    Safety = { IsForbidden = function() return false end, HookScript = HookScript },
    Public = function() return true end,
    PublicText = function(value) return type(value) == "string" and value or nil end,
    InCombat = function() return false end,
}
local QoLSuite = {
    Install = function(_, module) parallel = module end,
    Config = function() return {} end,
    GamepadUI = function() return false end,
}
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/ParallelWindows.lua"))("MSUF_Suite_QualityOfLife", { NS = QoL, Suite = QoLSuite })
parallel.active = true
parallel:Enable()
Check(mail:GetScript("OnShow") == nil and mail.addonHandlers == nil and UIParent.addonHandlers == nil,
    "tracking MailFrame gave it a Suite OnShow that Blizzard's mailbox show would run")
mail:Show()
mail:Hide()
Check(deferred == 1, "the tracked mailbox open did not reach the window order")

print(("suite_safety_hookscript_contract: %d checks passed"):format(checks))
