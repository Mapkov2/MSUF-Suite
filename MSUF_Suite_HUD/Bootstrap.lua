local _, private = ...
-- The HUD modules (Core/Catalog/HUD.lua) run on the shared runtime
-- (MSUF_Suite_Modules), which the controller loads first.
local suite = assert(_G.MSUFSuite, "MSUF_Suite is required")
private.NS, private.Suite = suite, suite.Suite
