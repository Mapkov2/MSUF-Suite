-- Boot the Suite geometry provider with and without the current Core export.
local root = assert(arg[1], "repository root required")
local file = assert(io.open(root .. "/MSUF_Suite/Core/Platform.lua", "rb"))
local source = file:read("*a")
file:close()
local body = assert(source:match("function Suite%.PixelLayoutRegion%b().-\r?\nend"))
local Suite = { InCombat = function() return false end }
local core = { PublicGlobals = {} }
local setup = assert(loadstring("local Suite, MSUF = ...\n" .. body))
setup(Suite, core)
local calls = 0
local region = { SetRoundLayoutToNearestPixel = function(_, enabled) assert(enabled) calls = calls + 1 end }
assert(Suite.PixelLayoutRegion(region) == region and calls == 1, "native fallback did not opt in once")
assert(Suite.PixelLayoutRegion(region, true) == region and calls == 1, "logical owner was rounded")
region.IsProtected = function() return true end
Suite.InCombat = function() return true end
assert(Suite.PixelLayoutRegion(region) == region and calls == 1, "protected region rounded in combat")
local token = {}
function region:SetBackdrop(spec) assert(spec == token) return token end
assert(Suite.PixelLayoutRegion(region, "SetBackdrop", token) == token, "fallback lost backdrop setter")
core.PublicGlobals.MSUF_PixelLayoutRegion = function(actual, policy, spec)
    assert(actual == region and policy == "SetBackdrop" and spec == token)
    return token
end
assert(Suite.PixelLayoutRegion(region, "SetBackdrop", token) == token, "Core pixel policy was not delegated")
print("suite_pixel_layout_contract: passed")
