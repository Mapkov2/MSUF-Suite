local _, NS = ...

local Registry = {
    surfaces = setmetatable({}, { __mode = "k" }),
    surfaceTokens = setmetatable({}, { __mode = "k" }),
    tokenConsumers = {},
    listeners = setmetatable({}, { __mode = "k" }),
}
NS.Registry = Registry

local function WeakSet()
    return setmetatable({}, { __mode = "k" })
end

function Registry.GetSurface(target)
    return Registry.surfaces[target]
end

local sharedTokenSets = setmetatable({}, { __mode = "k" })

-- A generation belongs to a material signature. Each signature is shared by
-- every row using it, so a picker change only walks the distinct signatures.
local generation = 0
local independent = { chatColor = true, tooltipStyle = true, readability = true }
function Registry.InvalidateMaterials(_, domain, key)
    if independent[domain] then return end
    generation = generation + 1
    -- Shell opacity controls inherited glass, including panels with no direct
    -- ink or background subscription. Unknown domains stay conservative.
    local token = domain == "color" and key ~= "background" and key ~= "ink" and key
    if domain == "appearance" and (key == "hoverStyle" or key == "hoverIntensity") then token = "hover" end
    if domain == "appearance" and NS.DropdownOptions and NS.DropdownOptions[key] then token = "dropdown" end
    for tokens in pairs(sharedTokenSets) do
        if not token or tokens.customFill and token ~= "dropdown" then
            tokens.paint = generation
        else
            for i = 1, #tokens do
                if tokens[i] == token then tokens.paint = generation break end
            end
        end
    end
end

local function UnsubscribeTokens(target, previous)
    local consumersByToken = Registry.tokenConsumers
    if sharedTokenSets[previous] then
        for index = 1, #previous do
            local consumers = consumersByToken[previous[index]]
            if consumers then consumers[target] = nil end
        end
    else
        for token in pairs(previous) do
            local consumers = consumersByToken[token]
            if consumers then consumers[target] = nil end
        end
    end
end

local function SubscribeTokens(target, tokens)
    local consumersByToken = Registry.tokenConsumers
    for index = 1, tokens and #tokens or 0 do
        local token = tokens[index]
        local consumers = consumersByToken[token]
        if not consumers then
            consumers = WeakSet()
            consumersByToken[token] = consumers
        end
        consumers[target] = true
    end
end

function Registry.RegisterSurface(target, state, tokens, shared)
    Registry.surfaces[target] = state
    -- Every caller paints the surface right after this.
    state.stale = nil
    if shared and tokens and not sharedTokenSets[tokens] then
        sharedTokenSets[tokens] = true
        tokens.paint = generation
    end

    local previous = Registry.surfaceTokens[target]
    if tokens and sharedTokenSets[tokens] then
        if previous == tokens then return end
        if previous then UnsubscribeTokens(target, previous) end
        SubscribeTokens(target, tokens)
        Registry.surfaceTokens[target] = tokens
        return
    end

    -- Mutable caller token lists keep a per-target membership set.
    local bound = previous
    if not bound or sharedTokenSets[bound] then
        if bound then UnsubscribeTokens(target, bound) end
        bound = {}
        Registry.surfaceTokens[target] = bound
    else
        for token in pairs(bound) do bound[token] = false end
    end
    for index = 1, tokens and #tokens or 0 do
        local token = tokens[index]
        if bound[token] == nil then
            local consumers = Registry.tokenConsumers[token]
            if not consumers then
                consumers = WeakSet()
                Registry.tokenConsumers[token] = consumers
            end
            consumers[target] = true
        end
        bound[token] = true
    end
    for token, retained in pairs(bound) do
        if not retained then
            local consumers = Registry.tokenConsumers[token]
            if consumers then consumers[target] = nil end
            bound[token] = nil
        end
    end
end

local function RefreshTarget(target)
    local state = Registry.surfaces[target]
    if state and type(state.refresh) == "function" then
        state.stale = nil
        NS.Safety.Dispatch(state.refresh, state)
    end
end
Registry.RefreshTarget = RefreshTarget

