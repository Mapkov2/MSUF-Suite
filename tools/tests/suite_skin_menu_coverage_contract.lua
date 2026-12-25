-- Real shared providers; no renderer or live combat/taint claim.
local root = assert(arg[1])
local before = arg[3]
arg[3] = "coverage"
local H = assert(loadfile(root .. "/tools/tests/suite_skin_menu_transitions_contract.lua"))()
arg[3] = before
local NS, Frame, Load = H.NS, H.Frame, H.Load
local checks = 0
local function Check(value, why) checks = checks + 1 assert(value, why) end
local function Noop() end
local jobs = {}
NS.Registry.QueueJob = function(callback) jobs[callback] = true end
NS.Registry.CancelJob = function(callback) jobs[callback] = nil end
local function Flush()
    for _ = 1, 5 do
        if not next(jobs) then return end
        local pending = jobs
        jobs = {}
        for callback in pairs(pending) do callback() end
    end
    assert(not next(jobs), "unbounded menu rediscovery")
end
hooksecurefunc = function(target, key, callback)
    if type(target) == "string" then callback, key, target = key, target, _G end
    local original = assert(target[key], "missing native hook " .. key)
    target[key] = function(...)
        local result = { original(...) }
        callback(...)
        return unpack(result)
    end
end
PanelTemplates_SelectTab, PanelTemplates_DeselectTab, PanelTemplates_SetDisabledTabState = Noop, Noop, Noop
local nativeTracks, nativeReleases = {}, {}
NS.ScrollMotion = { IsQuestScroll = function() return false end, IsMailScroll = function() return false end,
    Track = function(target, owner) nativeTracks[target] = owner end,
    ReleaseOwner = function(owner) nativeReleases[owner] = true end }
NS.GenericWindows.SetMenuMotionProvider = function(track, release, prepare)
    NS.GenericWindows.menuTrack, NS.GenericWindows.menuRelease = track, release
    NS.GenericWindows.prepareWindowMotion = prepare
end
Load("Adapters/AdapterKit.lua")
Load("Adapters/ForeverGroupFinder.lua")
Load("Adapters/Communities.lua")
NS.AdapterKit.SetMotionProvider = function(track, watch)
    NS.AdapterKit.track, NS.AdapterKit.watch = track, watch
