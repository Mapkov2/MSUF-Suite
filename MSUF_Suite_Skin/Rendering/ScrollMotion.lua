local _, NS = ...

-- Settings builds keybinding scripts in pooled rows. Group Finder, SocialUI
-- and Communities can run restricted operations during native updates.
-- DamageMeter's session and source lists can initialize secret rows while scrolling.
-- Lua ScrollController setters write native fields from skin execution.
-- Keep that state native and ease only the rendered content, with finite C
-- animations and external ownership, as the legacy scroll renderer does.
local NativeList = { states = setmetatable({}, { __mode = "k" }), targets = {}, owners = {}, active = {} }
local function ForeverQuestPane()
    if NS.Client.isForever and NS.Safety.Public(QuestMapFrame) then return QuestMapFrame end
end

local function InForeverQuestPane(target)
    local pane = ForeverQuestPane()
    return pane ~= nil and NS.AdapterKit.IsDescendantOf(target, pane)
end

local Safety = NS.Safety
local function IsOptionsSurface(frame)
    local suite = Safety.Field(_G, "MSUFSuite")
    local bridge = type(suite) == "table" and suite.HostBridge
    return type(bridge) == "table" and bridge.IsOptionsSurface and bridge.IsOptionsSurface(frame) == true
end

do
local nativeRoots = {
    LFGListFrame = true, LFGParentFrame = true, SocialUIFrame = true, CommunitiesFrame = true, DamageMeter = true,
    -- Scrolling can run Blizzard's row initializers. Their display indices
    -- feed the native Train and Summon actions; never write these controllers.
    ClassTrainerFrame = true, CollectionsJournal = true,
    -- The PvP scoreboard and results build rows and cells through a TableBuilder
    -- (ScrollUtil.RegisterTableBuilder) while scrolling. With a skin-written
    -- canInterpolateScroll the wheel ran that build from the native interpolator
    -- under the skin's taint: BG scoreboards raised "Attempted to release object
    -- 'nil'" from TableBuilder:RemoveRow.
    PVPMatchScoreboard = true, PVPMatchResults = true,
    -- Loot history row Init stores the drop its tooltip reads later; run from
    -- the native interpolator under the skin's taint, that tooltip compared a
    -- secret frame width.
    GroupLootHistoryFrame = true,
}

function NativeList.IsTarget(target)
    local panel = SettingsPanel
    local settings = Safety.Field(Safety.Field(panel, "Container"), "SettingsList")
    local categories = Safety.Field(panel, "CategoryList")
    if target == Safety.Field(settings, "ScrollBox") or target == Safety.Field(categories, "ScrollBox") then
        return true
    end
    -- The map's Events list reads its scroll position before the row Init stores
    -- the event, and a click on that row opens the map; under the skin's taint its
    -- pins are then blocked in combat. Retail's other pages of this pane are plain
    -- scroll frames, and their bars keep the native easing.
    local list, questPane = target, QuestMapFrame
    for _ = 1, 16 do
        if target == questPane then return NS.Client.isForever or Safety.HasMethod(list, "GetScrollTarget") end
        local name = Safety.Read(target, "GetName")
        if type(name) == "string" and nativeRoots[name] then return true end
        target = Safety.Read(target, "GetParent")
        if target == nil then return false end
    end
    return false
end

local function Reset(state)
    if state.group then state.group:Stop() end
    state.offset = nil
    NativeList.active[state] = nil
end

local function Enabled(state)
    local db = NS.DB
    if not db or not db.enabled or db.theme.smoothScrolling == false or db.theme.reduceMotion == true then return false end
    local bar = state.bar
    return next(state.leases) ~= nil and Safety.CanCreateRegions(state.box)
        and (bar == nil or Safety.CanCreateRegions(bar))
        and Safety.Read(state.box, "CanInterpolateScroll") ~= true
        and Safety.Read(state.box, "IsVisible") == true
        and (bar == nil or Safety.Read(bar, "IsThumbMouseDown") ~= true)
end

