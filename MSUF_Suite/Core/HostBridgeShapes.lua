local _, Suite = ...
local HostBridge = Suite.HostBridge
-- MSUF's frame shapes: the interface MSUF_HostAPI.GetFrameShapes() hands out (HOST_API_SPEC.md, frame shapes
-- addendum of 2026-12-19): Parts(), Label(part), Get(part) -> family, size, lean, Set(part, family, size, lean)
-- -> changed (false in combat), Revision(). nil on hosts without it: STYLE > Shapes then lists no MSUF row and
-- a global change leaves MSUF's frames as they are. Resolved at the first use that finds it, like the core API.
local frameShapes
function HostBridge.FrameShapes()
    if not frameShapes then
        local api = HostBridge.CoreAPI()
        local get = api and api.GetFrameShapes
        local shapes = type(get) == "function" and get() or nil
        frameShapes = type(shapes) == "table" and shapes or nil
    end
    return frameShapes
end

-- MSUF's border styles (Runtime/MSUF_BorderStyles.lua): the list its auras offer (its own art, Blizzard's and shared
-- media borders) and the painter of their eight pieces. nil on hosts without them: icon borders stay solid.
function HostBridge.BorderStyles()
    local host = HostBridge.Namespace()
    local styles = host and host.BorderStyles or _G.MSUF_BorderStyles
    return type(styles) == "table" and styles or nil
end
