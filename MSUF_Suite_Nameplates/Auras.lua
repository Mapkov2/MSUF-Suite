local _, private = ...
local NS, S = private.NS, private.Suite
local PlateScope = private.PlateScope
local IsSecret = NS.IsSecret or function(value) return not S.Public(value) end
-- Click-through for Blizzard's nameplate aura buttons. A protected button
-- refuses SetMouseClickEnabled in combat with ADDON_ACTION_BLOCKED, which is
-- not a Lua error, so such a change waits for the end of combat.
local Auras = {}
private.Auras = Auras
local M
-- Click-through is a property of a pooled button frame. Blizzard's pool
-- reset (Blizzard_NamePlateAuras.lua auraItemFrameResetCallback),
-- NamePlateAuraItemMixin and RefreshAuras never touch its mouse state (live,
-- ptr2 and forever), and a pool makes a new button only when every button it
-- has is active. Once a walk left every active button click-through,
-- peaks[pool] keeps that active count: RefreshAuras releases them all onto
-- the pool's stack (SecureStack, last in first out) before it acquires, so a
-- later refresh with no more active buttons can only show buttons that
-- already are, and one GetNumActive replaces the walk. The 2026-10-07 raid
-- trace ran 1,716 pool walks in 60 s (ApplyPool 11.5 ms self through the
-- secure pool proxy, SetClickthrough 7.3 ms) for 1,368 buttons; the
-- 2026-10-11 raid trace (without peaks) 2,754 walks in 88 s, 0.24 ms/s.
-- A peak is the count of the last complete walk, never a high-water mark
-- kept across an incomplete one: a button that could not change (protected
-- in combat) or read as secret leaves its pool without a peak, so the next
-- refresh walks again until a walk completes. A refresh the module does not
-- follow (switched off or inactive) can add buttons unseen and drops the
-- pool's peak; Restore hands clicks back and forgets every peak.
local peaks = setmetatable({}, { __mode = "k" })
local duplicateStates = setmetatable({}, { __mode = "k" })
-- The lane each observed aura frame refreshes last: its CrowdControlListFrame,
-- a parentKey child from Blizzard_NamePlates.xml that no client code assigns
-- again (Retail and Forever), checked once by Observe. The 2026-11-15 raid
-- trace ran AfterList 6,339 times in 158 s, two of three for a lane that is
-- not the last: those cost one check of the lane and one table read instead
-- of a frame field read and two checks.
local lastLanes = setmetatable({}, { __mode = "k" })
local hidden = setmetatable({}, { __mode = "k" })
local hiddenAlpha = setmetatable({}, { __mode = "k" })
local hiddenMotion = setmetatable({}, { __mode = "k" })
local hiddenClick = setmetatable({}, { __mode = "k" })
local hiddenCounts = setmetatable({}, { __mode = "k" })
local hiddenTotal = 0
local pending = {}
local refreshQueue, refreshPending = {}, false
local restoreFrame, secrecyFrame, watchingSecrecy
local clickOwners = setmetatable({}, { __mode = "k" })
local clickFrames = setmetatable({}, { __mode = "k" })
-- The click-through policy of each plate type (true, false or one choice per lane) and whether any type has one.
local policies, anyPolicy = {}, false
local grids, activeGrids = private.PlateAnchors and private.PlateAnchors.grids, setmetatable({}, { __mode = "k" })
local anyGrid, gridRestore = false, {}

local function SkinAllowed(auras)
    return not private.IsSkinSuppressed or not private.IsSkinSuppressed(M.auraHooks[auras])
end

-- A boolean covers the common case. Only mixed choices need a lane lookup
-- when Blizzard moves a recycled button to another row. A lane a plate type
-- has no row for follows the type's own click-through choice.
local function CompilePolicy(config, scope)
    local Model = NS.NameplateAuraDisplay
    local fallback, policy = config[Model.Own(scope, "auraClickthrough")] == true, {}
    for _, row in ipairs(Model.NativeRows) do
        policy[row.key] = Model.Clickthrough(config[Model.Prefix(scope, row) .. "Clickthrough"], fallback)
    end
    if policy.buff == policy.debuff and policy.buff == policy.control then return policy.buff end
    return policy
end

