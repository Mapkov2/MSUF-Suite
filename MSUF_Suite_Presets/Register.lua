local _, Presets = ...
-- Last file of the addon: the core loader (MSUF_Suite/Core/Presets.lua) takes
-- every preset string from this addon's table and marks the presets loaded.
getmetatable(Presets).__index.Presets.Publish(Presets)
