local _, Suite = ...
-- The setup presets and legacy bundles live in the load-on-demand
-- MSUF_Suite_Presets addon. The standard Suite and Forever factories used
-- to seed new profiles remain in the core (Database.lua).
local Presets = { addon = "MSUF_Suite_Presets" }
Suite.Presets = Presets
local published, attempted = false, false

-- MSUF_Suite_Presets/Register.lua passes its table once all presets ran.
function Presets.Publish(source)
    for key, value in pairs(source) do
        if type(value) == "string" then Suite[key] = value end
    end
    published = true
end

-- True once the presets are available. The first call loads the addon; its
-- completed registration, not LoadAddOn's result, decides (some Forever builds
-- report a diagnostic after the addon ran). A missing or disabled addon leaves
-- the strings unset, which every caller treats as an unavailable preset.
function Presets.Load()
    if published or attempted or Suite.InCombat() then return published end
    attempted = true
    if not Suite.Client.IsAddOnLoaded(Presets.addon) then C_AddOns.LoadAddOn(Presets.addon) end
    return published
end

-- A preset string by its Suite name, such as "ModernDarkUnitFramesCompact".
function Presets.Get(key)
    Presets.Load()
    return Suite[key]
end

-- Installer layout id -> the name its preset strings start with. Pre-Midnight
-- has a WoW Forever edition, which the Forever client prefers.
local LAYOUTS = { modernDark = "ModernDark", blizzard = "Blizzard", darkRaid = "DarkRaid",
    preMidnight = "PreMidnight", wayfarer = "Wayfarer" }

function Presets.IsLayout(layout)
    return LAYOUTS[layout] ~= nil
end

-- part: "Frames", "Module" or "Skin". Nil when the layout is no preset or its
-- presets could not load.
function Presets.Layout(layout, part)
    local name = LAYOUTS[layout]
    if not name then return nil end
    local suffix = part .. "Compact"
    if layout == "preMidnight" and Suite.Client.isForever then
        return Presets.Get("PreMidnightForever" .. suffix) or Presets.Get(name .. suffix)
    end
    return Presets.Get(name .. suffix)
end
