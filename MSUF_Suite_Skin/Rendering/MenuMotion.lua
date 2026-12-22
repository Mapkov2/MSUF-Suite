local _, NS = ...

-- Cold, bounded walks start only at explicitly adopted menu roots. Existing
-- row callbacks register deeper lists without scanning UIParent or globals.
local Menus = { states = setmetatable({}, { __mode = "k" }) }
NS.MenuMotion = Menus
local Safety, Content = NS.Safety, NS.ContentMotion
local HasSecret = hasanysecretvalues
-- Forever may expose only the scalar native predicate. Keep the same guard
-- on every slot without bouncing through Platform.Public for every field.
local IsSecret = issecretvalue or function(value) return not Safety.Public(value) end
local bodyKeys = { "Content", "content", "ContentFrame", "PanelContainer" }
local emptyChildren = {}
local PrivateBranch = NS.GenericWindows.IsPrivateMenuBranch
local walk, children, Schedule, Observe

local function Safe(frame)
    if not Safety.CanCreateRegions(frame) then return end
    local kind = Safety.Read(frame, "GetObjectType")
    if kind and kind ~= "GameTooltip" and Safety.HasMethod(frame, "HookScript") then return kind end
end

-- Every modern list, quest collection and channel collection has one of
-- these three public fields. Ordinary widgets cannot bind a motion provider.
local function NoMotionBinding(frame)
    local provider, quest, channel = frame.GetDataProvider, frame.headerFramePool, frame.headerButtonPool
    if HasSecret then
        if HasSecret(provider, quest, channel) then return false end
    elseif IsSecret(provider) or IsSecret(quest) or IsSecret(channel) then return false end
    return provider == nil and quest == nil and channel == nil
end

local function TrackChecked(frame, owner, kind)
    if kind ~= "ScrollFrame" and NoMotionBinding(frame) then return false, false end
    -- A map canvas (MapCanvasScrollControllerMixin) eases its own pan and zoom, and a zoom
    -- jumps its offset: a leaf without scroll motion, its pooled pins are no menu content.
    if kind == "ScrollFrame" and Safety.HasMethod(frame, "SetNormalizedVerticalScroll") then return true, false end
    if NS.Client.isForever and NS.ForeverGroupFinder.IsActivityList(frame) then return false, false end
    local collection = NS.CollapseCollections.Track(frame, owner)
    if Safety.HasMethod(frame, "GetDataProvider") and Safety.HasMethod(frame, "RegisterCallback") then
        NS.ResultMotion.Track(frame, owner)
        NS.ScrollMotion.Track(frame, owner)
        return true, true
    elseif kind == "ScrollFrame" then
        NS.LegacyScrollMotion.Track(frame, owner)
        return false, true
    end
    return false, collection == true
end

function Menus.TrackTarget(frame, owner)
    local kind = Safe(frame)
    if kind and TrackChecked(frame, owner, kind) then return true end
end

-- Only discovery retains these public identities. Protection and visibility
-- are read again on every pass; no native/secret result is cached for painting.
-- Read the optional motion capabilities once per pass. No identity is used
-- until the entire tuple is public, including the optional collection pools.
local function ShapeFields(record, remember)
    local frame, values = record.frame, record
    local provider, callback = frame.GetDataProvider, frame.RegisterCallback
    local animation, scroll = frame.CreateAnimationGroup, frame.GetScrollChild
    local headers, titles = frame.headerFramePool, frame.titleFramePool
    local buttons, channels = frame.headerButtonPool, frame.communityChannelButtonPool
    if not remember and not record.bodies and not record.leaf then
        local content, lower, panel, container = frame.Content, frame.content, frame.ContentFrame, frame.PanelContainer
        if HasSecret then
            if HasSecret(provider, callback, animation, scroll, headers, titles, buttons, channels, content, lower, panel, container) then return false end
        elseif IsSecret(provider) or IsSecret(callback) or IsSecret(animation) or IsSecret(scroll)
            or IsSecret(headers) or IsSecret(titles) or IsSecret(buttons) or IsSecret(channels)
            or IsSecret(content) or IsSecret(lower) or IsSecret(panel) or IsSecret(container) then return false end
        if content ~= nil or lower ~= nil or panel ~= nil or container ~= nil then return false end
    elseif HasSecret then
        if HasSecret(provider, callback, animation, scroll, headers, titles, buttons, channels) then return false end
    elseif IsSecret(provider) or IsSecret(callback) or IsSecret(animation) or IsSecret(scroll)
        or IsSecret(headers) or IsSecret(titles) or IsSecret(buttons) or IsSecret(channels) then return false end
    if remember then
        values[1], values[2], values[3], values[4] = provider, callback, animation, scroll
        values[5], values[6], values[7], values[8] = headers, titles, buttons, channels
        return true
    end
    return provider == values[1] and callback == values[2] and animation == values[3] and scroll == values[4]
        and headers == values[5] and titles == values[6] and buttons == values[7] and channels == values[8]