function Auras.Configure(config)
    anyPolicy = false
    anyGrid = grids and next(grids) ~= nil
    Auras.gridsInUse = anyGrid or next(activeGrids) ~= nil or next(gridRestore) ~= nil
    for _, scope in ipairs(NS.NameplateAuraDisplay.Scopes) do
        local policy = CompilePolicy(config, scope)
        policies[scope.key] = policy
        anyPolicy = anyPolicy or policy ~= false
    end
    if not anyPolicy then
        for pool in pairs(peaks) do peaks[pool] = nil end
    end
end

-- The plate type's policy; false for a plate whose type is not known yet.
local function Policy(auras, uf)
    if not anyPolicy then return false end
    uf = uf or M.auraHooks[auras]
    local kind = uf and PlateScope(uf)
    return kind and policies[kind] or false
end

function Auras.Bind(module) M = module end

local function Safe(frame)
    return S.Public(frame) and frame and not NS.Safety.IsForbidden(frame)
end

-- IsProtected also reports implicit protection (a secure descendant).
local function CanChange(button, unprotectedOnly)
    if not unprotectedOnly and not NS.IsCombatLocked() then return true end
    local protected = button:IsProtected()
    return S.Public(protected) and protected == false
end

local function OnCombatEnd(frame)
    if NS.IsCombatLocked() then return end
    frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
    Auras.RestoreClicks()
end

local CanAccess = private.CanAccessContext
local function Writable(button, unprotectedOnly)
    return CanAccess(button) and CanChange(button, unprotectedOnly)
end

-- GridLayoutFrame anchors each icon directly to its list's bottom corner.
-- Replace only that same point, never Blizzard's layout fields, cache or aura data.
-- Pool release clears it. For a live reset use the current (scale-dependent) stride.
local floor = math.floor
local function PlaceIcon(button, lane, layout, original, size, fresh)
    if not CanAccess(lane) or not canaccesstable(lane) or not canaccesstable(button) then return false end
    local index = button.layoutIndex
    if not S.Finite(index) or index < 1 then return false end
    if fresh and index == 1 and layout.x == 0 and layout.y == 0 then return true end
    local stride = layout and layout.stride or lane.stride
    if not S.Finite(stride) or stride < 1 then return false end
    local slot = index - 1
    local column, line = slot % stride, floor(slot / stride)
    local point = original.point
    local x, y
    if layout then
        local step = size + layout.gap
        x, y = layout.x * size + column * step * layout.dx, layout.y * size + line * step * layout.dy
    else
        x, y = column * (point == "BOTTOMRIGHT" and -size or size), line * size
    end
    if not CanChange(button, true) then return false end
    -- This uses the same point and direct parent as Blizzard. It stays
    -- within the restricted nameplate anchor family (see Power.CanAttach).
    button:SetPoint(point, lane, point, x, y)
    return true
end

-- Only opted-in plates visit the pool, once after the last list. GetNextActive
-- limits the pass to Blizzard's own buttons, even if an addon added children.
local ApplyButtonPolicy
local function PositionGrid(auras, grid, previous, mixed)
    if not CanAccess(auras) then return false end
    local pool, size = auras.auraItemFramePool, NamePlateConstants.AURA_ITEM_HEIGHT
    if IsSecret(pool) or not pool or not S.Finite(size) then return false end
    local buff, debuff, control = auras.BuffListFrame, auras.DebuffListFrame, auras.CrowdControlListFrame
    if IsSecret(buff) or IsSecret(debuff) or IsSecret(control) then return false end
    if mixed then peaks[pool] = nil end
    local complete, button = true, pool:GetNextActive()
    while not IsSecret(button) and button do
        if CanAccess(button) then
            local lane = button:GetParent()
            if IsSecret(lane) then
                complete = false
            elseif lane then
                local key = lane == debuff and "debuff" or lane == buff and "buff" or lane == control and "control"
                if mixed and key then ApplyButtonPolicy(button, auras, mixed[key]) end
                local layout = grid and grid[key]
                local original = layout or previous and previous[key]
                if original and not PlaceIcon(button, lane, layout, original, size, not previous) then complete = false end
            end
        else
            complete = false
        end
        button = pool:GetNextActive(button)
    end
    return complete and not IsSecret(button)
end