local function Finished(group)
    if group.owner.group == group then NativeList.active[group.owner] = nil end
end

local function PrepareMotion(state, child)
    Reset(state)
    state.child = child
    state.group = child:CreateAnimationGroup()
    state.group.owner = state
    state.group:SetScript("OnFinished", Finished)
    state.move = state.group:CreateAnimation("Translation")
    state.move:SetDuration(0.11)
    state.move:SetSmoothing("OUT")
end

local function Scrolled(state, percentage, fraction)
    if not Enabled(state) then Reset(state) return end
    local height = Safety.Read(state.box, "GetHeight")
    if not Safety.Public(percentage) or not Safety.Public(fraction)
        or type(percentage) ~= "number" or type(fraction) ~= "number" or type(height) ~= "number"
        or percentage < 0 or percentage > 1 or fraction <= 0 or fraction > 1 then
        Reset(state)
        return
    end
    local offset = height * (1 / fraction - 1) * percentage
    local previous = state.offset
    state.offset = offset
    if previous == nil or previous == offset then return end
    local child = Safety.Read(state.box, "GetScrollTarget")
    if not Safety.CanCreateRegions(child) or Safety.GetProtection(child) then Reset(state) return end
    if child ~= state.child then
        PrepareMotion(state, child)
        state.offset = offset
    end
    state.group:Stop()
    -- Pooled rows cover the new viewport. Limit the visual displacement so a
    -- large jump cannot drag the recycled content across the clipping edge.
    local distance = math.max(-8, math.min(8, previous - offset))
    state.move:SetOffset(0, distance)
    NativeList.active[state] = true
    state.group:Play(true)
end

local function Hidden(box)
    local state = NativeList.states[box]
    if state then Reset(state) end
end

local function StopAll(_, event)
    for state in pairs(NativeList.active) do
        if event ~= "PLAYER_REGEN_DISABLED" or not Enabled(state)
            or not Safety.CanCreateRegions(state.child) then Reset(state) end
    end
end

local function Resolve(target)
    if Safety.HasMethod(target, "GetScrollTarget") then return target, Safety.Field(target, "registeredScrollBar") end
    local box = Safety.Field(target, "registeredScrollBox")
    if Safety.Public(box) and Safety.HasMethod(box, "GetScrollTarget") then return box, target end
end

function NativeList.Track(target, owner)
    local box, bar = Resolve(target)
    if owner == nil or not box or not Safety.CanCreateRegions(box)
        or Safety.GetProtection(box) or not Safety.Public(bar)
        or bar ~= nil and not Safety.CanCreateRegions(bar)
        or not Safety.HasMethod(box, "RegisterCallback")
        or not Safety.HasMethod(box, "UnregisterCallback") then return false end
    if not NativeList.IsTarget(box) and not InForeverQuestPane(bar) then return false end
    local state = NativeList.states[box]
    if not state then
        state = { box = box, leases = {} }
        NativeList.states[box] = state
        Safety.HookScript(box, "OnHide", Hidden, IsOptionsSurface(box))
    end
    state.bar = bar
    local targets = NativeList.targets[target]
    if not targets then targets = {} NativeList.targets[target] = targets end
    if targets[owner] then return true end
    local lease = { target = target, owner = owner, state = state }
    targets[owner], state.leases[lease] = lease, true
    local owned = NativeList.owners[owner]
    if not owned then owned = {} NativeList.owners[owner] = owned end
    owned[lease] = true
    if not state.registered then
        box:RegisterCallback(ScrollBoxListMixin.Event.OnScroll, Scrolled, state)
        box:RegisterCallback(ScrollBoxListMixin.Event.OnLayout, Reset, state)
        state.registered = true
        if not NS.IsCombatLocked() and Enabled(state) then
            local child = Safety.Read(box, "GetScrollTarget")
            if child ~= state.child and Safety.CanCreateRegions(child) and not Safety.GetProtection(child) then
                PrepareMotion(state, child)
            end
        end
    end
    return true
end