end

local function NoBodies(frame)
    local content, lower, panel, container = frame.Content, frame.content, frame.ContentFrame, frame.PanelContainer
    if HasSecret then
        if HasSecret(content, lower, panel, container) then return end
    elseif IsSecret(content) or IsSecret(lower) or IsSecret(panel) or IsSecret(container) then return false end
    return content == nil and lower == nil and panel == nil and container == nil
end

local function Bodies(record, remember, owner)
    local frame, values = record.frame, record.bodies
    local content, lower, panel, container = frame.Content, frame.content, frame.ContentFrame, frame.PanelContainer
    if HasSecret then
        if HasSecret(content, lower, panel, container) then return false end
    elseif IsSecret(content) or IsSecret(lower) or IsSecret(panel) or IsSecret(container) then return false end
    if remember then
        values[1], values[2], values[3], values[4] = content, lower, panel, container
        record.hasBodies = false
    elseif not record.hasBodies then
        return content == nil and lower == nil and panel == nil and container == nil
    elseif content ~= values[1] or lower ~= values[2] or panel ~= values[3] or container ~= values[4] then return false end
    for index = 1, #bodyKeys do
        local body = record.bodies[index]
        if remember and body ~= nil then record.hasBodies = true end
        local kind = body ~= nil and body ~= record.frame and Safe(body) or nil
        if remember then record.bodyKinds[index] = kind elseif record.bodyKinds[index] ~= kind then return false end
        if kind then
            local method = Safety.Field(body, "CreateAnimationGroup")
            if not Safety.Public(method) then return false end
            if remember then record.bodyMethods[index] = method elseif record.bodyMethods[index] ~= method then return false end
        elseif remember then record.bodyMethods[index] = nil end
        if not remember and record.watched[index] then
            local watch = Content.watchers[body]
            if not watch or not watch.owners[owner] then return false end
        end
    end
    return true
end

local function SameChildrenChunk(children, offset, n, c1, c2, c3, c4, c5, c6, c7, c8, ...)
    if children[offset] ~= c1 then return false end
    if n >= 2 and children[offset + 1] ~= c2 then return false end
    if n >= 3 and children[offset + 2] ~= c3 then return false end
    if n >= 4 and children[offset + 3] ~= c4 then return false end
    if n >= 5 and children[offset + 4] ~= c5 then return false end
    if n >= 6 and children[offset + 5] ~= c6 then return false end
    if n >= 7 and children[offset + 6] ~= c7 then return false end
    if n >= 8 and children[offset + 7] ~= c8 then return false end
    if n > 8 then return SameChildrenChunk(children, offset + 8, n - 8, ...) end
    return true
end

local function SamePublicChildrenChunk(Public, children, offset, n, c1, c2, c3, c4, c5, c6, c7, c8, ...)
    if not Public(c1) or children[offset] ~= c1 then return false end
    if n >= 2 and (not Public(c2) or children[offset + 1] ~= c2) then return false end
    if n >= 3 and (not Public(c3) or children[offset + 2] ~= c3) then return false end
    if n >= 4 and (not Public(c4) or children[offset + 3] ~= c4) then return false end
    if n >= 5 and (not Public(c5) or children[offset + 4] ~= c5) then return false end
    if n >= 6 and (not Public(c6) or children[offset + 5] ~= c6) then return false end
    if n >= 7 and (not Public(c7) or children[offset + 6] ~= c7) then return false end
    if n >= 8 and (not Public(c8) or children[offset + 7] ~= c8) then return false end
    if n > 8 then return SamePublicChildrenChunk(Public, children, offset + 8, n - 8, ...) end
    return true
end