-- PublicAPI names the hidden surfaces a settings pass may leave stale; its
-- show handler repaints them through RefreshTarget.
local WaitsForShow = function() return false end
function Registry.SetShowDeferral(callback) WaitsForShow = callback end

-- Closed, unprotected, named top-level windows with an existing native OnShow
-- handler defer look/color/profile repaints until their OnShow fires.
local staleByRoot = setmetatable({}, { __mode = "k" })
local rootShowHooked = setmetatable({}, { __mode = "k" })
local rootFlushes = {}
local flushPending = setmetatable({}, { __mode = "k" })

-- In combat an unprotected window repaints at once: it holds no protected child. The others wait for the end of combat, and so does
-- the Forever mailbox with its bags, whose own show handler still has to run a protected emote.
local function FlushStaleRoot(root)
    if NS.IsCombatLocked() and (NS.Safety.GetProtection(root) or NS.WindowControlPolicy.MailIsOpen()) then
        if not flushPending[root] then
            flushPending[root] = true
            NS.CombatGate.RunOrDefer("registry:root:" .. tostring(root), function()
                flushPending[root] = nil
                if NS.Safety.Read(root, "IsVisible") == true then FlushStaleRoot(root) end
            end)
        end
        return
    end
    local stale = staleByRoot[root]
    if stale then
        staleByRoot[root] = nil
        for target in pairs(stale) do
            local state = Registry.surfaces[target]
            if state and state.stale then RefreshTarget(target) end
        end
    end
    for index = 1, #rootFlushes do NS.Safety.Dispatch(rootFlushes[index], root) end
end

local function EvaluateRoot(root)
    local Safety = NS.Safety
    if not root or root == UIParent or type(root) ~= "table" or Safety.IsForbidden(root) then return false end
    local name = Safety.Read(root, "GetName")
    if type(name) ~= "string" or name == "" or Safety.Field(_G, name) ~= root then return false end
    local _, expl = Safety.GetProtection(root)
    if expl then return false end
    if Safety.Read(root, "IsVisible") ~= false then return false end
    if Safety.Read(root, "HasScript", "OnShow") ~= true then return false end
    local getScript = Safety.GetMethod(root, "GetScript")
    local hasNative = getScript and getScript(root, "OnShow") ~= nil
    if not hasNative then
        if Safety.NativeLayoutRoot(root)
            or not Safety.CanCreateRegions(root, true) then return false end
    end
    if not rootShowHooked[root] then
        rootShowHooked[root] = true
        Safety.HookScript(root, "OnShow", FlushStaleRoot)
    end
    return root
end

local walkPath = {}
local flushClosedKnown
local cachedSafety, cachedGetProt, cachedRead

function Registry.ClosedCache()
    return flushClosedKnown or {}
end

function Registry.ClosedWindowRoot(target, known)
    local Safety = NS.Safety
    if Safety ~= cachedSafety then
        cachedSafety = Safety
        cachedGetProt = Safety and Safety.GetProtection or nil
        cachedRead = Safety and Safety.Read or nil
    end
    if not target or not cachedGetProt or not Safety.HookScript then return nil end
    local _, te = cachedGetProt(target)
    if te then return nil end
    known = known or flushClosedKnown
    if known then
        local cached = known[target]
        if cached ~= nil then return cached or nil end
        local parent = cachedRead(target, "GetParent")
        if parent and parent ~= UIParent then
            local hit = known[parent]
            if hit ~= nil then
                known[target] = hit
                return hit or nil
            end
        end
    end
    local current, root, depth = target, nil, 0
    for _ = 1, 24 do
        local parent = cachedRead(current, "GetParent")
        if not parent or parent == UIParent then
            root = known and known[current]
            if root == nil then
                root = EvaluateRoot(current)
                if known then known[current] = root end
            end
            break
        end
        local hit = known and known[parent]
        if hit ~= nil then root = hit break end
        depth = depth + 1
        walkPath[depth] = parent
        current = parent
    end
    if root == nil then root = false end
    if known then
        known[target] = root
        for index = 1, depth do
            known[walkPath[index]] = root
            walkPath[index] = nil
        end
    else
        for index = 1, depth do walkPath[index] = nil end
    end
    return root or nil