local function SetGrid(uf, auras, grid, recycled)
    local previous = gridRestore[auras] or activeGrids[auras]
    activeGrids[auras], gridRestore[auras] = grid, nil
    if not recycled and (previous or grid) and not PositionGrid(auras, grid, previous) then
        if previous and grid and previous ~= grid then
            -- A refused switch can leave icons from either plan until the next pool reset.
            gridRestore[auras] = { buff = grid.buff or previous.buff, debuff = grid.debuff or previous.debuff,
                control = grid.control or previous.control }
        else
            gridRestore[auras] = previous or grid
        end
        M.pendingPlates[uf] = true
    end
end

function Auras.ReleaseGrid(uf, recycled)
    local auras = uf.AurasFrame
    if not IsSecret(auras) and (activeGrids[auras] or gridRestore[auras]) then SetGrid(uf, auras, nil, recycled) end
end

local function ButtonPolicy(button, policy, buff, debuff, control)
    local lane = button:GetParent()
    if not S.Public(lane) or not lane then return end
    if S.Public(buff) and lane == buff then return policy.buff end
    if S.Public(debuff) and lane == debuff then return policy.debuff end
    if S.Public(control) and lane == control then return policy.control end
end

local function RestoreIcon(button, auras)
    if not Writable(button) then return false end
    local alpha = button:GetAlpha()
    if not S.Finite(alpha) then return false end
    if alpha == 0 then button:SetAlpha(hiddenAlpha[button]) end
    button:SetMouseMotionEnabled(hiddenMotion[button])
    local click = hiddenClick[button]
    local policy = M.active and SkinAllowed(auras) and Policy(auras)
    if policy and policy ~= true then
        policy = ButtonPolicy(button, policy, auras.BuffListFrame, auras.DebuffListFrame, auras.CrowdControlListFrame)
    end
    if policy then
        if click then M.auraButtons[button], clickOwners[button], clickFrames[auras] = true, auras, true end
    else
        button:SetMouseClickEnabled(M.auraButtons[button] or click)
        M.auraButtons[button], clickOwners[button] = nil, nil
    end
    hidden[button], hiddenAlpha[button], hiddenMotion[button], hiddenClick[button], pending[button] = nil, nil, nil, nil, nil
    local left = (hiddenCounts[auras] or 1) - 1
    hiddenCounts[auras] = left > 0 and left or nil
    if hiddenTotal > 0 then hiddenTotal = hiddenTotal - 1 end
    return true
end

local function RetryIcons(frame)
    for button in pairs(pending) do
        local auras = hidden[button]
        if auras then RestoreIcon(button, auras) else pending[button] = nil end
    end
    if not next(pending) then frame:UnregisterAllEvents() end
end

local function RestoreOrDefer(button, auras)
    if RestoreIcon(button, auras) then return end
    pending[button] = true
    if not restoreFrame then
        restoreFrame = CreateFrame("Frame")
        restoreFrame:SetScript("OnEvent", RetryIcons)
    end
    restoreFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    restoreFrame:RegisterEvent("AURA_DATA_PROVIDER_SWITCH")
end

local function HideIcon(button, auras)
    if hidden[button] then
        pending[button] = nil
        return
    end
    local alpha, motion, click = button:GetAlpha(), button:IsMouseMotionEnabled(), button:IsMouseClickEnabled()
    if not S.Finite(alpha) or alpha == 0 or not S.Public(motion) or not S.Public(click) then return end
    hidden[button], hiddenAlpha[button], hiddenMotion[button], hiddenClick[button] = auras, alpha, motion, click
    hiddenCounts[auras] = (hiddenCounts[auras] or 0) + 1
    hiddenTotal = hiddenTotal + 1
    button:SetAlpha(0)
    button:SetMouseMotionEnabled(false)
    button:SetMouseClickEnabled(false)
end

local function RestoreIcons(auras)
    if auras then
        if not hiddenCounts[auras] then return end
    elseif hiddenTotal == 0 and not next(hidden) then
        return
    end
    local seen = 0
    for button, owner in pairs(hidden) do
        if not auras or owner == auras then
            seen = seen + 1
            RestoreOrDefer(button, owner)
        end
    end
    if seen == 0 then
        if auras then hiddenCounts[auras] = nil else hiddenTotal = 0 end
    end
end

local function StopWatchingSecrecy()
    if not watchingSecrecy then return end
    watchingSecrecy = nil
    secrecyFrame:UnregisterAllEvents()
end

local function AuraDataReadable()
    local restricted = C_Secrets.ShouldAurasBeSecret()
    return S.Public(restricted) and restricted == false