function NativeList.Release(target, owner)
    local targets = NativeList.targets[target]
    local lease = targets and targets[owner]
    if not lease then return end
    local state = lease.state
    targets[owner], state.leases[lease] = nil, nil
    if not next(targets) then NativeList.targets[target] = nil end
    local owned = NativeList.owners[owner]
    if owned then
        owned[lease] = nil
        if not next(owned) then NativeList.owners[owner] = nil end
    end
    if not next(state.leases) then
        Reset(state)
        state.box:UnregisterCallback(ScrollBoxListMixin.Event.OnScroll, state)
        state.box:UnregisterCallback(ScrollBoxListMixin.Event.OnLayout, state)
        state.registered = false
    end
end

function NativeList.ReleaseOwner(owner)
    local owned = NativeList.owners[owner]
    if owned then
        for lease in pairs(owned) do NativeList.Release(lease.target, owner) end
    end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:SetScript("OnEvent", StopAll)
NS.Registry.AddListener(NativeList, StopAll)
end

-- Configure Blizzard's finite scroll interpolator through its public methods.
-- No wheel handler, scroll method, native field or update script is replaced.
local ScrollMotion = { states = setmetatable({}, { __mode = "k" }),
    targets = setmetatable({}, { __mode = "k" }), owners = {} }
NS.ScrollMotion = ScrollMotion
local Partner
-- These ScrollFrameTemplate pages reset their native bar synchronously after
-- replacing quest content. The map detail reset also precedes SetMapID, so
-- keep that native interpolation flag under Blizzard ownership.
-- A named frame and its partner can both change on a warm reopen.
-- Read the live fields directly. Do not retain frame or scrollbar identities.
local IsSecret = issecretvalue or function(value) return not Safety.Public(value) end
local function IsScrollFrame(target, frame)
    if IsSecret(frame) or type(frame) ~= "table" then return false end
    if target == frame then return true end
    local bar = frame.ScrollBar
    return not IsSecret(bar) and target == bar
end

-- The second result also excludes Forever's map-side list from legacy
-- render easing. Its native scrollbar already owns the wheel and offsets.
local function IsNamedQuestScroll(target)
    if not Safety.Public(target) or target == nil then return false end
    if NS.Client.isForever and IsScrollFrame(target, QuestScrollFrame) then return true, true end
    return IsScrollFrame(target, QuestDetailScrollFrame) or IsScrollFrame(target, QuestProgressScrollFrame)
        or IsScrollFrame(target, QuestRewardScrollFrame) or IsScrollFrame(target, QuestGreetingScrollFrame)
        or IsScrollFrame(target, QuestLogPopupDetailFrameScrollFrame) or IsScrollFrame(target, QuestMapDetailsScrollFrame)
end

-- The legacy renderer also discovers the campaign and map legend scroll frames.
-- Keep their native scroll state intact while easing only the scroll child's art.
function ScrollMotion.IsQuestScroll(target)
    if not Safety.Public(target) or target == nil then return false end
    local named, nativeOnly = IsNamedQuestScroll(target)
    if named then return true, nativeOnly end
    return InForeverQuestPane(target)
end
-- MailFrame_Show refreshes the bars before its protected reading emote.
-- Native setters/cancellation write fields that ScrollBar:Update later reads;
-- mailbox easing must therefore use the render-only ScrollFrame observer.
function ScrollMotion.IsMailScroll(target)
    if not NS.Client.isForever or not Safety.Public(target) or target == nil then return false end
    return IsScrollFrame(target, SendMailScrollFrame) or IsScrollFrame(target, OpenMailScrollFrame)
end
local visible, pendingRestore, pendingPause = {}, {}, {}

local function SyncVisible(state)
    local shown = Safety.Read(state.target, "IsVisible")
    visible[state.target] = Safety.Public(shown) and shown == true
        and state.captured and next(state.leases) and state or nil
end

local function Safe(target)
    -- GetProtection already treats forbidden or secret answers as protected.
    return Safety.Public(target) and type(target) == "table" and not Safety.GetProtection(target)
        and not Safety.IsCompositorManaged(target)
end