local function SameChildren(record, ...)
    local count = select("#", ...)
    -- The discovery walk uses Safety.Call, which represents no returns as
    -- one nil. The warm path can recognize an empty native tuple directly.
    if count == 0 then return record.count == 1 and record.children == emptyChildren end
    if record.count ~= count then return false end
    if record.count == 1 then
        local child = ...
        return Safety.Public(child) and record.children[1] == child
    end
    if HasSecret then
        if HasSecret(...) then return false end
        if count > 32 then return SameChildrenChunk(record.children, 1, count, ...) end
        for index = 1, record.count do
            if record.children[index] ~= select(index, ...) then return false end
        end
        return true
    end
    if count > 32 then return SamePublicChildrenChunk(Safety.Public, record.children, 1, count, ...) end
    for index = 1, record.count do
        local child = select(index, ...)
        if not Safety.Public(child) or record.children[index] ~= child then return false end
    end
    return true
end

-- Map details live under QuestsFrame. The legend uses QuestLog.SetDisplayMode.
-- Social and finder tabs use native show handlers.
local questTabs = { "EventsFrame", "MapLegend", "DetailsFrame", "CampaignOverview" } -- last two under QuestsFrame
local nativeTabs = {
    WorldMapFrame = questTabs, QuestMapFrame = questTabs,
    FriendsFrame = { "IgnoreListWindow", "WhoFrame", "QuickJoinFrame", "RecruitAFriendFrame" },
    PVEFrame = { "LFGListPVEStub", "RaidFinderFrame", "ScenarioFinderFrame", "LFDParentFrame" },
    -- Browse can stop in native activity filtering before its show hook.
    LFGParentFrame = { "LFGWhoListFrame", "LFGListingFrame" },
}

local function NativeTabs(state)
    local name = state.tabRoot
    if not name then return end
    local root = Safety.Field(_G, name)
    if not Safety.Public(root) or root ~= state.root then return end
    if name == "LFGParentFrame" and NS.Client.isForever then
        return NS.ForeverGroupFinder.ObservedTabs(root) or nativeTabs[name], root
    end
    if name == "WorldMapFrame" then
        local log = Safety.Field(root, "QuestLog")
        if not Safety.Public(log) or Safety.Read(log, "GetParent") ~= root or not Safe(log) then return end
        return questTabs, log
    end
    if name == "PVEFrame" then
        local group = Safety.Field(_G, "GroupFinderFrame")
        if not Safety.Public(group) or Safety.Read(group, "GetParent") ~= root or not Safe(group) then return end
        return nativeTabs[name], group
    end
    return nativeTabs[name], root
end

local function PaneDepth(state, pane)
    local depth = state.paneDepth or 1
    if state.questPages and (pane == state.paneKeys[3] or pane == state.paneKeys[4]) then return depth + 1 end
    return depth
end

local function PaneAttached(state, pane)
    local parent = state.paneParent or state.root
    local host = parent
    if PaneDepth(state, pane) > (state.paneDepth or 1) then
        host = state.questPages
        if Safety.Read(host, "GetParent") ~= parent or not Safe(host) then return false end
    end
    return Safety.Read(pane, "GetParent") == host and (parent == state.root
        or Safety.Read(parent, "GetParent") == state.root and Safe(parent) ~= nil)
end