end

function Registry.RegisterRootFlush(callback)
    if callback then rootFlushes[#rootFlushes + 1] = callback end
end

-- Every deferral is decided before the first paint. Those reads reparent no
-- frame, so known, the answers they share within this pass, stays true.
local function RefreshPass(targets, include)
    local known, closedKnown, eager, count = {}, flushClosedKnown or {}, {}, 0
    local deferClosed = not (NS.DB and NS.DB.enabled == false)
    for target in pairs(targets) do
        local state = Registry.surfaces[target]
        if state and (not include or include(state)) then
            if state.closedMenu or WaitsForShow(target, known) then
                state.stale = true
            else
                local root = deferClosed and not state.preparedShell
                    and Registry.ClosedWindowRoot(target, closedKnown) or nil
                if root then
                    state.stale = true
                    local bucket = staleByRoot[root]
                    if not bucket then
                        bucket = WeakSet()
                        staleByRoot[root] = bucket
                    end
                    bucket[target] = true
                else
                    count = count + 1
                    eager[count] = target
                end
            end
        end
    end
    for index = 1, count do
        RefreshTarget(eager[index])
    end
end

-- Suite Shapes can change without another Attach or Ensure on an open menu.
-- Compare the interned geometry only on a settings flush, never on a frame update.
local function ShapeChanged(state)
    local spec = state.spec
    return spec and (spec.useControlShape or spec.hideWhenRounded or spec.role == "shell" or spec.role == "popup"
        or spec.windowCorners)
        and state.geometry ~= NS.Geometry.Resolve(spec)
end

local function RefreshSuiteShapes()
    RefreshPass(Registry.surfaces, ShapeChanged)
end

function Registry.RefreshToken(token)
    if NS.IsCombatLocked() then
        return false
    end
    local consumers = Registry.tokenConsumers[token]
    if consumers then RefreshPass(consumers) end
    return true
end

function Registry.RefreshAll()
    if NS.IsCombatLocked() then
        return false
    end
    -- Another profile or a page reset brings its colors without a theme setter, and the listeners hear of it
    -- only after this pass. Buttons with their own art repaint for a new generation only.
    Registry.InvalidateMaterials()
    RefreshPass(Registry.surfaces)
    return true
end

------------------------------------------------------------------ coalescing
-- Settings writes arrive once per slider tick or color-picker move, often
-- several per frame. Their surface refreshes and the full passes listeners
-- queue here run once on the next frame, in the order they were first asked
-- for, and after combat when combat started in between.
local queuedTokens = {}
local queuedAll = false
local queuedJobs = {}
local jobOrder = {}
local jobCount = 0
local flushTimer, waitingForCombat, flushing

local function HasQueuedWork()
    return queuedAll or next(queuedTokens) ~= nil or jobCount > 0
end

local function RefreshQueuedSurfaces()
    -- Flush only gets here after combat. Release the pre-edit palette
    -- before any queued surface or listener reads the new colors.
    Registry.beforeColorFlush = nil
    local dispatch = NS.Safety.Dispatch
    if queuedAll then
        queuedAll = false
        for token in pairs(queuedTokens) do queuedTokens[token] = nil end
        dispatch(Registry.RefreshAll)
        return
    end
    local first = next(queuedTokens)
    if not first then return end
    if not next(queuedTokens, first) then
        queuedTokens[first] = nil
        dispatch(Registry.RefreshToken, first)
        return
    end
    -- Snapshot the union before calling any painter. A callback may queue
    -- another token or change its own subscriptions during this pass.
    local targets = {}
    for token in pairs(queuedTokens) do
        queuedTokens[token] = nil
        local consumers = Registry.tokenConsumers[token]
        if consumers then
            for target in pairs(consumers) do targets[target] = true end
        end
    end
    dispatch(RefreshPass, targets)
end

-- Each job is its own boundary; jobs queued while these run join the loop.
local function RunQueuedJobs()
    local dispatch = NS.Safety.Dispatch
    local index = 1
    while index <= jobCount do
        local job = jobOrder[index]
        jobOrder[index] = nil
        if job then
            queuedJobs[job] = nil
            dispatch(job)
        end
        index = index + 1
    end
    jobCount = 0
end

local Flush
local function ResumeFlush()
    waitingForCombat = nil
    Flush()
end

local function CancelFlush()
    if flushTimer then
        flushTimer:Cancel()
        flushTimer = nil
    end
    if waitingForCombat then
        NS.CombatGate.Cancel("registry:queued")
        waitingForCombat = nil
    end
end

Flush = function()
    if flushing or not HasQueuedWork() then return end
    if NS.IsCombatLocked() then
        if not waitingForCombat then
            waitingForCombat = true
            NS.CombatGate.RunOrDefer("registry:queued", ResumeFlush)
        end
        return
    end
    flushing = true
    flushClosedKnown = {}
    repeat
        RefreshQueuedSurfaces()
        RunQueuedJobs()
    until not HasQueuedWork()
    flushClosedKnown = nil
    flushing = false
end

function Registry.FlushStartupLayout()
    if flushing then return end
    CancelFlush()
    Flush()
end

local function FlushNextFrame()
    flushTimer = nil
    Flush()
end

local function ScheduleFlush()
    if flushTimer or waitingForCombat or flushing then return end
    flushTimer = C_Timer.NewTimer(0, FlushNextFrame)
end

-- Refreshes the surfaces that use `token` (every surface when token is nil)
-- once on the next frame.
function Registry.QueueRefresh(token)
    if token == nil then
        queuedAll = true
    else
        queuedTokens[token] = true
    end
    ScheduleFlush()
end

-- Runs job() once on the next frame, however often it is queued before.
function Registry.QueueJob(job)
    if not queuedJobs[job] then
        jobCount = jobCount + 1
        jobOrder[jobCount] = job
        queuedJobs[job] = jobCount
    end
    ScheduleFlush()
end

function Registry.CancelJob(job)
    local index = queuedJobs[job]
    if not index then return end
    queuedJobs[job], jobOrder[index] = nil, false
    -- Preserve the order of unrelated work, including during a flush.
    while jobCount > 0 and jobOrder[jobCount] == false do
        jobOrder[jobCount] = nil
        jobCount = jobCount - 1
    end
    if not flushing and not HasQueuedWork() then CancelFlush() end
end

function Registry.AddListener(owner, callback)
    if type(owner) == "table" and type(callback) == "function" then
        Registry.listeners[owner] = callback
    end
end

function Registry.RemoveListener(owner)
    Registry.listeners[owner] = nil
end

function Registry.NotifyListeners(domain, key)
    if NS.IsCombatLocked() then
        return false
    end
    if domain == "geometry" and key == "suiteShapes" then Registry.QueueJob(RefreshSuiteShapes) end
    -- Other addons can listen through the public API; one failing listener
    -- is reported and does not stop the rest (see Safety.Dispatch). A
    -- listener can add one (WatchSettings), which pairs() must not see, so
    -- the pass runs over the owners of its start; one removed meanwhile is
    -- skipped.
    local dispatch, listeners, owners = NS.Safety.Dispatch, Registry.listeners, {}
    for owner in pairs(listeners) do owners[#owners + 1] = owner end
    for index = 1, #owners do
        local owner = owners[index]
        local callback = listeners[owner]
        if callback then dispatch(callback, owner, domain, key) end
    end
    return true
end

-- Watchers queue a repaint job (once per frame, see QueueJob) after the
-- settings writes it depends on: a key listed in keysByDomain[domain], any
-- theme write except the gradient switch, and a profile switch.
local watchers = {}

local function OnWatchedSetting(watcher, domain, key)
    local keys = watcher.keysByDomain[domain]
    if keys and keys[key]
        or domain == "theme" and key ~= "gradient"
        or domain == "profile" then
        Registry.QueueJob(watcher.job)
    end
end

-- Watching the same job again is a no-op.
function Registry.WatchSettings(job, keysByDomain)
    if watchers[job] then return end
    local watcher = { job = job, keysByDomain = keysByDomain }
    watchers[job] = watcher
    Registry.AddListener(watcher, OnWatchedSetting)
end