local function Supported(target)
    return Safe(target) and Safety.HasMethod(target, "SetInterpolateScroll")
        and Safety.HasMethod(target, "CanInterpolateScroll") and Safety.HasMethod(target, "HookScript")
        and Safety.HasMethod(target, "SetScrollPercentage") and Safety.HasMethod(target, "GetScrollInterpolator")
        and Safety.HasMethod(target, "Interpolate")
end

local function Flag(target)
    local value = Safety.Call(target, "CanInterpolateScroll")
    if not Safety.Public(value) then return false end
    return value == nil or type(value) == "boolean", value
end

local function Enabled()
    local db = NS.DB
    return db and db.enabled and db.theme.smoothScrolling ~= false and db.theme.reduceMotion ~= true
end

-- GetScrollInterpolator creates one when absent. Read the verified native
-- storage slot instead so an idle/unused controller allocates nothing.
local function ExistingInterpolator(target)
    local interpolator = Safety.Field(target, "interpolator")
    if Safety.Public(interpolator) and type(interpolator) == "table" then return interpolator end
end

local function Cancel(target, snap)
    if Safety.IsForbidden(target) then return end
    local interpolator = ExistingInterpolator(target)
    if not interpolator then return end
    local destination = Safety.Read(interpolator, "GetInterpolateTo")
    Safety.Invoke(interpolator, "Cancel")
    if snap and type(destination) == "number" and Safe(target) then
        target:SetScrollPercentage(math.max(0, math.min(1, destination)), true)
    end
end

-- The AddOn List can opt into a longer native wheel step.
local Adaptive = {}

function Adaptive.Reset(state)
    local wheel = state.wheel
    if not wheel then return end
    wheel.sampleAt, wheel.lastAt, wheel.bounceAt = nil, nil, nil
    wheel.activity, wheel.direction = 0, nil
    if wheel.group then wheel.group:Stop() end
end

local function AdaptiveEnabled(state)
    return state.captured and visible[state.target] ~= nil and not state.dragging
        and Enabled() and NS.DB.theme.adaptiveScrolling == true and not NS.IsCombatLocked()
end

local function NativeWheelStep(target, step, direction)
    local state = ScrollMotion.states[target]
    if not AdaptiveEnabled(state) then return end
    if not Safety.Public(step) or not Safety.Public(direction)
        or type(step) ~= "number" or step <= 0 or (direction ~= 1 and direction ~= -1) then return end
    local wheel = state.wheel
    wheel.sampleAt, wheel.sampleDirection, wheel.step = GetTime(), direction, step
end

local function WheelGain(wheel, direction, now)
    local activity = 0
    if wheel.direction == direction and wheel.lastAt then
        -- 160 ms or more gives the base step. At 40 ms the logarithmic
        -- multiplier approaches 3x, with each further notch adding less.
        local proximity = math.max(0, math.min(1, (0.160 - (now - wheel.lastAt)) / 0.120))
        activity = proximity * (1 + 0.5 * wheel.activity)
    end
    wheel.activity, wheel.direction, wheel.lastAt = activity, direction, now
    return 1 + 2 * math.log(1 + activity) / math.log(3)
end

local function Bounce(target, wheel, direction, now)
    if NS.DB.theme.scrollEdgeBounce == false or (wheel.bounceAt and now - wheel.bounceAt < 0.25) then return end
    local child = Safety.Read(target, "GetScrollTarget")
    if not Safety.CanCreateRegions(child) then return end
    if wheel.child ~= child then
        if wheel.group then wheel.group:Stop() end
        local group = child:CreateAnimationGroup()
        local push, settle = group:CreateAnimation("Translation"), group:CreateAnimation("Translation")
        push:SetOrder(1)
        push:SetDuration(0.04)
        push:SetSmoothing("OUT")
        settle:SetOrder(2)
        settle:SetDuration(0.08)
        settle:SetSmoothing("IN_OUT")
        wheel.child, wheel.group, wheel.push, wheel.settle = child, group, push, settle
    end
    wheel.bounceAt = now
    wheel.push:SetOffset(0, 5 * direction)
    wheel.settle:SetOffset(0, -5 * direction)
    wheel.group:Play()
