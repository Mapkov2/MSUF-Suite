-- Run the real event map with the native tuple API. The main CDM contract
-- also exercises the fallback without it.
local root = assert(arg[1])
local probes = 0
local function Keep(value)
    if not issecretvalue(value) then return value end
end
function scrubsecretvalues(spell, base, category, recovery, item)
    spell = Keep(spell)
    if spell == 9876543 then probes = probes + 1 end
    return spell, Keep(base), Keep(category), Keep(recovery), Keep(item)
end

dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_contract.lua", [=[
do (function()
    local event = "SPELL_UPDATE_COOLDOWN"
    cdCalls = 0
    assert(Fire(event, 9876543))
    assert(cdCalls == 0, "an unknown spell woke the cooldown plan")
    Fire(event, 999999, 101, SECRET_NUM, SECRET_NUM, SECRET_NUM)
    assert(cdCalls == 1, "secret neighbours hid a public base spell")
    cdCalls = 0
    Fire(event, 101, 201, SECRET_NUM, SECRET_NUM, SECRET_NUM)
    assert(cdCalls == 2, "distinct public spell and base routes must both run")
    local potion = C.entries.b52
    Fire(event, SECRET_NUM, 431933, 4, SECRET_NUM, 212266)
    assert(potion.catSpell == 431933 and potion.catItem == 212266,
        "an unnamed event lost its public category source")
    Fire(event, 431932, SECRET_NUM, SECRET_NUM, nil, 212265)
    assert(potion.catSpell == 431933 and potion.catItem == 212266,
        "an unreadable category changed a potion source")

    C.Index.AddSpell(e11, 9876542)
    cdCalls = 0
    Fire(event, 9876542, 101)
    assert(cdCalls == 1, "the alias and base routes refreshed the same entry twice")
    -- A setter can dispatch another merged event for the same entry.
    -- The outer base route must not replay it when the nested event returns.
    local widget = e11.icon.cd
    local put, entered = widget.SetCooldownFromDurationObject, false
    function widget:SetCooldownFromDurationObject(...)
        put(self, ...)
        if entered then return end
        entered = true
        Fire(event, 9876542, 101)
    end
    cdState[101] = { start = now, length = 8 }
    cdCalls = 0
    Fire(event, 9876542, 101)
    widget.SetCooldownFromDurationObject = put
    assert(entered and cdCalls == 2, "nested alias replayed a cooldown job " .. cdCalls)
    cdState[101] = nil
    Fire(event, 101)
    config.showGCD = true
    module:Refresh()
    Run()
    cdCalls = 0
    Fire(event, 101, 201, nil, 133)
    assert(cdCalls == 7, "the GCD set must include both spell routes exactly once")
    -- A single spell update during a GCD sweep supersedes the pending job.
    local count, nested = e11.icon.count, false
    local set = count.SetText
    function count:SetText(...)
        set(self, ...)
        if nested then return end
        nested = true
        Fire(event, 201)
    end
    cdCalls = 0
    Fire(event, 999999, nil, nil, 133)
    count.SetText = set
    assert(nested and cdCalls == 7, "the GCD sweep replayed a newer spell update " .. cdCalls)
    config.showGCD = false
    module:Refresh()
    Run()

    chargeState[101].isActive = true
    Fire(event, 101)
    Run()
    assert(e11.icon.chargeSet, "fixture needs a running recharge")
    local refresh, reasons = C.Time.Refresh, {}
    C.Time.Refresh = function(entry, reason, ...)
        if entry == e11 then reasons[#reasons + 1] = reason end
        return refresh(entry, reason, ...)
    end
    for _, mark in ipairs({"item", "count", "recharge", "charges", "full"}) do
        C.Flush.Mark(e11, mark)
        for i = 1, 10 do assert(Fire("SPELL_UPDATE_CHARGES")) end
        Run()
        local expected = (mark == "full" or mark == "charges") and mark or "recharge"
        assert(#reasons == 1 and reasons[1] == expected, "charge burst lost priority of " .. mark)
        reasons[1] = nil
    end
    C.Time.Refresh = refresh
end)() end
]=], "-- A matched cooldown event in steady state")
assert(probes == 1, "expected one native field scrub per named cooldown event")
print("CDM event recipients, mixed secrets and charge bursts passed")