-- A named pane can be replaced without changing the native child count.
local function SyncDeferredPanes(state)
    local adapter, active = NS.CommunitiesSkin, NS.CommunitiesSkin.activeState
    local pages = state.pageOwner == state.owner and state.pages
    local tabs, parent
    if not pages and state.tabRoot then tabs, parent = NativeTabs(state) end
    local quests
    if tabs == questTabs then
        quests = Safety.Field(parent, "QuestsFrame")
        if not Safety.Public(quests) or Safety.Read(quests, "GetParent") ~= parent or not Safe(quests) then quests = nil end
    end
    if parent ~= state.paneParent or tabs ~= state.nativeTabs or quests ~= state.questPages then
        state.questPages = quests
        state.paneParent, state.nativeTabs = parent, tabs
        state.panes, state.paneKeys, state.discover = nil, nil, true
        state.paneDepth = parent and parent ~= state.root and 2 or nil
    end
    if not pages and not tabs and (not active or not active.active or active.frame ~= state.root
        or state.root ~= CommunitiesFrame or not NS.Client.isForever) then
        if state.panes then state.panes, state.paneKeys, state.discover = nil, nil, true end
        return
    end
    local keys = pages or tabs or adapter.deferredMotionPanes
    local previous = state.paneKeys or {}
    state.paneKeys = previous
    for index = 1, #keys do
        local key = keys[index]
        local host = parent or state.root
        local source = tabs and key ~= "IgnoreListWindow" and _G or state.root
        if tabs == questTabs then
            if index > 2 then host = quests end
            source = host
        end
        local pane = Safety.Field(source, key)
        if not Safety.Public(pane) or type(pane) ~= "table" then pane = nil
        elseif pages or tabs then
            if Safety.Read(pane, "GetParent") ~= host or not NS.AdapterKit.HasShowHandler(pane)
                and not (tabs == questTabs and key == "MapLegend" and NS.WorldMapSkin.WatchesLegend(state.root)) then pane = nil end
        elseif not adapter.CanDeferMotionPane(active, key, pane) then pane = nil end
        if previous[index] ~= pane then
            previous[index], state.discover = pane, true
            state.panes = nil
        end
    end
    if not state.panes then
        state.panes = {}
        for index = 1, #keys do
            local pane = previous[index]
            if pane then state.panes[pane] = true end
        end
    elseif not state.discover then
        for pane, status in pairs(state.panes) do
            if status == "hidden" and Safety.Read(pane, "IsShown") ~= false then
                state.discover = true
                return
            end
        end
    end
end

local function Current(state, first, last)
    if not (first or state.reusable) or state.cacheOwner ~= state.owner then return false end
    local records, canCreate = state.records, Safety.CanCreateRegions
    for index = first or 1, last or state.length do
        local record = records[index]
        -- Object type and HookScript never change for a live widget, so a
        -- record keeps its kind. Forbidden, protection and compositor answers
        -- are read again on every pass; an unsafe frame that became safe still
        -- forces discovery.
        if record.kind then
            if not canCreate(record.frame) then return false end
            if not ShapeFields(record, false) then return false end
            if not record.leaf then
                if record.bodies and not Bodies(record, false, state.owner) then return false end
                -- A dynamic field above can revoke access. Check again at the
                -- getter, even for an empty node. Counts never prove identity.
                if not record.terminal then
                    local frame = record.frame
                    if record.count == 0 then
                        if Safety.Read(frame, "GetNumChildren") ~= 0 then return false end
                    else
                        local getter = Safety.GetMethod(frame, "GetChildren")
                        if getter then
                            if not SameChildren(record, getter(frame)) then return false end
                        elseif not SameChildren(record) then return false end
                    end
                end
            end
        elseif Safe(record.frame) then return false end
    end
    return true
end

local function RefreshTargets(state)
    -- Existing lists may replace a provider/scroll partner without changing
    -- their frame tree. Their native binding owners still reconcile each edge.
    local targets = state.targets
    if not targets then return end
    for index = 1, #targets do
        if not next(state.owners) then return end
        Menus.TrackTarget(targets[index], state)
    end
end

local function ReleaseMotionTarget(owner)
    NS.ResultMotion.ReleaseOwner(owner)
    NS.ScrollMotion.ReleaseOwner(owner)
    NS.LegacyScrollMotion.ReleaseOwner(owner)
    NS.AddonListMotion.DisableOwner(owner)
end

local function ScanNow(state)
    if not next(state.owners) or not Safe(state.root) or Safety.Read(state.root, "IsVisible") ~= true then
        state.completed = true
        return
    end
    -- Catalog preparation may precede the first OnShow observer.
    state.rootHidden = nil
    SyncDeferredPanes(state)
    if not state.discover and Current(state) then RefreshTargets(state) state.completed = true return end
    state.replay = not state.discover and state.cacheOwner == state.owner and state.sections
    state.sections, state.dynamic = nil, 0
    state.discover, state.reusable, state.buildValid, state.length = false, false, true, 0
    state.budget, state.edges, state.content = 480, 0, nil
    if state.panes then
        -- This is already a cold rebuild. Spend its finite budget on the
        -- currently visible panes; their persistent OnShow hooks cover reuse.
        for pane in pairs(state.panes) do state.panes[pane] = true end
    end
    if state.targets then wipe(state.targets) end
    for frame in pairs(state.observed) do state.observed[frame] = false end
    Observe(state, state.root)
    walk(state, state.root, 0)
    state.replay = nil
    for index = #state.records, state.length + 1, -1 do state.records[index] = nil end
    state.cacheOwner = state.owner
    state.reusable = state.buildValid
    if state.reusable then
        for frame, kept in pairs(state.observed) do
            if not kept then
                Menus.observers[frame][state] = nil
                state.observed[frame] = nil
            end
        end
    else
        if not state.sections then wipe(state.records) end
        state.targets = nil
        state.length = 0
    end
    state.completed = true