end

local function OnWheel(target, delta)
    local state = ScrollMotion.states[target]
    local wheel = state.wheel
    local sampleAt = wheel.sampleAt
    wheel.sampleAt = nil
    if not AdaptiveEnabled(state) or not Safe(target) or not Safety.Public(delta)
        or type(delta) ~= "number" or delta == 0 then return end
    local now, direction = GetTime(), delta < 0 and 1 or -1
    -- Only extend a native step from this wheel event.
    if sampleAt ~= now or wheel.sampleDirection ~= direction
        or Safety.Read(target, "IsScrollAllowed") ~= true
        or Safety.Read(target, "HasScrollableExtent") ~= true then return end
    local position = Safety.Read(target, "GetScrollPercentage")
    if type(position) ~= "number" then return end
    local destination = Safety.Read(ExistingInterpolator(target), "GetInterpolateTo")
    local reversing = wheel.direction ~= nil and wheel.direction ~= direction
    if reversing then Adaptive.Reset(state) end
    local gain = WheelGain(wheel, direction, now)
    local edge = direction == 1 and 1 or 0
    if math.abs(position - edge) <= 0.00001 then
        if reversing and type(destination) == "number" and destination ~= edge then Cancel(target, false) end
        Bounce(target, wheel, direction, now)
        return
    end
    if gain == 1 or type(destination) ~= "number" or (destination - position) * direction <= 0 then return end
    local accelerated = math.max(0, math.min(1, destination + direction * wheel.step * (gain - 1)))
    if accelerated ~= destination then target:SetScrollPercentage(accelerated) end
end

function Adaptive.Bind(state, ownedPreview)
    local target = state.target
    if not ownedPreview and target ~= Safety.Field(AddonList, "ScrollBox") then return end
    if not Safety.HasMethod(target, "ScrollInDirection") then return end
    state.wheel = {}
    target:HookScript("OnMouseWheel", Safety.Isolated(OnWheel))
    hooksecurefunc(target, "ScrollInDirection", Safety.Isolated(NativeWheelStep))
end

local function Write(state, value)
    state.writing = true
    Safety.Dispatch(state.target.SetInterpolateScroll, state.target, value)
    state.writing = false
    state.written = value
end

local function CancelPartner(target)
    local partner = Partner(target)
    local state = partner and ScrollMotion.states[partner]
    if state and state.captured then
        if state.wheel then Adaptive.Reset(state) end
        Cancel(partner, false)
    end
end

local function Interpolating(target)
    local state = ScrollMotion.states[target]
    if state and state.captured and next(state.leases) then CancelPartner(target) end
end

local function LayoutChanged(state)
    Adaptive.Reset(state)
    if state.captured then
        Cancel(state.target, false)
        CancelPartner(state.target)
    end
end

local function ScrollToOffset(target, _, immediate)
    if Safety.Public(immediate) and immediate then
        local state = ScrollMotion.states[target]
        if state then LayoutChanged(state) end
    end
end

local function ScrollToBoundary(target, immediate)
    ScrollToOffset(target, nil, immediate)
end

local function FlagChanged(target)
    local state = ScrollMotion.states[target]
    if state and not state.writing then
        Adaptive.Reset(state)
        state.captured, state.pending = false, false
        visible[target], pendingRestore[target], pendingPause[target] = nil, nil, nil
        local partner = Partner(target)
        local paired = partner and ScrollMotion.states[partner]
        if paired then
            Adaptive.Reset(paired)
            paired.captured, paired.pending = false, false
            visible[partner], pendingRestore[partner], pendingPause[partner] = nil, nil, nil
        end
    end
end

local function Capture(state)
    local valid, original = Flag(state.target)
    if valid then state.original, state.captured, state.pending = original, true, false end
    return valid
end