end

local function Duplicate(button, state, buffs, debuffs)
    if not state or not Safe(button) or not canaccesstable(button) then return false, false end
    local id = button.spellID
    if not S.Finite(id) then return false, false end
    local dBuffs, dDebuffs = state.duplicateBuffs, state.duplicateDebuffs
    if not (dBuffs and dBuffs[id] or dDebuffs and dDebuffs[id]) then return false, false end
    -- The pooled button must remain restorable when combat lockdown starts.
    if not Writable(button, true) then return false, false end
    local lane = button:GetParent()
    if not S.Public(lane) or not Safe(lane) or (lane ~= buffs and lane ~= debuffs) then return false, false end
    local helpful = lane == buffs
    local ids = helpful and dBuffs or dDebuffs
    if not (ids and ids[id]) then return false, false end
    return private.AuraFilter.Match(state, helpful, id, lane), true
end

local function UpdateDuplicates(auras, state)
    if not AuraDataReadable() then
        if hiddenCounts[auras] then RestoreIcons(auras) end
        return
    end
    local pool = auras.auraItemFramePool
    if IsSecret(pool) or not pool then return end
    if not private.AuraFilter.Visible(state) then
        if hiddenCounts[auras] then RestoreIcons(auras) end
        return
    end
    local buffs, debuffs = auras.BuffListFrame, auras.DebuffListFrame
    local validLanes = S.Public(buffs) and S.Public(debuffs)
    local matched = false
    local button = pool:GetNextActive()
    while S.Public(button) and button do
        local owner = hidden[button]
        local dup, queried = false, false
        if validLanes then dup, queried = Duplicate(button, state, buffs, debuffs) end
        if queried then matched = true end
        if dup then
            HideIcon(button, auras)
        elseif owner then
            RestoreOrDefer(button, owner)
        end
        button = pool:GetNextActive(button)
    end
    if matched then private.AuraFilter.End(state) end
    if not S.Public(button) then RestoreIcons(auras) end
end

local function RefreshAfterAuraEvent()
    refreshPending = false
    for auras in pairs(refreshQueue) do
        refreshQueue[auras] = nil
        local state = duplicateStates[auras]
        if state and Safe(auras) then UpdateDuplicates(auras, state) end
    end
end

local function QueueDuplicateRefresh(auras)
    refreshQueue[auras] = true
    if not refreshPending then
        refreshPending = true
        C_Timer.After(0, RefreshAfterAuraEvent)
    end
end

local function OnAuraAccessChanged(_, event)
    if event == "PLAYER_REGEN_DISABLED" or not AuraDataReadable() then
        RestoreIcons()
        return
    end
    for auras in pairs(duplicateStates) do QueueDuplicateRefresh(auras) end
end

local function ObserveRestrictions()
    if watchingSecrecy then return end
    if not secrecyFrame then
        secrecyFrame = CreateFrame("Frame")
        secrecyFrame:SetScript("OnEvent", OnAuraAccessChanged)
    end
    secrecyFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
    secrecyFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
    secrecyFrame:RegisterEvent("AURA_DATA_PROVIDER_SWITCH")
    watchingSecrecy = true
end

local alreadyOff = setmetatable({}, { __mode = "k" })
local clickEpochs, clickEpochSeq = setmetatable({}, { __mode = "k" }), 0

local function RestoreButton(button, enabled)
    alreadyOff[button] = nil
    if hidden[button] then return true end
    if Safe(button) then
        if not CanChange(button) then return false end
        button:SetMouseClickEnabled(enabled)
    end
    M.auraButtons[button], clickOwners[button] = nil, nil
    return true
end

local function RestorePlateClicks(uf, auras)
    local pool = auras.auraItemFramePool
    if S.Public(pool) and pool then peaks[pool] = nil end
    clickEpochSeq = clickEpochSeq + 1
    clickEpochs[auras] = clickEpochSeq
    if not clickFrames[auras] then return end
    local waiting
    for button, owner in pairs(clickOwners) do
        if owner == auras and not RestoreButton(button, M.auraButtons[button]) then waiting = true end
    end
    clickFrames[auras] = waiting
    if waiting then M.pendingPlates[uf] = true end
end

function Auras.RestorePlate(uf)
    local auras = uf.AurasFrame
    if not Safe(auras) then return end
    Auras.SetDuplicateState(uf, nil)
    RestorePlateClicks(uf, auras)