end

-- Append only this subtree, crediting its already charged root.
local function AppendPane(state, pane)
    if not state.panes or state.panes[pane] ~= "hidden" then return end
    if not state.reusable or state.cacheOwner ~= state.owner then Schedule(state, true) return end
    if not Safe(state.root) or not PaneAttached(state, pane)
        or Safety.Read(pane, "IsVisible") ~= true then return end
    state.reusable = false
    local remaining = state.budget
    state.budget = remaining + 1
    walk(state, pane, PaneDepth(state, pane))
    state.budget = math.min(remaining, state.budget)
    state.reusable = state.buildValid == true
end

local function Scan(state, pane)
    if state.scanning then
        if pane then
            state.pendingPanes = state.pendingPanes or {}
            state.pendingPanes[pane] = true
            return
        end
        state.discover = true
        if not state.reentryQueued then state.reentryQueued = true Schedule(state, true) end
        return
    end
    state.scanning, state.completed = true, false
    -- A native provider can reenter Track/Release or fail. Its boundary also
    -- guarantees that the guard is released and partial snapshots stay cold.
    if pane then
        Safety.Dispatch(AppendPane, state, pane)
        state.completed = true
    else Safety.Dispatch(ScanNow, state) end
    if state.pendingPanes then
        -- Even a reentrant foreign provider cannot exceed the number of
        -- authored direct children. Reconcile any remaining signals together.
        for _ = 1, #NS.CommunitiesSkin.deferredMotionPanes do
            local pending = next(state.pendingPanes)
            if not pending or not next(state.owners) then break end
            state.pendingPanes[pending] = nil
            Safety.Dispatch(AppendPane, state, pending)
            if not state.pendingPanes then break end
        end
        if state.pendingPanes and next(state.pendingPanes) then
            wipe(state.pendingPanes)
            Schedule(state, true)
        end
    end
    state.scanning = false
    if not state.completed then state.reusable, state.sections, state.replay = false, nil, nil end
    if state.dropRecords or not next(state.owners) then
        local dropped = state.dropRecords
        wipe(state.records)
        state.targets = nil
        state.length, state.reusable, state.dropRecords = 0, false, nil
        if dropped and not next(state.owners) then ReleaseMotionTarget(state) end
    end
end

Schedule = function(state, discover)
    if not state.scanning then state.reentryQueued = false end
    if discover then state.discover = true end
    if state.queued or state.rootHidden or not next(state.owners) then return end
    state.queued = true
    NS.Registry.QueueJob(state.scan)
end

local function NotifyObservers(frame)
    local visible
    for state, relation in pairs(Menus.observers[frame]) do
        if not state.rootHidden and not state.queued then
            if not visible then
                visible = Safety.Read(frame, "IsVisible") == true
                if not visible then return end
            end
            if relation ~= "descendant" or NS.AdapterKit.IsDescendantOf(frame, state.root) then Schedule(state) end
        end
    end
end

local function Shown(frame)
    local root = Menus.states[frame]
    if root then root.rootHidden = nil end
    -- A reopened panel can reuse discovery if its live children, bodies and
    -- capabilities still match. The content watcher owns the opening fade.
    NotifyObservers(frame)
end

local function CancelScan(state)
    if state.queued then
        NS.Registry.CancelJob(state.scan)
        state.queued = false
    end
end

local function Hidden(root)
    local state = Menus.states[root]
    state.rootHidden = true
    CancelScan(state)
end
Menus.observers = setmetatable({}, { __mode = "k" })

Observe = function(state, frame)
    local states = Menus.observers[frame]
    if not states then
        states = {}
        Menus.observers[frame] = states
        Safety.HookScript(frame, "OnShow", Shown)
        if Safety.Read(frame, "HasScript", "OnSizeChanged") then Safety.HookScript(frame, "OnSizeChanged", NotifyObservers) end
    end
    if not states[state] then
        -- Authored bodies may intentionally live outside the tree. Only require
        -- ancestry on signals from bodies first adopted inside this root.
        states[state] = frame ~= state.root and NS.AdapterKit.IsDescendantOf(frame, state.root) and "descendant" or true
    end
    state.observed[frame] = true
