-- The skin's shared helpers that replaced copies in several adapters:
-- Safety.Isolated (hook bodies as their own error boundary) and
-- AdapterKit.FontPath (the client's normal text font). The owner registry
-- that replaced AdapterKit.DeferForOwner has its own contract
-- (suite_skin_owner_registry_contract.lua). Real Safety.lua and AdapterKit.lua.
local root = assert(arg[1], "Suite root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end

local restricted = setmetatable({}, { __index = function() error("read a restricted UI object") end })
issecretvalue = function(value) return rawequal(value, restricted) end
local reported = {}
securecallfunction = function(callback, ...)
    local results = { pcall(callback, ...) }
    if not results[1] then
        reported[#reported + 1] = tostring(results[2])
        return
    end
    return unpack(results, 2, table.maxn(results))
end

local NS = {
    IsCombatLocked = function() return false end,
    Registry = { AddListener = function() end },
}
for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "Adapters/AdapterKit.lua" }) do
    assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS)
end
local Safety, Kit = NS.Safety, NS.AdapterKit

local observed = {}
local function VisitRegion(region, first, second, third)
    Check(first == "first" and second == nil and third == "third", "region arguments changed")
    observed[#observed + 1] = region:GetName()
end
local function Named(name)
    return { GetName = function() return name end }
end
local forbidden = { IsForbidden = function() return true end }
local contextual = {
    CanBeAccessedInContext = function() return false end,
    GetName = function() error("read artwork while restricted") end,
    GetRegions = function() error("enumerated a restricted frame") end,
}
local panel = { GetRegions = function()
    return Named("before"), restricted, forbidden, contextual, Named("after")
end }
Kit.ForEachRegion(panel, VisitRegion, "first", nil, "third")
Kit.ForEachRegion(restricted, VisitRegion, "first", nil, "third")
Kit.ForEachRegion(contextual, VisitRegion, "first", nil, "third")
Check(#observed == 2 and observed[1] == "before" and observed[2] == "after",
    "restricted regions prevented public artwork from being read in order")

-- Isolated: one wrapper per callback; an error is reported and the caller goes on.
local calls = 0
local function Body(value)
    calls = calls + 1
    if value == "raise" then error("contract: hook raised") end
end
local hook = Safety.Isolated(Body)
Check(Safety.Isolated(Body) == hook, "hooking the same callback twice made two wrappers")
hook("fine")
local ok = pcall(hook, "raise")
Check(ok and calls == 2 and #reported == 1, "a raising hook body escaped into Blizzard's caller or was not reported")

-- FontPath: GameFontNormal's face, else the standard text font, else Friz.
GameFontNormal = { GetFont = function() return "Fonts\\Normal.ttf", 12, "" end }
Check(Kit.FontPath() == "Fonts\\Normal.ttf", "FontPath did not read GameFontNormal")
GameFontNormal = { GetFont = function() return nil end }
STANDARD_TEXT_FONT = "Fonts\\Standard.ttf"
Check(Kit.FontPath() == "Fonts\\Standard.ttf", "FontPath did not fall back to the standard text font")
STANDARD_TEXT_FONT = nil
Check(Kit.FontPath() == Kit.DEFAULT_FONT and Kit.DEFAULT_FONT == "Fonts\\FRIZQT__.TTF",
    "FontPath did not fall back to Friz Quadrata")

print("Suite skin kit helpers: " .. checks .. " checks passed")