-- Flag of a controller Safe has just checked: the same answer without asking
-- IsForbidden again (Safety.Call). A controller has the method (Supported).
local function SafeFlag(target)
    local value = target:CanInterpolateScroll()
    if not Safety.Public(value) then return false end
    return value == nil or type(value) == "boolean", value
end

-- enabled: Enabled() read once by a pass over every controller (Refresh).
local function Update(state, enabled)
    local target = state.target
    if not state.captured or not next(state.leases) or not Safe(target) then return end
    local valid, current = SafeFlag(target)
    if not valid then return end
    if enabled == nil then enabled = Enabled() == true end
    local desired = enabled and not state.dragging and visible[target] ~= nil
    if not desired then Cancel(target, visible[target] ~= nil) end
    if current ~= desired then Write(state, desired) end
    state.written, pendingPause[target] = desired, nil
    return true
end

local function Restore(state)
    Adaptive.Reset(state)
    if not state.captured then state.pending = false pendingRestore[state.target] = nil return end
    local target = state.target
    if not Safe(target) then
        Cancel(target, false)
        state.pending = true
        pendingRestore[target] = state
        return
    end
    Cancel(target, true)
    local valid, current = Flag(target)
    if valid and current == state.written then Write(state, state.original) end
    state.pending, state.captured = false, false
    visible[target], pendingRestore[target], pendingPause[target] = nil, nil, nil
end

local function Hidden(target)
    visible[target] = nil
    local state = ScrollMotion.states[target]
    if state then Adaptive.Reset(state) end
    if state and state.captured and next(state.leases) then
        if not Update(state, false) then
            Cancel(target, false)
            pendingPause[target] = state
        end
        state.dragging = false
        local partner = Partner(target)
        local paired = partner and ScrollMotion.states[partner]
        if paired and paired.captured then
            Cancel(partner, false)
            paired.dragging = false
        end
    end
end

local function ThumbDown(state, button)
    if not Safety.Public(button) or button ~= "LeftButton" or not state.captured then return end
    state.dragging = true
    Adaptive.Reset(state)
    Cancel(state.target, false)
    Update(state)
    local partner = Partner(state.target)
    local paired = partner and ScrollMotion.states[partner]
    if paired and paired.captured then
        paired.dragging = true
        Adaptive.Reset(paired)
        Cancel(paired.target, false)
        Update(paired)
    end
end

local function ThumbUp(state, button)
    if not Safety.Public(button) or button ~= "LeftButton" then return end
    state.dragging = false
    Update(state)
    local partner = Partner(state.target)
    local paired = partner and ScrollMotion.states[partner]
    if paired then paired.dragging = false Update(paired) end
end

local function BindThumb(state)
    if state.thumb then return end
    local thumb = Safety.Read(state.target, "GetThumb")
    if not Safe(thumb) or not Safety.HasMethod(thumb, "RegisterCallback") then return end
    state.thumb = thumb
    state.dragging = Safety.Read(state.target, "IsThumbMouseDown") == true
    thumb:RegisterCallback("OnMouseDown", ThumbDown, state)
    thumb:RegisterCallback("OnMouseUp", ThumbUp, state)
end

local function BindLayout(state)
    local target = state.target
    if not state.layout and Safety.HasMethod(target, "GetView")
        and Safety.HasMethod(target, "RegisterCallback") and Safety.HasMethod(target, "UnregisterCallback") then
        target:RegisterCallback(ScrollBoxListMixin.Event.OnLayout, LayoutChanged, state)
        state.layout = true
    end
end

local function Shown(target)
    local state = ScrollMotion.states[target]
    if state then
        SyncVisible(state)
        if state.pending and not next(state.leases) then Restore(state)
        else Update(state) end
        local partner = Partner(target)
        local paired = partner and ScrollMotion.states[partner]
        if paired then SyncVisible(paired) Update(paired) end
    end
end