end

-- Retain only complete, provider-free direct branches. A failed sibling
-- cannot certify its parent. Charge the same node / edge budgets on replay.
local function VisitSection(state, child)
    local first, dynamic, budget, edges = state.length + 1, state.dynamic, state.budget, state.edges
    local previous = state.records[first]
    if state.replay and previous and previous.frame == child and previous.finish
        and previous.nodes <= budget and previous.edges + edges <= 480
        and Current(state, first, previous.finish) then
        state.length, state.sections = previous.finish, true
        state.budget, state.edges = budget - previous.nodes, edges + previous.edges
        return
    end
    walk(state, child, 1)
    if state.buildValid and dynamic == state.dynamic and state.length > first then
        local head = state.records[first]
        head.finish, head.nodes, head.edges = state.length, budget - state.budget, state.edges - edges
        state.sections = true
    end
end

children = function(state, record, depth, ...)
    local count = select("#", ...)
    if record then
        local first = ...
        if count ~= 1 or not Safety.Public(first) or first ~= nil then state.edges = state.edges + count end
        if state.edges > 480 then state.buildValid = false record = nil end
    end
    if record then
        if count == 0 or count == 1 and Safety.Public(...) and (...) == nil then
            record.children = emptyChildren
        elseif record.children == emptyChildren then
            record.children = {}
        else
            for index = record.count, count + 1, -1 do record.children[index] = nil end
        end
        record.count = record.children == emptyChildren and not Safety.IsForbidden(record.frame)
            and Safety.ReadableMethod(record.frame, "GetNumChildren") and 0 or count
    end
    for index = 1, select("#", ...) do
        if state.budget <= 0 or not next(state.owners) then state.buildValid = false return end
        local child = select(index, ...)
        if Safety.Public(child) then
            if record and state.buildValid and record.children ~= emptyChildren then record.children[index] = child end
            if type(child) == "table" then
                if depth == 1 and record and state.buildValid and not state.panes then VisitSection(state, child)
                else walk(state, child, depth) end
            end
        else
            state.buildValid = false
        end
    end
end

local function Record(state, frame, kind)
    if not state.buildValid then return end
    if state.length >= 480 then state.buildValid = false return end
    local index = state.length + 1
    local record = state.records[index]
    if not record then
        record = { children = emptyChildren }
        state.records[index] = record
    elseif record.frame ~= frame or not kind then
        wipe(record)
        record.children = emptyChildren
    end
    record.frame, record.kind, record.leaf = frame, kind, false
    record.finish = nil
    state.length = index
    return record
end

local paneHooks = setmetatable({}, { __mode = "k" })
local function PaneShown(pane)
    local state = paneHooks[pane]
    if not state or not state.panes then return end
    local status = state.panes[pane]
    if status == "hidden" then
        -- A child's OnShow can precede the parent's hook. AppendPane uses
        -- actual visibility; no root scan or unrelated sibling is required.
        Scan(state, pane)
    elseif status == "active" and not state.rootHidden and PaneAttached(state, pane) then
        Schedule(state)
    end
end

-- A selector can commit without a native OnShow. Recheck a reused legend.
function Menus.ActivateDeferredPane(root, pane)
    local state = Menus.states[root]
    if not state or not state.panes then return end
    if state.panes[pane] == "hidden" then Scan(state, pane)
    elseif state.nativeTabs == questTabs and state.panes[pane] == "active" and not state.rootHidden then Schedule(state) end
end

local function HiddenPane(state, frame)
    if state.panes[frame] == "active" or Safety.Read(frame, "HasScript", "OnShow") ~= true then return end
    local hidden = Safety.Read(frame, "IsShown") == false
    state.panes[frame] = hidden and "hidden" or "active"
    if state.nativeTabs == questTabs and frame == state.paneKeys[2] and not NS.AdapterKit.HasShowHandler(frame) then return hidden end
    if not paneHooks[frame] then Safety.HookScript(frame, "OnShow", PaneShown) end
    paneHooks[frame] = state
    return hidden
end

