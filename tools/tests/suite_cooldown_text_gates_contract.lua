-- Independent switches outside the Cooldown Manager use the same menu gates.
local root = assert(arg[1])
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local P, S, Kinds = F.optionsNS, F.S, F.Suite.NameplateKinds
local function Check(id, key, expected)
    local rule = assert(S.catalog[id].rules[key], key)
    local ok, why = P.RuleEnabled(id, rule, nil, true)
    assert(ok == expected, key .. " should be " .. tostring(expected) .. ": " .. tostring(why))
end

local id = "cursorEffects"
if F.Suite.Client.isForever then
    Check(id, "showGCD", false)
else
    local cursor = S.Config(id)
    cursor.enabled, cursor.showGCD, cursor.gcdDetached, cursor.showCast = true, false, true, true
    for _, key in ipairs({ "gcdDetached", "gcdSize", "gcdOpacity", "gcdWhen" }) do Check(id, key, false) end
    Check(id, "castWhen", true)
    cursor.showGCD, cursor.showCast = true, false
    Check(id, "gcdSize", true)
    Check(id, "gcdCursorSize", false)
    Check(id, "castWhen", false)
    cursor.gcdDetached = false
    Check(id, "gcdSize", false)
    Check(id, "gcdCursorSize", true)
    Check(id, "gcdThickness", false)
    cursor.gcdOutside = true
    Check(id, "gcdThickness", true)
    cursor.showCast, cursor.showDot, cursor.showTrail = true, true, true
    Check(id, "castThickness", false)
    Check(id, "castEdgeScale", false)
    Check(id, "dotThickness", false)
    Check(id, "trailDotSize", true)
    Check(id, "trailWidth", false)
    cursor.castStyle, cursor.dotStyle, cursor.trailStyle, cursor.castSpark = 2, 2, 2, true
    Check(id, "castThickness", true)
    Check(id, "castEdgeScale", true)
    Check(id, "dotThickness", true)
    Check(id, "trailDotSize", false)
    Check(id, "trailWidth", true)
    Check(id, "gcdWhen", true)
end

id = "nameplates"
local plates = S.Config(id)
plates.enabled = true
for kind in pairs(Kinds.Bit) do
    for _, field in ipairs({ "Time", "Stack" }) do
        local prefix = "aura" .. field
        local switch = Kinds.Key(kind, prefix .. "Text")
        plates[switch] = false
        for _, suffix in ipairs({ "Point", "X", "Y", "Size", "Color" }) do
            local key = Kinds.Key(kind, prefix .. suffix)
            assert(S.catalog[id].rules[key].enableKey == switch, key .. " must follow " .. switch)
            Check(id, key, false)
        end
        plates[switch] = true
        Check(id, Kinds.Key(kind, prefix .. "X"), true)
    end
end

-- The breakdown's spell tooltips come without the list's hover tooltip (Breakdown.lua SpellEnter).
local meter = S.Config("damageMeter")
meter.enabled, meter.hoverTooltip = true, false
Check("damageMeter", "spellTooltips", true)
Check("damageMeter", "tooltipRows", false)
Check("damageMeter", "tooltipScale", false)
print("suite_cooldown_text_gates_contract: ok")
