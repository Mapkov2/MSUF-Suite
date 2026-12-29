-- Native ScrollController setters write Lua state even through securecallfunction.
-- LFG cosmetics must retain scroll easing without calling those setters.
local root = assert(arg[1])
local checks, writes, allocations = 0, 0, 0
local function Check(value, message) checks = checks + 1 assert(value, message) end
local function Noop() end
local secret = {}
issecretvalue = function(value) return value == secret end
securecallfunction = function(callback, ...) return callback(...) end
local combat, frames = false, {}
InCombatLockdown = function() return combat end
local function Frame(name, parent)
    local frame = { name = name, parent = parent, hooks = {}, callbacks = {}, events = {}, shown = true }
    frames[#frames + 1] = frame
    function frame:GetName() return self.name end
    function frame:GetParent() return self.parent end
    function frame:IsForbidden() return self.forbidden == true end
    function frame:IsProtected() return self.protected == true, self.protected == true end
    function frame:IsVisible() return self.shown end
    function frame:GetHeight() return 200 end
    function frame:HookScript(event, fn) self.hooks[event] = fn end
    function frame:SetScript(event, fn) self.hooks[event] = fn end
    function frame:RegisterEvent(event) self.events[event] = true end
    function frame:RegisterCallback(event, fn, owner)
        self.callbacks[event] = self.callbacks[event] or {}
        self.callbacks[event][owner] = fn
    end
    function frame:UnregisterCallback(event, owner) self.callbacks[event][owner] = nil end
    function frame:Fire(event, ...)
        for owner, fn in pairs(self.callbacks[event] or {}) do fn(owner, ...) end
        if self.hooks[event] then self.hooks[event](self, ...) end
    end
    function frame:CreateAnimationGroup()
        allocations = allocations + 1
        local group = { playing = false, plays = 0, scripts = {} }
        function group:SetScript(event, callback) self.scripts[event] = callback end
        function group:Finish()
            self.playing = false
            if self.scripts.OnFinished then self.scripts.OnFinished(self) end
        end
        function group:Stop() self.playing = false end
        function group:Play(reverse) self.playing = true self.plays = self.plays + 1 self.reverse = reverse end
        function group:CreateAnimation()
            local move = {}
            function move:SetDuration(value) self.duration = value end
            function move:SetSmoothing(value) self.smoothing = value end
            function move:SetOffset(x, y) self.x, self.y = x, y end
            self.move = move
            return move
        end
        self.group = group
        return group
    end
    return frame
end
CreateFrame = function() return Frame() end
hooksecurefunc = function(target, method, fn)
    local original = target[method]
    target[method] = function(self, ...) original(self, ...) fn(self, ...) end
end
BaseScrollBoxEvents = { OnScroll = "scroll" }
ScrollBoxListMixin = { Event = { OnLayout = "layout", OnScroll = "scroll" } }
local listeners = {}
local NS = { DB = { enabled = true, theme = {} }, Motion = { combat = false }, Client = { isForever = false },
    IsCombatLocked = InCombatLockdown, Registry = { AddListener = function(owner, fn) listeners[owner] = fn end },
    GenericWindows = { SetScrollMotionProvider = Noop }, ScrollBarSkin = { SetScrollMotionProvider = Noop } }
local function Load(path)
    local override = path == "Rendering/ScrollMotion.lua" and arg[2]
    assert(loadfile(override or root .. "/MSUF_Suite_Skin/" .. path))("MSUF_Suite_Skin", NS)
end
Load("../tools/fixtures/appearance_safety.lua")
Load("Adapters/ForeverGroupFinder.lua")
Load("Rendering/ScrollMotion.lua")
local function Controller(parent)
    local frame = Frame(nil, parent)
    frame.canInterpolateScroll, frame.scrollPercentage = false, 0
    function frame:CanInterpolateScroll() return self.canInterpolateScroll end
    function frame:SetInterpolateScroll(value) writes = writes + 1 self.canInterpolateScroll = value end
    function frame:SetScrollPercentage(value) writes = writes + 1 self.scrollPercentage = value end
    function frame:GetScrollInterpolator() error("LFG skin created a native Lua interpolator") end
    function frame:Interpolate() error("LFG skin started a native Lua interpolator") end
    return frame
end
local lfg = Frame("LFGListFrame")
local viewer = Frame(nil, lfg)
local box, bar = Controller(viewer), Controller(viewer)
local child = Frame(nil, box)
function box:GetScrollTarget() return child end
function bar:IsThumbMouseDown() return self.dragging == true end
box.registeredScrollBar, bar.registeredScrollBox = bar, box
Check(NS.ScrollMotion.Track(box, "window"), "LFG list was not adopted")
Check(writes == 0, "LFG list adoption wrote native ScrollController state")
Check(NS.ScrollMotion.Track(bar, "window"), "LFG bar route was not adopted")
Check(NS.ScrollMotion.Track(bar, "other"), "independent LFG owner was refused")
Check(NS.ScrollMotion.states[box] == nil and NS.ScrollMotion.states[bar] == nil,
    "LFG controllers entered native interpolation ownership")
box:Fire("scroll", 0, 0.25)
box:Fire("scroll", 0.01, 0.25)
Check(child.group and child.group.playing and child.group.reverse, "LFG scroll lost finite render easing")
Check(child.group.move.duration == 0.11 and child.group.move.x == 0 and child.group.move.y == -6,
    "LFG render displacement did not follow native scroll")
Check(writes == 0 and box.scrollPercentage == 0 and bar.scrollPercentage == 0,
    "render easing changed native scroll position")
box:Fire("scroll", 0.8, 0.25)
Check(math.abs(child.group.move.y) <= 8, "large native jump displaced recycled rows without a bound")
bar.dragging = true
box:Fire("scroll", 0.81, 0.25)
Check(not child.group.playing, "thumb dragging was eased")
bar.dragging = false
for _, payload in ipairs({ {secret, 0.25}, {0.1, secret}, {0.1, 0}, {0.1, 2} }) do
    box:Fire("scroll", unpack(payload))
    Check(not child.group.playing, "unreadable scroll payload started animation")
end
box:Fire("scroll", 0, 0.25)
box:Fire("scroll", 0.01, 0.25)
box:Fire("layout")
Check(not child.group.playing, "native layout retained stale render offset")
box:Fire("scroll", 0, 0.25)
box:Fire("scroll", 0.01, 0.25)
NS.Motion.combat = true
for _, frame in ipairs(frames) do
    if frame.events.PLAYER_REGEN_DISABLED then frame:Fire("OnEvent", "PLAYER_REGEN_DISABLED") end
end
Check(child.group.playing, "combat edge stopped safe render animation")
child.protected = true
for _, frame in ipairs(frames) do
    if frame.events.PLAYER_REGEN_DISABLED then frame:Fire("OnEvent", "PLAYER_REGEN_DISABLED") end
end
Check(not child.group.playing, "protected content retained the render animation")
child.protected = false
NS.Motion.combat = false
for _, key in ipairs({ "smoothScrolling", "reduceMotion" }) do
    NS.DB.theme[key] = key == "reduceMotion"
    for owner, fn in pairs(listeners) do fn(owner, "motion", key) end
    box:Fire("scroll", 0, 0.25)
    box:Fire("scroll", 0.01, 0.25)
    Check(not child.group.playing, key .. " did not stop render easing")
    NS.DB.theme[key] = nil
end
NS.ScrollMotion.Release(box, "window")
Check(next(box.callbacks.scroll) ~= nil, "box release discarded the remaining scrollbar lease")
NS.ScrollMotion.ReleaseOwner("window")
Check(next(box.callbacks.scroll) ~= nil, "owner release discarded another owner's lease")
NS.ScrollMotion.ReleaseOwner("other")
Check(next(box.callbacks.scroll) == nil and not child.group.playing, "last owner retained callbacks or animation")
Check(writes == 0, "LFG lifecycle wrote native scroll state")
Check(NS.ScrollMotion.Track(box, "again"), "released LFG list could not be readopted")
box:Fire("scroll", 0.01, 0.25)
Check(not child.group.playing, "readoption reused a stale offset")
NS.ScrollMotion.ReleaseOwner("again")
-- Later protection, native preferences and hidden state are checked per gesture.
for _, object in ipairs({ box, bar, child }) do
    Check(NS.ScrollMotion.Track(box, "protection"), "protection fixture was refused")
    box:Fire("scroll", 0, 0.25)
    box:Fire("scroll", 0.01, 0.25)
    object.protected = true
    box:Fire("scroll", 0.02, 0.25)
    Check(not child.group.playing, "newly protected list component kept animating")
    object.protected = false
    NS.ScrollMotion.ReleaseOwner("protection")
end
Check(NS.ScrollMotion.Track(box, "native-preference"), "native preference fixture was refused")
box.canInterpolateScroll = true
local plays = child.group.plays
box:Fire("scroll", 0, 0.25)
box:Fire("scroll", 0.01, 0.25)
Check(child.group.plays == plays, "native interpolation received a second render animation")
NS.ScrollMotion.ReleaseOwner("native-preference")
Check(box.canInterpolateScroll, "skin changed an enabled native interpolation preference")
box.canInterpolateScroll = false
Check(NS.ScrollMotion.Track(box, "hide"), "hide fixture was refused")
box:Fire("scroll", 0, 0.25)
box:Fire("scroll", 0.01, 0.25)
box:Fire("OnHide")
Check(not child.group.playing, "hidden list kept animating")
box:Fire("scroll", 0, 0.25)
box:Fire("scroll", 0.01, 0.25)
local oldHeight = box.GetHeight
box.GetHeight = function() return secret end
box:Fire("scroll", 0.02, 0.25)
Check(not child.group.playing, "secret viewport height reached scroll arithmetic")
box.GetHeight = oldHeight
NS.ScrollMotion.ReleaseOwner("hide")
Check(writes == 0, "LFG safety checks wrote native scroll state")
-- Forever's listing rebuilds its activity list before the protected search.
-- Its root is separate from the Retail LFGListFrame tested above.
NS.Client.isForever = true
local foreverParent = Frame("LFGParentFrame")
local listing = Frame("LFGListingFrame", foreverParent)
local activityView = Frame(nil, listing)
local activityBox, activityBar = Controller(activityView), Controller(activityView)
local activityContent = Frame(nil, activityBox)
function activityBox:GetScrollTarget() return activityContent end
activityBox.registeredScrollBar, activityBar.registeredScrollBox = activityBar, activityBox
LFGListingFrame = listing
listing.ActivityView = { ScrollBox = activityBox, ScrollBar = activityBar }
Check(not NS.ScrollMotion.Track(activityBox, "forever-listing"), "skin animated the Forever activity tree")
Check(not NS.ScrollMotion.Track(activityBar, "forever-listing"), "skin animated the activity tree through its scrollbar")
Check(writes == 0 and NS.ScrollMotion.states[activityBox] == nil and NS.ScrollMotion.states[activityBar] == nil,
    "Forever Group Finder adoption wrote native ScrollController state")
activityBox:Fire("scroll", 0, 0.25)
activityBox:Fire("scroll", 0.01, 0.25)
Check(not activityContent.group, "skin translated activity rows during a native disclosure")
NS.ScrollMotion.ReleaseOwner("forever-listing")
Check(writes == 0 and next(activityBox.callbacks.scroll or {}) == nil and not activityContent.group,
    "Forever Group Finder release wrote native state or retained animation")
local browse = Controller(foreverParent)
local browseContent = Frame(nil, browse)
function browse:GetScrollTarget() return browseContent end
Check(NS.ScrollMotion.Track(browse, "forever-browse"), "native activity opt-out also disabled the browse results")
NS.ScrollMotion.ReleaseOwner("forever-browse")
-- The Shop's category bar and image carousel are lists that scroll sideways: their
-- content sits at x = -offset (ScrollBox:SetScrollTargetOffset), the others' at y = offset.
local carousel = Controller(Frame("CatalogShopFrame"))
local images = Frame(nil, carousel)
function carousel:GetScrollTarget() return images end
function carousel:ForEachFrame() end
function carousel:IsHorizontal() return true end
function carousel:GetWidth() return 400 end
writes = 0
Check(NS.ScrollMotion.Track(carousel, "shop"), "horizontal list was not adopted")
carousel:Fire("scroll", 0, 0.5)
for _, step in ipairs({ { 0.015, 6 }, { 0, -6 }, { 0.5, 8 }, { 0, -8 } }) do
    carousel:Fire("scroll", step[1], 0.5)
    local move = images.group.move
    Check(images.group.playing and move.y == 0 and math.abs(move.x - step[2]) < 0.001,
        ("horizontal list eased by x=%s y=%s instead of x=%d"):format(move.x, move.y, step[2]))
end
Check(writes == 0 and not carousel.canInterpolateScroll, "horizontal list adoption wrote native scroll state")
NS.ScrollMotion.ReleaseOwner("shop")
Check(not images.group.playing and next(carousel.callbacks.scroll) == nil, "horizontal list kept its easing after release")
local ordinary = Controller(Frame("OtherWindow"))
Check(NS.ScrollMotion.Track(ordinary, "ordinary") and ordinary.canInterpolateScroll,
    "ordinary window lost native smooth scrolling")
NS.ScrollMotion.ReleaseOwner("ordinary")
Check(not ordinary.canInterpolateScroll, "ordinary native preference did not restore")
print("Suite LFG native scroll-state isolation: " .. checks .. " checks passed")
