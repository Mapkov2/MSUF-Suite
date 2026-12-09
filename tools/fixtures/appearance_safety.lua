-- Isolated appearance contracts normally construct only their Skin namespace.
-- Supply the real Core readers that the production TOC loads before Safety.
local addon, owner = ...
local root = assert(arg[1])
local readers = assert(loadfile(root .. "/tools/fixtures/core_public_values.lua"))
setfenv(readers, getfenv(1))
local core = readers()
local safetyOwner = { AppearancePrimitives = owner.AppearancePrimitives or owner,
    Public = core.Public, IsSecret = core.IsSecret, Client = core.Client, Safety = core.Safety }
local safety = assert(loadfile(root .. "/MSUF_Suite/Appearance/Safety.lua"))
setfenv(safety, getfenv(1))
return safety(addon, safetyOwner)