local function AddController(lease, target)
    if not Supported(target) then return false end
    local valid = Flag(target)
    if not valid then return false end
    local state = ScrollMotion.states[target]
    if not state then
        state = { target = target, leases = {} }
        ScrollMotion.states[target] = state
        Adaptive.Bind(state, lease.ownedPreview and target == lease.target)
        local owned = IsOptionsSurface(target)
        Safety.HookScript(target, "OnHide", Safety.Isolated(Hidden), owned)
        Safety.HookScript(target, "OnShow", Safety.Isolated(Shown), owned)
        hooksecurefunc(target, "SetInterpolateScroll", Safety.Isolated(FlagChanged))
        hooksecurefunc(target, "Interpolate", Safety.Isolated(Interpolating))
        if Safety.HasMethod(target, "ScrollToOffset") then
            hooksecurefunc(target, "ScrollToOffset", Safety.Isolated(ScrollToOffset))
        end
        if Safety.HasMethod(target, "ScrollToBegin") then
            hooksecurefunc(target, "ScrollToBegin", Safety.Isolated(ScrollToBoundary))
        end
        if Safety.HasMethod(target, "ScrollToEnd") then
            hooksecurefunc(target, "ScrollToEnd", Safety.Isolated(ScrollToBoundary))
        end
    end
    if not next(state.leases) and not state.captured then Capture(state) end
    if not state.leases[lease] then
        state.leases[lease] = true
        lease.controllers[#lease.controllers + 1] = state
    end
    state.pending, pendingRestore[target] = false, nil
    BindThumb(state)
    BindLayout(state)
    SyncVisible(state)
    Update(state)
    return true
end

Partner = function(target)
    local partner = Safety.Field(target, "registeredScrollBar")
    if not Safety.Public(partner) then return nil end
    if partner == nil then partner = Safety.Field(target, "registeredScrollBox") end
    if Safety.Public(partner) and type(partner) == "table" and partner ~= target then return partner end
    return nil
end

local function ReleaseControllerLease(target, owner)
    local targets = ScrollMotion.targets[target]
    local lease = targets and targets[owner]
    if not lease then return end
    targets[owner] = nil
    if not next(targets) then ScrollMotion.targets[target] = nil end
    local owned = ScrollMotion.owners[owner]
    if owned then
        owned[lease] = nil
        if not next(owned) then ScrollMotion.owners[owner] = nil end
    end
    for index = #lease.controllers, 1, -1 do
        local state = lease.controllers[index]
        state.leases[lease], lease.controllers[index] = nil, nil
        if not next(state.leases) then
            visible[state.target], pendingPause[state.target] = nil, nil
            if state.layout then
                state.target:UnregisterCallback(ScrollBoxListMixin.Event.OnLayout, state)
                state.layout = false
            end
            if state.thumb then
                state.thumb:UnregisterCallback("OnMouseDown", state)
                state.thumb:UnregisterCallback("OnMouseUp", state)
                state.thumb, state.dragging = nil, false
            end
            Restore(state)
        end
    end
end

-- A lease marked settled bound everything its controllers can bind (thumb,
-- layout). Visibility, flag, combat and settings changes reach it through its
-- hooks and listeners, so a repeated Track has nothing to add.
local function Settle(lease, partner)
    local settled = true
    for index = 1, #lease.controllers do
        local state = lease.controllers[index]
        settled = settled and (state.thumb ~= nil or not Safety.HasMethod(state.target, "GetThumb"))
            and (state.layout or not Safety.HasMethod(state.target, "GetView"))
    end
    lease.partner, lease.settled = partner, settled
end

local function NativeRoute(target, partner)
    return NativeList.IsTarget(target) or partner and NativeList.IsTarget(partner)
end

local function WarmLease(target, owner, partner, native)
    local targets = native and NativeList.targets or ScrollMotion.targets
    local leases = targets[target]
    local lease = leases and leases[owner]
    return lease ~= nil and lease.settled == true and lease.partner == partner
end

local function Refused(target, partner)
    local isActivityList = NS.ForeverGroupFinder.IsActivityList
    return IsNamedQuestScroll(target) or ScrollMotion.IsMailScroll(target)
        or partner and NS.Client.isForever and (IsNamedQuestScroll(partner) or ScrollMotion.IsMailScroll(partner))
        or NS.Client.isForever and (isActivityList(target) or isActivityList(partner))
end

-- A controller can move between ordinary and native-render lists without
-- changing partners. Re-evaluate its route before trusting either lease.
function ScrollMotion.IsTracked(target, owner)
    if owner == nil or not Safe(target) then return false end
    local partner = Partner(target)
    return not Refused(target, partner) and (not partner or Safe(partner))
        and WarmLease(target, owner, partner, NativeRoute(target, partner))
end

function ScrollMotion.Track(target, owner, ownedPreview)
    if owner == nil or not Safe(target) then return false end
    local partner = Partner(target)
    if Refused(target, partner) then return false end
    local native = NativeRoute(target, partner)
    if WarmLease(target, owner, partner, native) then return not partner or Safe(partner) end
    if not Supported(target) then return false end
    if native then
        if not NativeList.Track(target, owner) then return false end
        -- A native list lease binds nothing else after its first Track.
        local lease = NativeList.targets[target][owner]
        lease.partner, lease.settled = partner, true
        return true
    end
    if not Flag(target) or partner and (not Supported(partner) or not Flag(partner)) then return false end
    local targets = ScrollMotion.targets[target]
    if not targets then targets = {} ScrollMotion.targets[target] = targets end
    local lease = targets[owner]
    local newLease = lease == nil
    if newLease then
        lease = { target = target, owner = owner, controllers = {}, ownedPreview = ownedPreview == true }
        targets[owner] = lease
    end
    local owned = ScrollMotion.owners[owner]
    if not owned then owned = {} ScrollMotion.owners[owner] = owned end
    owned[lease] = true
    if AddController(lease, target) and (not partner or AddController(lease, partner)) then
        Settle(lease, partner)
        return true
    end
    if newLease then ReleaseControllerLease(target, owner) end
    return false
end

function ScrollMotion.Release(target, owner)
    NativeList.Release(target, owner)
    ReleaseControllerLease(target, owner)
end

function ScrollMotion.ReleaseOwner(owner)
    NativeList.ReleaseOwner(owner)
    local owned = ScrollMotion.owners[owner]
    if not owned then return end
    for lease in pairs(owned) do ScrollMotion.Release(lease.target, owner) end
end

-- OnShow/OnHide maintain the combat working set. Hidden controllers catch
-- up on show; deferred ownership restoration has its own bounded set.
local function Refresh(_, domain, key)
    if domain == "readability" then return end
    local acquire = domain == "profile" or domain == "motion"
        and (key == "smoothScrolling" or key == "reduceMotion")
    local enabled = Enabled() == true
    local edge = domain == "PLAYER_REGEN_DISABLED" or domain == "PLAYER_REGEN_ENABLED"
    for _, state in pairs(edge and visible or ScrollMotion.states) do
        if domain == "PLAYER_REGEN_DISABLED" or domain == "profile" or domain == "theme"
            or domain == "motion" and (acquire or key == "scrollEdgeBounce") then
            Adaptive.Reset(state)
        end
        if acquire and not state.captured and next(state.leases) and Safe(state.target) then
            Capture(state)
            SyncVisible(state)
        end
        if domain == "PLAYER_REGEN_DISABLED" and state.captured and not Safe(state.target) then Cancel(state.target, false) end
        if state.pending and not next(state.leases) then Restore(state)
        else Update(state, enabled) end
    end
    if edge then
        for _, state in pairs(pendingRestore) do Restore(state) end
        for target, state in pairs(pendingPause) do
            if not visible[target] and not Update(state, false) and domain == "PLAYER_REGEN_DISABLED" then
                Cancel(target, false)
            end
        end
    end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
eventFrame:SetScript("OnEvent", Refresh)
NS.Registry.AddListener(ScrollMotion, Refresh)
NS.GenericWindows.SetScrollMotionProvider(ScrollMotion.Track, ScrollMotion.ReleaseOwner)
NS.ScrollBarSkin.SetScrollMotionProvider(ScrollMotion.Track, ScrollMotion.Release)
