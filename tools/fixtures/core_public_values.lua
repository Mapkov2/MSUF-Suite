local root = assert(arg[1])
local host = setmetatable({ MSUF_NS = {} }, { __index = getfenv(1) })
host._G = host
local platform = assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua"))
setfenv(platform, host)
local core = {}
platform("MSUF_Suite", core)
return core