end
Load("Rendering/LegacyScrollMotion.lua")
local legacyEvents = H.frames[#H.frames]
NS.GenericWindows.SetCollapseMotionProvider = Noop
NS.SocialUISkin = { SetMotionProvider = Noop }
Load("Rendering/CollapseCollectionRows.lua")
Load("Rendering/CollapseCollections.lua")
NS.GenericWindows.IsPrivateMenuBranch = Noop
Load("Rendering/MenuMotion.lua")
local Menus, Content, Legacy = NS.MenuMotion, NS.ContentMotion, NS.LegacyScrollMotion

local window, body, list = Frame(UIParent, true), Frame(nil, true), Frame(nil, true)
body.parent, list.parent = window, body
window.Content, window.children, body.children = body, { body }, { list }
list.provider = {}
list.GetDataProvider = function(self) return self.provider end
local row = Frame(list, true)
list.children = { row }
local pooledBody = Frame(row, true)
pooledBody.GetDataProvider = function() return {} end
row.children = { pooledBody }
local owner1, owner2 = {}, {}
Check(Menus.Track(window, owner1), "safe explicit menu refused")
Check(nativeTracks[list] and NS.ResultMotion.states[list], "nested modern list missed shared providers")
Check(not Menus.observers[row] and not nativeTracks[pooledBody], "pooled row was scanned for full-menu rediscovery")
Check(not Menus.Track({}, owner1), "plain table was treated as native menu")
local unsafe = Frame(nil, true)
unsafe.protected = true
Check(not Menus.Track(unsafe, owner1), "protected menu adopted")
unsafe.protected = false
unsafe.AttachTexture, unsafe.AttachFrame, unsafe.AttachFontString, unsafe.AttachTemplate = Noop, Noop, Noop, Noop
Check(not Menus.Track(unsafe, owner1), "compositor menu adopted")
Menus.Track(window, owner2)
Menus.Release(owner2, window)
Flush()
Check(Menus.OwnerFor(body) == owner1, "menu retained released latest owner")
Menus.SelectionChanged(Frame(window))
local bodyFade = Content.records[body]
Check(bodyFade and bodyFade.owner == owner1, "selection re-created a released owner")

-- Explicit Blizzard windows have their own opening policy. Adopted menus
-- and tab bodies keep the regular menu setting.
do
    Load("Core/Defaults.lua")
    Load("Core/Theme.lua")
    local owner, duplicate = {}, {}
    local nativeWindow, otherWindow, menu = Frame(UIParent, true), Frame(UIParent, true), Frame(UIParent, true)
    local coldWindow, coldOwner = Frame(UIParent, true), {}
    local preparedWindow, preparedOwner = Frame(UIParent, true), {}
    local windowBody = Frame(nativeWindow, true)
    nativeWindow.Content, nativeWindow.children = windowBody, { windowBody }
    local tracked = {}
    NS.WindowMotion = {
        Watch = function(frame, id)
            tracked[frame] = tracked[frame] or {}
            tracked[frame][id] = true
        end,
        Unwatch = function(frame, id)
            tracked[frame][id] = nil
            if not next(tracked[frame]) then tracked[frame] = nil end
        end,
    }
    NS.WindowControlPolicy = { IsAnimationWindow = function(frame)
        return frame == nativeWindow or frame == coldWindow or frame == preparedWindow
    end }
    local theme = NS.DB.theme
    theme.windowAnimations = "extended"
    NS.GenericWindows.prepareWindowMotion(preparedWindow, preparedOwner)
    H.listeners[Menus](Menus, "profile")
    Flush()
    Check(Menus.observers[preparedWindow] and Menus.observers[preparedWindow][Menus.states[preparedWindow]],
        "profile discovery failed to bind the visible prepared window")
    Menus.Release(preparedOwner, preparedWindow)
    Check(not next(Menus.observers[preparedWindow]), "prepared window retained its released observer")
    coldWindow:Hide()
    local visits = 0
    function coldWindow:GetChildren() visits = visits + 1 end
    NS.GenericWindows.prepareWindowMotion(coldWindow, coldOwner)
    Check(Content.IsWindow(coldWindow) and tracked[coldWindow][coldOwner]
        and not Menus.observers[coldWindow] and visits == 0,
        "hidden window preparation missed its opening watcher or traversed its children")
    coldWindow:Show()
    coldWindow:Fire("OnShow")
    local firstOpening = Content.records[coldWindow]
    Check(firstOpening and firstOpening.group.plays == 1 and firstOpening.alpha.Duration == 0.24
        and firstOpening.alpha.Smoothing == "IN_OUT" and visits == 0,
        "first show did not play one Extended fade before catalog painting")
    NS.GenericWindows.menuTrack(coldWindow, coldOwner, false, true)
    Check(firstOpening.group.plays == 1 and visits > 0,
        "the first catalog paint skipped menu discovery or replayed the opening")
    local initialVisits = visits
    coldWindow:SetSize(520, 410) -- no native OnSizeChanged: the size setter is what is followed
    Flush()
    Check(visits > initialVisits, "cold-prepared window stayed dormant after its first catalog paint")
    NS.GenericWindows.menuRelease(coldOwner)
    Check(not Content.IsWindow(coldWindow) and not tracked[coldWindow] and not firstOpening.group:IsPlaying(),
        "catalog disable did not release the prepared window")
    coldWindow:Hide()
    coldWindow:Show()
    coldWindow:Fire("OnShow")
    Check(firstOpening.group.plays == 1, "a disabled prepared window replayed its opening")
    Menus.Track(nativeWindow, duplicate)
    NS.GenericWindows.menuTrack(nativeWindow, owner, false, true)
    Menus.Track(otherWindow, owner, false, true)
    NS.GenericWindows.menuTrack(menu, owner, false, true)
    Check(Content.IsWindow(nativeWindow) and tracked[nativeWindow] and tracked[nativeWindow][owner]
        and tracked[menu] == nil,
        "Blizzard window effects were not scoped to explicit window adoption")
    Check(not Content.records[nativeWindow], "adopting an already visible window replayed the opening")
    local function Reopen(frame)
        frame:Hide()
        frame:Show()
        frame:Fire("OnShow")
        local record = Content.records[frame]
        return record ~= nil and record.group:IsPlaying()
    end
    theme.windowAnimations = "off"
    Check(not Reopen(nativeWindow) and Reopen(menu), "window Off also affected menus or let the window fade")
    windowBody:Fire("OnShow")
    Check(not Content.HasOpeningFade(windowBody) and not Content.records[windowBody],
        "window Off let its body fade on inherited show")
    Menus.SelectionChanged(Frame(nativeWindow))
    local selection = Content.records[windowBody]
    Check(selection and selection.group:IsPlaying(), "window Off suppressed an explicit tab fade")
    selection.group:Finish()
    theme.menuAnimations, theme.windowAnimations = false, nil
    Check(not Reopen(nativeWindow), "unset window animations ignored the legacy menu preference")
    theme.windowAnimations = "subtle"
    Check(Reopen(nativeWindow) and not Reopen(menu), "enabled window fade depended on menu animations")
    Menus.Track(nativeWindow, duplicate, false, true)
    Check(Reopen(nativeWindow), "duplicate window registration lost the active content owner")
    local opening = Content.records[nativeWindow]
    Check(opening.alpha.Duration == 0.12 and opening.alpha.Smoothing == "OUT", "Subtle opening changed timing")
    theme.menuAnimations, theme.windowAnimations = true, "extended"
    H.listeners[Content](Content, "motion", "windowAnimations")
    Check(Reopen(nativeWindow) and Content.records[nativeWindow] == opening
        and opening.alpha.Duration == 0.24 and opening.alpha.Smoothing == "IN_OUT",
        "Extended window opening did not reconfigure the cached fade")
    Check(Reopen(menu) and Content.records[menu].alpha.Duration == 0.12
        and Content.records[menu].alpha.Smoothing == "OUT", "Extended window opening changed menu fade timing")
    local writes, setDuration = 0, opening.alpha.SetDuration
    function opening.alpha:SetDuration(value)
        writes = writes + 1
        setDuration(self, value)
    end
    Check(Reopen(nativeWindow) and writes == 0, "same window mode rewrote cached fade timing")
    theme.menuAnimations, theme.windowAnimations = false, "subtle"
    H.listeners[Content](Content, "motion", "windowAnimations")
    Check(Reopen(nativeWindow) and writes == 1 and opening.alpha.Duration == 0.12
        and opening.alpha.Smoothing == "OUT", "Subtle mode retained Extended fade timing")
    theme.windowAnimations = "off"
    H.listeners[Content](Content, "motion", "windowAnimations")
    Check(not Content.records[nativeWindow].group:IsPlaying(), "Off retained an active window-opening fade")
    theme.windowAnimations, theme.reduceMotion = "extended", true
    Check(not Reopen(nativeWindow), "reduced motion failed to suppress a window fade")
    theme.menuAnimations, theme.windowAnimations, theme.reduceMotion = nil, nil, nil
    Menus.Release(owner, nativeWindow)
    Check(Content.IsWindow(nativeWindow) and tracked[nativeWindow] and tracked[nativeWindow][duplicate]
        and not tracked[nativeWindow][owner]
        and Content.IsWindow(otherWindow) and tracked[otherWindow][owner] and Reopen(nativeWindow),
        "targeted release lost a shared window or another window's transition owner")
    Menus.Release(duplicate, nativeWindow)
    Check(not Content.IsWindow(nativeWindow) and tracked[nativeWindow] == nil, "final release retained window effects")
    Menus.Release(owner)
    NS.WindowControlPolicy, NS.WindowMotion = nil, nil
    Flush()
end

-- Parent/child fades are exclusive for both native show notification orders.
Content.StopOwner(owner1)
local a, b = Frame(nil, true), Frame(nil, true)
b.parent = a
Content.Play(b, owner1, 1)
local childFade = Content.records[b]
Content.Play(a, owner1, 2)
Check(not childFade.group:IsPlaying(), "new ancestor left nested child fade active")
Content.Play(b, owner1, 3)
Check(not childFade.group:IsPlaying(), "child faded under active ancestor")
Content.records[a].group:Finish()
Content.Play(b, owner1, 4)
Check(childFade.group:IsPlaying(), "completed ancestor blocked child forever")
Check(not Content.Play(a, owner2, 5) and childFade.group:IsPlaying(),
    "refused foreign owner stopped another owner's descendant")
Content.StopOwner(owner1)

-- Native row shows can run before the window's show hook.
do
    local owner, root = {}, Frame(UIParent, true)
    root:Hide()
    local item, moved, hidden = Frame(root, true), Frame(root, true), Frame(root, true)
    local getSurface = NS.Registry.GetSurface
    NS.Registry.GetSurface = function(target)
        if target == item or target == moved or target == hidden then return { spec = { listItem = true } } end
        return getSurface(target)
    end
    Content.Watch(root, owner, true)
    for _, target in ipairs({ item, moved, hidden }) do Content.Watch(target, owner) end
    root:Show()
    for _, target in ipairs({ item, moved, hidden }) do target:Fire("OnShow") end
    Check(not Content.records[item], "covered row started a disposable fade")
    moved.parent = UIParent
    hidden:Hide()
    root:Fire("OnShow")
    Check(Content.records[root].group:IsPlaying() and not Content.records[item] and not Content.records[hidden],
        "window opening lost coverage or replayed a hidden row")
    Check(Content.records[moved].group:IsPlaying(), "reparented row lost its independent fade")
    Content.records[root].group:Finish()
    item:Hide()
    item:Show()
    item:Fire("OnShow")
    Check(Content.records[item].group:IsPlaying(), "later row show lost its own fade")
    Content.UnwatchOwner(owner)

    -- Release can race the parent's OnShow. A new owner adopts the visible
    -- row without inheriting the old owner's pending animation.
    local old, new = {}, {}
    root:Hide()
    Content.Watch(root, old, true)
    Content.Watch(hidden, old)
    root:Show()
    hidden:Show()
    hidden:Fire("OnShow")
    Check(Content.watchers[root].pending[hidden], "row did not await the opening")
    Content.Unwatch(old, hidden)
    Content.Watch(hidden, new)
    Content.UnwatchOwner(old)
    Check(not Content.records[hidden] and not Content.watchers[hidden].opening, "released row replayed under a new owner")
    root:Hide()
    Content.Watch(root, new, true)
    root:Show()
    hidden:Fire("OnShow")
    Content.UnwatchOwner(new)
    Check(not Content.records[hidden] and not next(Content.watchers[root].pending)
        and not Content.watchers[hidden].opening, "bulk release left an orphaned opening")
    NS.Registry.GetSurface = getSurface
end

-- Sibling rows share their parent's chain, but a reused row can change parents.
do
    local owner, reads = {}, 0
    local list = Frame(Frame(nil, true), true)
    local getParent = list.GetParent
    function list:GetParent()
        reads = reads + 1
        return getParent(self)
    end
    local first = Frame(list, true)
    Content.Play(first, owner, 1)
    for token = 2, 12 do
        Check(Content.Play(Frame(list, true), owner, token), "sibling fade was refused")
    end
    Check(reads <= 11, "sibling fades climbed past the shared list")
    local ancestor = Frame(list, true)
    first:SetParent(ancestor)
    Check(Content.Play(ancestor, owner, 13) and not Content.records[first].group:IsPlaying(),
        "moved list child escaped its new ancestor")
    Content.StopOwner(owner)
end

-- An independent fade reads the candidate's chain once. A sole retarget needs no walk.
do
    local owner, targetReads = {}, 0
    for token = 1, 8 do
        Check(Content.Play(Frame(nil, true), owner, token), "independent fade was refused")
    end
    local target = Frame(Frame(nil, true), true)
    local getParent = target.GetParent
    function target:GetParent()
        targetReads = targetReads + 1
        return getParent(self)
    end
    Check(Content.Play(target, owner, 9) and targetReads == 1,
        "parallel fades repeated the candidate parent walk")
    Content.StopOwner(owner)

    Check(Content.Play(target, owner, 10), "fresh fade was refused")
    targetReads = 0
    Check(Content.Play(target, owner, 11) and targetReads == 0,
        "sole active fade retarget walked its parent chain")
    Content.StopOwner(owner)
end

-- Legacy wheel/render retarget keeps native offset and thumb drag direct.
local scroll, scrollChild, bar = Frame(nil, true), Frame(nil, true), Frame(nil, true)
scroll.kind, scroll.scrollChild, scrollChild.parent = "ScrollFrame", scrollChild, scroll
scroll.scrollOffset = 0
Legacy.Track(scroll, owner1, bar)
scroll.scrollOffset = 42
scroll:Fire("OnVerticalScroll", 42)
local travel = Legacy.states[scroll].current
Check(travel and travel.move.y == -42 and travel.group.reverse and travel.move.Duration == 0.11,
    "legacy wheel did not receive finite render smoothing")
travel.group.progress = 0.5
scroll.scrollOffset = 84
scroll:Fire("OnVerticalScroll", 84)
Check(travel.move.y == -63, "legacy rapid wheel lost current visual offset")
-- Forever's SmartNavigation reads GetScript("OnMouseDown"/"OnMouseUp") of every
-- non-Button it scans (Blizzard_GamepadSmartNavigation/Utility.lua:196-206): the
-- legacy Slider carries no skin handler. A drag is a global press over the bar,
-- held until the global release.
Check(not bar.hooks.OnMouseDown and not bar.hooks.OnMouseUp,
    "legacy bar got a mouse handler Forever's SmartNavigation reads")
function bar:IsMouseOver() return self.mouseOver == true end
legacyEvents:Fire("OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
Check(travel.group:IsPlaying() and not legacyEvents.events.GLOBAL_MOUSE_UP,
    "a press away from the legacy bar started a drag")
bar.mouseOver = true
legacyEvents:Fire("OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
Check(not travel.group:IsPlaying(), "legacy thumb drag retained smoothing")
Check(legacyEvents.events.GLOBAL_MOUSE_UP, "legacy drag did not watch for the mouse release")
scroll.scrollOffset = 100
scroll:Fire("OnVerticalScroll", 100)
Check(not travel.group:IsPlaying() and scroll.scrollOffset == 100, "legacy drag changed native scroll ownership")
bar.mouseOver = false
legacyEvents:Fire("OnEvent", "GLOBAL_MOUSE_UP", "LeftButton")
Check(not legacyEvents.events.GLOBAL_MOUSE_UP, "legacy drag kept watching after the mouse release")
scroll.scrollOffset = 120
scroll:Fire("OnVerticalScroll", 120)
Check(travel.group:IsPlaying(), "legacy wheel did not resume after drag")
local groups = #H.groups
scroll.scrollOffset = 140
scroll:Fire("OnVerticalScroll", 140)
Check(#H.groups == groups, "warm legacy wheel created more animation groups")
-- Global presses are watched only while a safe tracked bar shows and smooth
-- scrolling is enabled; combat keeps safe visible interaction available.
local function WatchingPresses() return legacyEvents.events.GLOBAL_MOUSE_DOWN == true end
Check(WatchingPresses(), "a shown legacy bar did not watch for presses")
bar:Hide()
Check(not WatchingPresses(), "hiding the last legacy bar kept watching every mouse press")
bar:Show() bar:Fire("OnShow")
Check(WatchingPresses(), "a legacy bar shown again did not watch for presses")
legacyEvents:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
Check(WatchingPresses() and travel.group:IsPlaying(), "combat removed safe legacy scrolling")
bar.protected = true
legacyEvents:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
Check(not WatchingPresses(), "unsafe legacy bar kept watching every mouse press")
bar.protected = false
scroll.protected = true
legacyEvents:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
Check(not travel.group:IsPlaying(), "unsafe legacy root retained its animation")
scroll.protected = false
legacyEvents:Fire("OnEvent", "PLAYER_REGEN_ENABLED")
Check(WatchingPresses(), "combat end did not watch the shown legacy bar again")
NS.DB.enabled = false
H.listeners[Legacy](Legacy, "adapter", "master")
Check(not WatchingPresses(), "the disabled skin kept watching every mouse press")
NS.DB.enabled = true
H.listeners[Legacy](Legacy, "adapter", "master")
Check(WatchingPresses(), "the re-enabled skin did not watch the shown legacy bar")
NS.DB.theme.smoothScrolling = false
scroll.scrollOffset = 160
scroll:Fire("OnVerticalScroll", 160)
Check(not travel.group:IsPlaying(), "smooth-scroll off retained legacy transform")
NS.DB.theme.smoothScrolling = nil
Legacy.ReleaseOwner(owner1)
Check(not WatchingPresses(), "a released legacy owner kept watching every mouse press")
scroll:Fire("OnVerticalScroll", 180)
Check(not travel.group:IsPlaying(), "released legacy owner resumed animation")

-- Cold registration and gestures use the same safe paths during lockdown.
local wasLocked = NS.IsCombatLocked
NS.IsCombatLocked = function() return true end
NS.Motion.combat = true
local combatWindow, combatChild = Frame(UIParent, true), Frame(nil, true)
combatChild.parent, combatWindow.Content = combatWindow, combatChild
combatWindow.children = { combatChild }
Check(Menus.Track(combatWindow, "combat-window"), "cold safe menu registration failed during combat")
combatWindow:Fire("OnShow")
Check(Content.records[combatWindow].group:IsPlaying(), "cold combat menu did not animate opening")
Menus.Release("combat-window", combatWindow)
local coldScroll, coldChild = Frame(nil, true), Frame(nil, true)
coldScroll.kind, coldScroll.scrollChild, coldChild.parent = "ScrollFrame", coldChild, coldScroll
Legacy.Track(coldScroll, "combat-scroll")
coldScroll:Fire("OnVerticalScroll", 50)
Check(Legacy.states[coldScroll].current.group:IsPlaying(), "cold safe legacy scroll failed during combat")
Legacy.states[coldScroll].current.group:Finish()
Check(not next(Legacy.active), "completed legacy animation retained active combat work")
coldScroll:Hide()
Legacy.ReleaseOwner("combat-scroll")
NS.Motion.combat, NS.IsCombatLocked = false, wasLocked

-- Historical hidden scrolls contribute no combat native calls or scan cost.
local function ScrollEdgeSteps()
    local steps = 0
    debug.sethook(function() steps = steps + 1 end, "", 1)
    legacyEvents:Fire("OnEvent", "PLAYER_REGEN_DISABLED")
    legacyEvents:Fire("OnEvent", "PLAYER_REGEN_ENABLED")
    debug.sethook()
    return steps
end
local scrollBase, hiddenStops, hiddenProbes = ScrollEdgeSteps(), 0, 0
for index = 1, 64 do
    local hidden, child, rail = Frame(nil, true), Frame(nil, true), Frame(nil, true)
    hidden.kind, hidden.scrollChild, child.parent = "ScrollFrame", child, hidden
    Check(Legacy.Track(hidden, "hidden-scrolls", rail), "hidden-scroll budget fixture failed")
    hidden:Fire("OnVerticalScroll", 40)
    hidden:Hide() rail:Hide()
    local group = Legacy.states[hidden].current.group
    local stop = group.Stop
    function group:Stop() hiddenStops = hiddenStops + 1 return stop(self) end
    for _, frame in ipairs({ hidden, child, rail }) do
        function frame:IsForbidden() hiddenProbes = hiddenProbes + 1 return false end
    end
end
hiddenStops, hiddenProbes = 0, 0
local scrollPopulated = ScrollEdgeSteps()
Check(hiddenStops == 0 and hiddenProbes == 0, "combat touched historical hidden legacy scrolls")
Check(scrollPopulated <= scrollBase + 32, "combat scanned historical hidden legacy scrolls")
Check(not WatchingPresses(), "historical hidden scrolls retained a global input listener")
print("BUDGET legacy-scroll hidden64 native=0 VM " .. scrollBase .. " -> " .. scrollPopulated)
Legacy.ReleaseOwner("hidden-scrolls")

-- ScrollFrameTemplate already owns a modern controller; never smooth it twice.
local modernFrame, modernChild, modernBar = Frame(), Frame(), Frame()
modernFrame.kind, modernFrame.scrollChild, modernFrame.scrollOffset = "ScrollFrame", modernChild, 0
modernFrame.ScrollBar, modernChild.parent = modernBar, modernFrame
modernBar.CanInterpolateScroll = function() return true end
Legacy.Track(modernFrame, owner1)
modernFrame:Fire("OnVerticalScroll", 42)
Check(nativeTracks[modernBar] == owner1 and not Legacy.states[modernFrame],
    "native modern ScrollFrame controller was smoothed twice")

-- Authored popups keep the host's styled scrolling and only adopt content fades.
-- RegisterMenu's contentOnly flag reaches this real provider unchanged.
local function CheckPopupScrollOwnership(contentOnly)
    local popup, pane, child, rail = Frame(), Frame(), Frame(), Frame()
    pane.parent, child.parent, rail.parent = popup, pane, popup
    popup.children, pane.children = { pane, rail }, { child }
    pane.kind, pane.scrollChild, pane.scrollOffset = "ScrollFrame", child, 0
    pane._msuf2ScrollBar = rail
    local owner = {}
    Check(Menus.Track(popup, owner, contentOnly), "authored popup motion refused")
    popup:Hide() popup:Show() -- a Suite popup has no native OnShow: its Show call opens it
    local fade = Content.records[popup]
    Check(fade and fade.group:IsPlaying(), "popup lost its opening content fade")
    local beforeScroll = #H.groups
    pane.scrollOffset = 64
    pane:Fire("OnVerticalScroll", 64)
    rail:Fire("OnMouseDown", "LeftButton")
    pane.scrollOffset = 96
    pane:Fire("OnVerticalScroll", 96)
    if contentOnly then
        Check(not Legacy.states[pane] and #H.groups == beforeScroll,
            "content-only popup adopted or translated the host's scrolling")
        Check(pane.scrollOffset == 96 and fade.group:IsPlaying(),
            "host scroll or thumb drag changed the offset or popup fade")
    else
        local state = Legacy.states[pane]
        Check(state and state.current and state.current.group:IsPlaying(),
            "ordinary menu discovery stopped adopting legacy scrolling")
    end
    Menus.Release(owner, popup)
    Check(not fade.group:IsPlaying(), "popup release retained its content fade")
end
CheckPopupScrollOwnership(true)
CheckPopupScrollOwnership(false)

-- Actual programmatic modern and legacy tab events, preserving callbacks.
NS.ControlSkin = { states = {}, SetTabMotionProvider = function(track) NS.ControlSkin.track = track end,
    Refresh = function(tab, selected) NS.Surface.SetActive(tab, selected) return true end }
local selected = {}
NS.Surface = { SetActive = function(tab, value) selected[tab] = value end }
-- TabMotion dedupes repaints per client frame; each selection here is a new frame.
local frameTime, previousTime = 0, GetTime
GetTime = function() frameTime = frameTime + 1 return frameTime end
Load("Rendering/TabMotion.lua")
local tab = Frame(window, true)
function tab:SetTabSelected(value) self.nativeSelected = value end
NS.ControlSkin.states[tab] = { enabled = true, kind = "minimalTab" }
NS.ControlSkin.track(tab)
tab:SetTabSelected(true)
Check(tab.nativeSelected and selected[tab] == true, "native SetTabSelected missed skin selection")
PanelTemplates_DeselectTab(tab)
Check(selected[tab] == false, "legacy programmatic deselection missed skin")
PanelTemplates_SelectTab(tab)
Check(selected[tab] == true, "legacy programmatic selection missed skin")
NS.Motion.combat = true
tab:SetTabSelected(false)
Check(selected[tab] == false, "safe tab selection stopped updating during combat")
tab.protected = true
tab:SetTabSelected(true)
Check(selected[tab] == false, "protected tab was animated during combat")
tab.protected, NS.Motion.combat = false, false
GetTime = previousTime

-- Finished Settings event picks the visible list/canvas, including addon pages.
local changed, releaseSettings
NS.Checkmarks.SetSettingsMotionProvider = function(changedCallback, releaseCallback)
    changed, releaseSettings = changedCallback, releaseCallback
end
Load("Rendering/MenuMotion.lua")
Menus = NS.MenuMotion
local settings, vertical, canvas = Frame(), Frame(), Frame()
settings.GetSettingsList, settings.GetSettingsCanvas = function() return vertical end, function() return canvas end
vertical.shown, canvas.shown = true, false
local settingsState, category = { settingsPanel = settings }, {}
changed(settingsState, category)
Check(Content.records[vertical] and Content.records[vertical].group:IsPlaying(), "vertical Settings page did not fade")
vertical:Hide()
canvas.shown = true
changed(settingsState, {})
Check(Content.records[canvas] and Content.records[canvas].group:IsPlaying(), "addon Settings canvas did not fade")
releaseSettings(settingsState)
Check(not Content.records[canvas].group:IsPlaying(), "Settings release retained content animation")

-- Real Ace registration, pool reuse and late-loaded config windows.
NS.DB.skins = {}
local gui = { RegisterAsWidget = Noop, RegisterAsContainer = Noop, Release = Noop }
local dialog = { OpenFrames = {} }
function dialog:Open(name, container) self.OpenFrames[name] = container or self.OpenFrames[name] end
LibStub = { GetLibrary = function(_, name) return name == "AceGUI-3.0" and gui or dialog end }
local paints, restores = {}, {}
NS.GenericWindows.ApplyFrame = function(frame, owner)
    paints[frame] = (paints[frame] or 0) + 1
    Menus.Track(frame, owner)
    return true
end
NS.GenericWindows.Disable = function(owner) restores[owner] = true Menus.Release(owner) end
local function Widget(kind)
    local widget = { type = kind, frame = Frame(), content = Frame(), OnAcquire = Noop, AddChild = Noop }
    widget.frame.Content, widget.frame.children = widget.content, { widget.content }
    widget.content.parent = widget.frame
    return widget
end
local existing = Widget("Frame")
dialog.OpenFrames.Existing = existing
NS.AddonSkins = { IsEnabled = function() return NS.DB.enabled end, ResolveApp = Noop, Origin = Noop, cooperative = {},
    GetLook = Noop, WindowMode = function(_, mode) return mode end }
NS.AddonSkinVisuals = { UseLook = Noop }
NS.AceWidgets = { Apply = Noop, Release = Noop }
Load("Adapters/AddonMenus.lua")
Flush()
Check(paints[existing.frame] == 1, "already open AceConfig menu was missed")
local config = Widget("Frame")
gui:RegisterAsContainer(config)
config:OnAcquire()
Flush()
Check(paints[config.frame] == 1, "AceGUI root acquire was not coalesced")
local edit = Widget("EditBox")
gui:RegisterAsWidget(edit)
edit:OnAcquire()
Flush()
Check(not paints[edit.frame], "ordinary Ace widget was styled as an independent window")
local tabs = Widget("TabGroup")
function tabs:SelectTab(value) self.nativeToken = value self.content.painted = value end
tabs.parent, tabs.frame.parent = config, config.content
gui:RegisterAsContainer(tabs)
config:AddChild(tabs)
Flush()
config.content.children = { tabs.frame }
Menus.Track(config.frame, NS.AddonMenus.widgets[config].owner)
tabs:SelectTab("two")
Check(tabs.nativeToken == "two" and tabs.content.painted == "two", "Ace native tab callback was replaced")
gui:Release(config)
local configOwner = NS.AddonMenus.widgets[config].owner
Check(restores[configOwner], "Ace pool release retained owner")
config:OnAcquire()
Flush()
Check(paints[config.frame] >= 2, "pooled Ace config could not reacquire")
-- Pooled subcontainers must release their prior content owner even while both roots stay open.
local firstRoot, secondRoot, pooledTabs = Widget("Frame"), Widget("Frame"), Widget("TabGroup")
firstRoot.frame.Content, secondRoot.frame.Content, pooledTabs.frame.Content = nil, nil, nil
function pooledTabs:SelectTab(value) self.nativeToken = value end
gui:RegisterAsContainer(firstRoot)
gui:RegisterAsContainer(secondRoot)
gui:RegisterAsContainer(pooledTabs)
pooledTabs.parent, pooledTabs.frame.parent = firstRoot, firstRoot.content
firstRoot.content.children = { pooledTabs.frame }
firstRoot:AddChild(pooledTabs)
Flush()
pooledTabs:SelectTab("before")
local pooledFade = assert(Content.records[pooledTabs.content])
pooledFade.group:Finish()
pooledTabs.frame:Hide()
pooledTabs.content:Hide()
pooledTabs.frame.parent = UIParent
gui:Release(pooledTabs)
firstRoot.content.children = {}
pooledTabs.parent, pooledTabs.frame.parent = secondRoot, secondRoot.content
secondRoot.content.children = { pooledTabs.frame }
pooledTabs.frame:Show()
pooledTabs.content:Show()
pooledTabs:OnAcquire()
secondRoot:AddChild(pooledTabs)
Flush()
local pooledPlays = pooledFade.group.plays
pooledTabs:SelectTab("after")
Check(pooledFade.group.plays == pooledPlays + 1, "pooled Ace TabGroup cannot fade under a different config root")

-- Ace upgrades libraries in place: only replaced functions receive fresh hooks.
local addonEvents
for _, frame in ipairs(H.frames) do
    if frame.events.ADDON_LOADED then addonEvents = frame end
end
local installed = gui.RegisterAsContainer
addonEvents:Fire("OnEvent", "ADDON_LOADED", "Unrelated")
Check(gui.RegisterAsContainer == installed, "unchanged Ace method was hooked twice")
gui.RegisterAsContainer, gui.RegisterAsWidget, gui.Release = Noop, Noop, Noop
dialog.Open = function(self, name, widget) self.OpenFrames[name] = widget end
addonEvents:Fire("OnEvent", "ADDON_LOADED", "NewerAce")
local upgraded = Widget("Frame")
gui:RegisterAsContainer(upgraded)
local custom = Widget("CustomConfig")
dialog:Open("Upgraded", custom)
Flush()
Check(paints[upgraded.frame] == 1 and paints[custom.frame] == 1, "in-place Ace upgrade lost menu observers")

NS.DB.enabled = false
for owner, callback in pairs(H.listeners) do callback(owner, "adapter", "master") end
Flush()
Check(restores[configOwner] and not Menus.OwnerFor(upgraded.content), "master disable retained external menu skins")
NS.DB.enabled = true
Check(H.ForeignWrites() == 0, "coverage providers wrote native alpha or anchors")
for _, frame in ipairs(H.frames) do Check(not frame.scripts.OnUpdate, "coverage introduced idle frame polling") end
print("Suite menu coverage (" .. (arg[2] or "Mainline") .. "): " .. checks .. " checks passed")