end

function Auras.RestoreClicks()
    for pool in pairs(peaks) do peaks[pool] = nil end
    for button in pairs(alreadyOff) do alreadyOff[button] = nil end
    local waiting = false
    for auras, previous in pairs(gridRestore) do
        if PositionGrid(auras, activeGrids[auras], previous) then gridRestore[auras] = nil else waiting = true end
    end
    for button, enabled in pairs(M.auraButtons) do
        if not RestoreButton(button, enabled) then waiting = true end
    end
    if not waiting then
        for auras in pairs(clickFrames) do clickFrames[auras] = nil end
        return
    end
    if not M.auraRestoreFrame then
        M.auraRestoreFrame = CreateFrame("Frame")
        M.auraRestoreFrame:SetScript("OnEvent", OnCombatEnd)
    end
    M.auraRestoreFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

function Auras.Restore()
    RestoreIcons()
    StopWatchingSecrecy()
    Auras.RestoreClicks()
end

-- True when the button needs nothing more: click-through by our own write
-- (M.auraButtons keeps it until Restore hands the clicks back; no Blizzard
-- code changes it meanwhile), click-through already, or forbidden (never
-- touched). A protected button in combat waits for the end of combat, which
-- applies its plate again (Skin.lua OnCombatEnded): M.auraHooks maps the
-- plate's aura frame (auras) to its unit frame, a pair Blizzard keeps for
-- the session.
local function SetClickthrough(button, auras)
    local epoch = clickEpochs[auras]
    if not epoch then
        clickEpochSeq = clickEpochSeq + 1
        epoch = clickEpochSeq
        clickEpochs[auras] = epoch
    end
    if M.auraButtons[button] ~= nil or alreadyOff[button] == epoch or not Safe(button) then return true end
    local current = button:IsMouseClickEnabled()
    if not S.Public(current) then return false end
    if current ~= true then
        alreadyOff[button] = epoch
        return true
    end
    if not CanChange(button) then
        M.pendingPlates[M.auraHooks[auras]] = true
        return false
    end
    M.auraButtons[button], clickOwners[button], clickFrames[auras] = current, auras, true
    button:SetMouseClickEnabled(false)
    return true
end

function ApplyButtonPolicy(button, auras, enabled)
    if enabled then return SetClickthrough(button, auras) end
    alreadyOff[button] = nil
    local original = M.auraButtons[button]
    if original and not RestoreButton(button, original) then
        M.pendingPlates[M.auraHooks[auras]] = true
    end
end

local function ApplyMixedPool(pool, auras, policy)
    local buff, debuff, control = auras.BuffListFrame, auras.DebuffListFrame, auras.CrowdControlListFrame
    local button = pool:GetNextActive()
    while S.Public(button) and button do
        if Safe(button) then
            local enabled = ButtonPolicy(button, policy, buff, debuff, control)
            if enabled ~= nil then ApplyButtonPolicy(button, auras, enabled) end
        end
        button = pool:GetNextActive(button)
    end
end

-- GetNextActive (Blizzard_SharedXMLBase Pools.lua, both clients) visits the
-- active buttons without the iterator closure EnumerateActive allocates;
-- GetNumActive is on the same pool proxy (ObjectPoolProxyMixin, both clients).
local function ApplyPool(pool, auras, policy)
    if not S.Public(pool) or not pool then return end
    if not M.active or not policy then
        peaks[pool] = nil
        if M.active and anyPolicy and clickFrames[auras] then
            RestorePlateClicks(M.auraHooks[auras], auras)
        end
        return
    end
    if policy ~= true then
        -- The same active count can now contain buttons in different rows.
        peaks[pool] = nil
        return ApplyMixedPool(pool, auras, policy)
    end
    local count = pool:GetNumActive()
    if IsSecret(count) or type(count) ~= "number" then count = nil end
    local peak = peaks[pool]
    if count and peak and count <= peak then return end
    local done = count ~= nil
    local button = pool:GetNextActive()
    while not IsSecret(button) and button do
        if not SetClickthrough(button, auras) then done = false end
        button = pool:GetNextActive(button)
    end
    peaks[pool] = done and not IsSecret(button) and count or nil
end

local function LossOfControlItem(auras)
    local frame = auras.LossOfControlFrame
    return not IsSecret(frame) and frame and frame.AuraItemFrame
