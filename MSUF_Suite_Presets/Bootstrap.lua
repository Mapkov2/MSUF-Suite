local _, Presets = ...
-- The preset files call this addon's table Suite, as tools/build_*_factory.py
-- writes them. Reads fall through to the Suite core, so a preset can ask
-- Suite.Client which game runs; Register.lua hands the strings to the core.
setmetatable(Presets, { __index = assert(_G.MSUFSuite, "MSUF_Suite is required") })
