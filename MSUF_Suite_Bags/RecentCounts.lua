local _, P = ...
local NS, S = P.NS, P.Suite
local Slots, Index = P.SlotCache, P.InventoryIndex
local Recent = {}
P.BagRecentCounts = Recent

-- Two carried-inventory totals. A slot move or a stack split keeps their sum
-- unchanged. This extra read path is only active for the opt-in Recent modes.
local current, scratch, seeded = {}, {}, false
local transferUntil
local pendingActive, pendingBag, pendingConfig, timerArmed = false, 0, nil, false

function Recent.CancelDeferred()
    pendingActive, pendingConfig = false, nil
end

function Recent.Reset()
    pendingActive, pendingConfig = false, nil
    seeded, transferUntil = false, nil
end

-- Everything the player wears: slots 1 to 19 and, on Retail, the profession
-- tools and accessories. The list does not change, so the first count reads it.
local wornSlots
local function ReadWornSlots()
    wornSlots = {}
    for slot = 1, 19 do wornSlots[slot] = slot end
    if NS.Client.isForever then return end
    local gear = C_TradeSkillUI.GetProfessionInventorySlots()
    for i = 1, #gear do
        -- Enum.InventorySlots counts from 0, the inventory slots from 1.
        if S.Finite(gear[i]) and gear[i] >= 19 then wornSlots[#wornSlots + 1] = gear[i] + 1 end
    end
end

local function SumBag(out, bag, countsOnly)
    local items, dirtySlots, finite = Slots.info, Slots.dirtySlots, S.Finite
    local count, summed = Slots.Sync(bag, countsOnly, countsOnly and out or nil)
    if summed == false then return false end
    if not summed then
        local base = bag * Slots.KEY
        for key = base + 1, base + count do
            if dirtySlots[key] then return false end
            local item = items[key]
            if item then
                local id, amount = item.itemID, item.stackCount
                if not finite(id) or not finite(amount) then return false end
                out[id] = (out[id] or 0) + amount
            end
        end
    end
    return true
end

local function SumWorn(out)
    if not wornSlots then ReadWornSlots() end
    for i = 1, #wornSlots do
        local id = GetInventoryItemID("player", wornSlots[i])
        if not S.Public(id) then return false end
        if id then out[id] = (out[id] or 0) + 1 end
    end
    return true
end

local function Totals(out)
    for id in pairs(out) do out[id] = nil end
    local last = Enum.BagIndex.ReagentBag
    -- Closed bags only need stack totals. A visual Sync would reread every
    -- occupied slot's quest table after CombatIdle paused the cache.
    local countsOnly = not P.BagsIdle.BagShown()
    for bag = 0, last do
        if not SumBag(out, bag, countsOnly) then return false end
    end
    return SumWorn(out)
end

local function Active(config)
    return config.showRecent and (config.recentNewTypesOnly or config.showRecentGains)
end

function Recent.Wanted(config)
    return Active(config) == true
end

local function Shown(frame)
    if not frame then return false end
    local shown = frame:IsShown()
    return S.Public(shown) and shown == true
end

local function FinishTotals(gainEvent)
    if seeded and gainEvent and not (Shown(BankFrame) or Shown(GuildBankFrame)) then
        local recent = Index.Recent()
        local transfer = Shown(MailFrame) or Shown(TradeFrame) or transferUntil and GetTime() <= transferUntil
        local now = GetServerTime()
        Index.ExpireRecent(recent, now)
        for id, count in pairs(scratch) do
            local before = current[id] or 0
            if count > before then Index.RememberRecentGain(recent, id, before, count, transfer, now) end
        end
    end
    current, scratch, seeded = scratch, current, true
end

local function StepDeferred()
    timerArmed = false
    if not pendingActive then return end
    local config = pendingConfig
    if not config or not Active(config) or NS.IsCombatLocked() then
        pendingActive, pendingConfig = false, nil
        return
    end
    local last = Enum.BagIndex.ReagentBag
    if P.BagsIdle.BagShown() then
        pendingActive, pendingConfig = false, nil
        Recent.Event(config, "PLAYER_REGEN_ENABLED")
        return
    end
    if pendingBag <= last then
        if not SumBag(scratch, pendingBag, true) then
            Recent.Reset()
            return
        end
        pendingBag = pendingBag + 1
        if pendingBag <= last then
            timerArmed = true
            C_Timer.After(0, StepDeferred)
            return
        end
    end
    pendingActive, pendingConfig = false, nil
    if not SumWorn(scratch) then
        Recent.Reset()
        return
    end
    FinishTotals(true)
end

function Recent.ScheduleCombatEnd(config, event)
    if not Active(config) or NS.InCombat(event) then return end
    for id in pairs(scratch) do scratch[id] = nil end
    pendingActive, pendingConfig, pendingBag = true, config, 0
    if not timerArmed then
        timerArmed = true
        C_Timer.After(0, StepDeferred)
    end
end

function Recent.FlushDeferred(config)
    if not pendingActive then return end
    pendingActive, pendingConfig = false, nil
    if config and Active(config) and not NS.IsCombatLocked() then
        Recent.Event(config, "PLAYER_REGEN_ENABLED")
    end
end

function Recent.Event(config, event, first, second)
    if not Active(config) then return end
    if NS.InCombat(event) then
        -- A move can straddle two partial counts while the old unit flag
        -- lingers after regen. Restart the pending sweep from the first bag.
        if pendingActive and event == "BAG_UPDATE_DELAYED" and not NS.IsCombatLocked() then
            for id in pairs(scratch) do scratch[id] = nil end
            pendingBag = 0
        end
        return
    end
    if event == "MAIL_INBOX_UPDATE" then
        if Shown(MailFrame) then transferUntil = GetTime() + 1 end
        return
    elseif event == "TRADE_ACCEPT_UPDATE" then
        transferUntil = S.Public(first) and S.Public(second) and (first == 1 or first == true)
            and (second == 1 or second == true) and GetTime() + 1 or nil
        return
    end
    local owed = pendingActive
    pendingActive, pendingConfig = false, nil
    if not Totals(scratch) then
        Recent.Reset()
        return
    end
    FinishTotals(owed or event == "BAG_UPDATE_DELAYED" or event == "PLAYER_REGEN_ENABLED")
end