end

local function AfterList(auras, lane)
    -- Both clients refresh Debuffs, Buffs and then Crowd Control, even when
    -- that last lane is hidden. Observe the completed pool without hooking
    -- RefreshAuras itself or looking at the aura list or UNIT_AURA payload.
    if IsSecret(lane) or lane ~= lastLanes[auras] then return end
    local state = duplicateStates[auras]
    if state then
        if AuraDataReadable() then
            -- The native and tracked containers receive UNIT_AURA independently.
            -- Reconcile after both processed it, regardless of their event order.
            QueueDuplicateRefresh(auras)
        elseif hiddenCounts[auras] then
            RestoreIcons(auras)
        end
    end
    local grid = anyGrid and M.active and activeGrids[auras]
    if grid or anyPolicy or clickFrames[auras] then
        local uf = M.auraHooks[auras]
        local suppressed = private.IsSkinSuppressed
        if not suppressed or not suppressed(uf) then
            local policy = anyPolicy and policies[PlateScope(uf)]
            if grid then
                -- A per-row mouse policy needs the same parent lookup. Share this pass.
                local mixed = policy ~= true and policy
                gridRestore[auras] = nil
                if not PositionGrid(auras, grid, nil, mixed) then
                    gridRestore[auras] = grid
                    M.pendingPlates[uf] = true
                    return
                end
                if mixed or not policy and not clickFrames[auras] then return end
            end
            ApplyPool(auras.auraItemFramePool, auras, policy)
        end
    end
end

local function ApplyLossOfControl(auras, policy)
    if policy and policy ~= true then policy = policy.control end
    if not policy and not clickFrames[auras] then return end
    local item = LossOfControlItem(auras)
    if not IsSecret(item) and item then ApplyButtonPolicy(item, auras, policy) end
end

local function OnRefreshLossOfControl(auras)
    if M.active and SkinAllowed(auras) then ApplyLossOfControl(auras, Policy(auras)) end
end

local function Observe(uf, auras)
    if not CanAccess(auras) then M.pendingPlates[uf] = true return false end
    if M.auraHooks[auras] then return true end
    local refresh, lane = auras.RefreshList, auras.CrowdControlListFrame
    if not NS.PublicFunction(refresh) or not CanAccess(lane) then return false end
    lastLanes[auras] = lane
    hooksecurefunc(auras, "RefreshList", AfterList)
    local control = auras.RefreshLossOfControl
    if NS.PublicFunction(control) then
        hooksecurefunc(auras, "RefreshLossOfControl", OnRefreshLossOfControl)
    end
    M.auraHooks[auras] = uf
    return true
end

function Auras.SetDuplicateState(uf, state, exclusions)
    local auras = uf.AurasFrame
    if not Safe(auras) then return end
    if state then
        if not Observe(uf, auras) then return end
        state.duplicateBuffs, state.duplicateDebuffs = exclusions.buff, exclusions.debuff
        duplicateStates[auras] = state
        ObserveRestrictions()
        UpdateDuplicates(auras, state)
    elseif duplicateStates[auras] then
        duplicateStates[auras] = nil
        refreshQueue[auras] = nil
        RestoreIcons(auras)
        if not next(duplicateStates) then StopWatchingSecrecy() end
    end
end

-- Paint also runs when a plate changes faction without leaving the screen.
function Auras.SyncGrid(uf, scope)
    local frame = uf.AurasFrame
    if IsSecret(frame) or not frame then return end
    local grid = anyGrid and grids[scope] or nil
    if activeGrids[frame] == grid and not gridRestore[frame] then return end
    if grid and not Observe(uf, frame) then M.pendingPlates[uf] = true return end
    SetGrid(uf, frame, grid)
end

function Auras.Apply(uf)
    if not anyPolicy then
        if next(M.auraButtons) then Auras.RestoreClicks() end
        return
    end
    local auras = uf.AurasFrame
    if not Safe(auras) then return end
    local policy = Policy(auras, uf)
    if not policy then
        if clickFrames[auras] then
            if not CanAccess(auras) then M.pendingPlates[uf] = true return end
            RestorePlateClicks(uf, auras)
        end
        return
    end
    if not Observe(uf, auras) then return end
    ApplyPool(auras.auraItemFramePool, auras, policy)
    ApplyLossOfControl(auras, policy)
end
