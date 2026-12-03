-- A detached caption test loads the same public-value reader as the Suite TOC.
local addon, owner = ...
local root = assert(arg[1])
local readers = assert(loadfile(root .. "/tools/fixtures/core_public_values.lua"))
setfenv(readers, getfenv(1))
owner.IsSecret = owner.IsSecret or readers().IsSecret
local caption = assert(loadfile(root .. "/MSUF_Suite/Core/WindowCaption.lua"))
setfenv(caption, getfenv(1))
return caption(addon, owner)