walk = function(state, frame, depth)
    if state.budget <= 0 or not next(state.owners) then state.buildValid = false return end
    if depth > 8 then return end
    -- Private branches stay in the parent's identity list but host no native lists.
    if depth > 0 and PrivateBranch(frame) then return end
    local kind = Safe(frame)
    if kind then
        state.budget = state.budget - 1
        if state.panes and state.panes[frame] and depth == PaneDepth(state, frame) and HiddenPane(state, frame) then return end
    end
    local record = Record(state, frame, kind)
    if record then record.terminal = depth == 8 end
    if not kind then return end
    -- Observe/Track can call native hooks. Recheck access after those calls.
    local leaf, target = TrackChecked(frame, state, kind)
    if record then
        record.leaf = leaf
        if target then
            state.dynamic = state.dynamic + 1
            state.targets = state.targets or {}
            state.targets[#state.targets + 1] = frame
        end
    end
    if not next(state.owners) then state.buildValid = false return end
    if Safety.IsForbidden(frame) then state.buildValid = false return end
    if record and not ShapeFields(record, true) then state.buildValid = false end
    if leaf then
        if record then
            record.children, record.count = emptyChildren, 0
            record.bodies, record.bodyKinds, record.bodyMethods, record.watched = nil, nil, nil, nil
        end
        return
    end
    -- Most frames have none of the named body keys. They need neither a
    -- second read nor four empty tables; Current still detects a late body.
    if NoBodies(frame) then
        if record then record.bodies, record.bodyKinds, record.bodyMethods, record.watched = nil, nil, nil, nil end
    else
        state.dynamic = state.dynamic + 1
        if record and not record.bodies then
            record.bodies, record.bodyKinds, record.bodyMethods, record.watched = {}, {}, {}, {}
        end
        for index = 1, #bodyKeys do
            local body = Safety.Field(frame, bodyKeys[index])
            if record then record.watched[index] = false end
            if Safety.Public(body) and type(body) == "table" and body ~= frame then
                if not state.content then state.content = body end
                if Safe(body) then Observe(state, body)
                elseif state.observed[body] ~= nil then state.observed[body] = true end
                local watched = Content.Watch(body, state.owner, nil, state.root)
                if record then record.watched[index] = watched == true end
            end
        end
        if Safety.IsForbidden(frame) then state.buildValid = false return end
        if record and not Bodies(record, true) then state.buildValid = false end
    end
    if Safety.IsForbidden(frame) then state.buildValid = false return end
    if depth < 8 then
        children(state, record, depth + 1, Safety.Call(frame, "GetChildren"))
    elseif record then
        record.children, record.count = emptyChildren, 0
    end
end

local function RegisterRoot(root, owner, window)
    local state = Menus.states[root]
    if not state then
        state = { root = root, owners = {}, observed = {}, records = {} }
        local name = Safety.Read(root, "GetName")
        if nativeTabs[name] then state.tabRoot = name end
        state.scan = function()
            state.queued = false
            Scan(state)
        end
        Menus.states[root] = state
        state.rootHidden = Safety.Read(root, "IsVisible") ~= true
        Safety.HookScript(root, "OnHide", Hidden)
    end
    state.owners[owner] = window and "window" or state.owners[owner] or true
    state.owner = owner
    Content.Watch(root, owner, state.owners[owner] == "window")
    if window then NS.WindowMotion.Watch(root, owner) end
    return state
end

local function Track(root, owner, contentOnly, window, pages)
    if owner == nil or not Safe(root) then return false end
    -- Authored tab bodies already identify the exact content container.
    -- Watch it once; its descendants need neither discovery nor registration.
    if contentOnly then return Content.Watch(root, owner) end
    local state = RegisterRoot(root, owner, window)
    if pages or state.pageOwner == owner then
        if state.pages ~= pages then state.panes, state.paneKeys, state.discover = nil, nil, true end
        state.pageOwner, state.pages = pages and owner, pages
    end
    Observe(state, root)
    if not state.scanning then
        state.reentryQueued = false
        CancelScan(state)
    end
    Scan(state)
    return true
end

function Menus.Track(root, owner, contentOnly, window) return Track(root, owner, contentOnly, window) end

local function StateFor(frame)
    for _ = 1, 16 do
        local states = Menus.observers[frame]
        if states then
            for state, relation in pairs(states) do
                if next(state.owners) and (relation ~= "descendant" or NS.AdapterKit.IsDescendantOf(frame, state.root)) then return state end
            end
        end
        frame = Safety.Read(frame, "GetParent")
        if not frame then return end
    end
end

function Menus.OwnerFor(frame)
    local state = StateFor(frame)
    return state and state.owner
end

function Menus.SelectionChanged(tab)
    local state = StateFor(tab)
    if state and state.content then Content.Play(state.content, state.owner, tab) end
end

function Menus.Release(owner, root)
    for target, state in pairs(Menus.states) do
        if (root == nil or root == target) and state.owners[owner] then
            if state.owners[owner] == "window" then NS.WindowMotion.Unwatch(target, owner) end
            state.owners[owner] = nil
            if state.pageOwner == owner then state.pageOwner, state.pages = nil, nil end
            state.owner, state.cacheOwner = next(state.owners), nil
            if not next(state.owners) then
                ReleaseMotionTarget(state)
                for frame in pairs(state.observed) do Menus.observers[frame][state] = nil end
                wipe(state.observed)
                CancelScan(state)
                if state.scanning then state.dropRecords = true
                else
                    wipe(state.records)
                    state.targets, state.length = nil, 0
                end
                state.paneKeys, state.panes, state.pendingPanes = nil, nil, nil
                state.paneParent, state.paneDepth, state.nativeTabs, state.questPages = nil, nil, nil, nil
                state.buildValid = false
                state.reusable = false
            else Schedule(state, true) end
        end
    end
    Content.UnwatchOwner(owner)
    -- UnwatchOwner spans every root. Other menus held by this same owner
    -- must restore their bodies even when their frame identities stayed put.
    for _, state in pairs(Menus.states) do
        if state.owners[owner] then
            Content.Watch(state.root, owner, state.owners[owner] == "window")
            Schedule(state, true)
        end
    end
end

local function SettingsChanged(state, category)
    local panel = state.settingsPanel
    local list = Safety.Read(panel, "GetSettingsList") or Safety.Field(Safety.Field(panel, "Container"), "SettingsList")
    local canvas = Safety.Read(panel, "GetSettingsCanvas") or Safety.Field(Safety.Field(panel, "Container"), "SettingsCanvas")
    local target = Safety.Read(canvas, "IsShown") == true and canvas or list
    if target and state.motionCategory ~= category then
        state.motionCategory = category
        Menus.Track(target, state)
        Content.Play(target, state, category)
    end
end

local function Refresh(_, domain)
    if domain ~= "profile" and domain ~= "adapter" then return end
    for _, state in pairs(Menus.states) do Schedule(state, true) end
end

local function TrackAdapterRoot(root, owner, contentOnly, candidate, pages)
    local window = candidate and NS.WindowControlPolicy.IsAnimationWindow(root)
    -- The observed group selector appends each native tab to its parent.
    -- Keep its own opening fade without a second walk of the same rows.
    if not window and not contentOnly and NS.Client.isForever and owner == NS.ForeverGroupFinder.owner then
        local parent = Safety.Read(root, "GetParent")
        local state = parent and Menus.states[parent]
        if state and state.owners[owner] and state.tabRoot == "LFGParentFrame"
            and NS.ForeverGroupFinder.ObservedTabs(parent) and NS.AdapterKit.HasShowHandler(root) then
            contentOnly = true
        end
    end
    return Track(root, owner, contentOnly, window, pages)
end

local function PrepareAdapterWindow(root, owner)
    if owner == nil or not Safe(root) or not NS.WindowControlPolicy.IsAnimationWindow(root) then return end
    -- The catalog paints on first show. Observe the root early so the first
    -- opening uses the selected fade without traversing a closed window.
    RegisterRoot(root, owner, true)
end

NS.Registry.AddListener(Menus, Refresh)
NS.GenericWindows.SetMenuMotionProvider(TrackAdapterRoot, Menus.Release, PrepareAdapterWindow)
NS.Adapters.SetMenuMotionProvider(TrackAdapterRoot, Menus.Release)
NS.AdapterKit.SetMotionProvider(Menus.TrackTarget, Content.Watch, function(list, owner)
    NS.ResultMotion.Release(list, owner) NS.ScrollMotion.Release(list, owner)
end)
NS.Checkmarks.SetSettingsMotionProvider(SettingsChanged, Menus.Release)
NS.PublicAPI.TrackMenu, NS.PublicAPI.ReleaseMenu = Menus.Track, Menus.Release

NS.SocialUISkin.SetMotionProvider(Menus.TrackTarget, ReleaseMotionTarget)
