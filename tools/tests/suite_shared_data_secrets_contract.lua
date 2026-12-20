-- A single native test covers each durability pair and the complete return tuple.
-- The fallback still tests every value before allowing a cache write.
local root = assert(arg[1], "repository root required")

local function Exercise(native)
    local secret = {}
    local checks, pairsChecked, reads, mode, now = 0, 0, 0, "normal", 0
    local function IsSecret(v)
        checks = checks + 1
        return v == secret
    end
    local function AnySecret(...)
        local count = select("#", ...)
        assert(count > 0, "no values should need no native test")
        checks = checks + 1
        if count == 2 then pairsChecked = pairsChecked + 1 end
        for i = 1, count do
            if (select(i, ...)) == secret then return true end
        end
        return false
    end
    local env = setmetatable({
        hasanysecretvalues = native and AnySecret or false,
        GetTime = function() return now end,
        GetInventoryItemDurability = function(slot)
            reads = reads + 1
            if mode == "secret" and slot == 1 then return secret, 100 end
            if mode == "nilSecret" and slot == 3 then return nil, secret end
            if mode == "hiddenLast" and slot == 19 then return 42, secret end
            if slot == 4 then return 0, 100 end
            if slot == 18 then return 125, 100 end
            if slot == 19 then return 20, 40 end
            if slot == 2 then return 0 / 0, 100 end
            if slot == 3 then return 90, math.huge end
        end,
    }, { __index = _G })
    local S = { Public = function(v) return not IsSecret(v) end }
    local source = assert(loadfile(root .. "/MSUF_Suite_Modules/DataSources.lua"))
    setfenv(source, env)("MSUF_Suite_Modules", { NS = { IsSecret = IsSecret }, Suite = S })

    local low, total, maximum = S.ReadInfoSource("durability")
    assert(low == 0 and total == 120 and maximum == 240 and reads == 19, "changed durability result or lost a slot")
    local budget = native and 20 or 41
    assert(checks == budget and pairsChecked == (native and 19 or 0), "unexpected durability check count " .. checks)
    assert(S.ReadInfoSource("durability") == 0 and checks == budget and reads == 19, "cache hit repeated a read")
    for label, expected in pairs({ secret = 1, nilSecret = 3, hiddenLast = 19 }) do
        mode, reads, now = label, 0, now + 1
        assert(S.ReadInfoSource("durability") == nil and reads == expected, "accepted a restricted slot " .. label)
    end
    local function Sample(...)
        local values = { n = select("#", ...), ... }
        return function() return unpack(values, 1, values.n) end
    end
    local function Read(...)
        return S.ReadSharedData("tuple", 1, Sample(...))
    end
    checks = 0
    assert(Read(1, nil, false, 4, secret) == nil, "a secret beyond slot four reached the cache")
    assert(checks == (native and 1 or 5), "did not validate all values together")
    local a, b, c, e, f = Read(1, nil, false, 4, 5)
    assert(a == 1 and b == nil and c == false and e == 4 and f == 5, "invalid read poisoned the public retry")
    now = now + 2
    assert(select("#", Read(9, nil)) == 2 and Read() == 9, "lost a trailing nil or retained stale values")
    now = now + 2
    assert(select("#", Read()) == 0, "empty reader changed arity")
end

Exercise(true)
Exercise(false)
print("Shared data keeps every slot, validates full tuples and preserves retry and cache behavior")
