-- The optional setup presets (MSUF_Suite_Presets: Modern Dark, MSUF Blizzard,
-- Dark Raid, Pre-Midnight, Wayfarer, Nexus) load on first use instead of with the
-- core at every login (MSUF_Suite/Core/Presets.lua). Checks the manifests, a
-- core boot without them, one load for setup and the host's preset list on
-- Retail and Forever, the host's own Modern Dark frames, and a missing addon
-- that leaves those layouts unavailable instead of installing other frames.
local root = assert(arg[1], "repository root required")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local ADDON = "MSUF_Suite_Presets"

------------------------------------------------------------------ manifests
local inCore = {}
for _, file in ipairs(Support.TocFiles(root, "MSUF_Suite")) do inCore[file] = true end
local files = Support.TocFiles(root, ADDON)
assert(files[1] == "Bootstrap.lua" and files[#files] == "Register.lua",
    "the presets must start with Bootstrap.lua and end with Register.lua")
for _, file in ipairs(files) do
    assert(not inCore["Core/" .. file], file .. " still loads with the core")
end
assert(inCore["Core/Presets.lua"] and inCore["Core/DarkRaidDungeonLists.lua"], "the core lost its preset loader")
local handle = assert(io.open(root .. "/" .. ADDON .. "/" .. ADDON .. "_Mainline.toc", "rb"))
local toc = handle:read("*a"):gsub("\r", "")
handle:close()
assert(toc:find("\n## LoadOnDemand: 1\n", 1, true), "the presets must load on demand")
assert(toc:find("\n## Dependencies: MSUF_Suite\n", 1, true), "the presets depend on the Suite core alone")

------------------------------------------------------------------ runtime
local PRESET_NAMES = { "ModernDarkFramesCompact", "ModernDarkUnitFramesCompact", "ModernDarkModuleCompact",
    "BlizzardFramesCompact", "BlizzardSkinCompact", "DarkRaidModuleCompact", "PreMidnightFramesCompact",
    "PreMidnightModuleCompact", "WayfarerFramesCompact", "WayfarerSkinCompact",
    "NexusFramesCompact", "NexusModuleCompact", "NexusSkinCompact",
    "CenteredFramesCompact", "CenteredModuleCompact", "CenteredSkinCompact",
    "ShaFramesCompact", "ShaModuleCompact", "ShaSkinCompact",
    "YuluFramesCompact", "YuluModuleCompact", "YuluSkinCompact",
    "DeckFramesCompact", "DeckModuleCompact", "DeckSkinCompact" }

local function Boot(options)
    local Suite = H.Setup(options)
    assert(loadfile(root .. "/MSUF_Suite/Core/API.lua"))("MSUF_Suite", Suite)
    local loads, load = 0, C_AddOns.LoadAddOn
    C_AddOns.LoadAddOn = function(name)
        if name == ADDON then loads = loads + 1 end
        return load(name)
    end
    return Suite, function() return loads end
end

for _, forever in ipairs({ false, true }) do
    local label = forever and "Forever" or "Retail"
    local Suite, Loads = Boot({ root = root, forever = forever })
    assert(Suite.Client.isForever == forever, label .. ": wrong client model")
    for _, name in ipairs(PRESET_NAMES) do
        assert(Suite[name] == nil, label .. ": " .. name .. " loaded with the core")
    end
    assert(type(Suite.DarkRaidDungeonLists) == "string", label .. ": profile variants lost the Dark Raid dungeon lists")
    assert(type(Suite.RetailFactoryModuleCompact) == "string" and type(Suite.ForeverFactoryModuleCompact) == "string",
        label .. ": the standard factories left the core")
    assert(Loads() == 0, label .. ": the core boot loaded the presets")

    local offered, recommended = {}, nil
    for _, preset in ipairs(Suite.API.GetSetupFramePresets()) do
        offered[preset.name] = preset.compact
        if preset.recommended then recommended = preset.name end
    end
    assert(Loads() == 1, label .. ": the host's preset list did not load the presets once")
    for _, name in ipairs(PRESET_NAMES) do
        assert(type(Suite[name]) == "string", label .. ": " .. name .. " missing after the load")
    end
    assert(offered["Modern Dark"] == Suite.ModernDarkUnitFramesCompact, label .. ": Modern Dark frames")
    assert(offered["MSUF Blizzard"] == Suite.BlizzardFramesCompact, label .. ": MSUF Blizzard frames")
    assert(not offered["Dark Raid"] and not offered["Modern MSUF Suite"] and not offered["MSUF Suite Forever"],
        label .. ": retired layouts still appear in the Core picker")
    assert(recommended == (forever and "Modern Raid UI" or nil), label .. ": wrong suggested UF/GF profile")
    assert(offered["Wayfarer"] == Suite.WayfarerFramesCompact, label .. ": Wayfarer frames")
    assert(offered["Centered UI"] and offered["Steam Deck"] and offered["Portrait Focused Glow"]
        and offered["Cinematic"] and offered["Yulu Style"] and #Suite.InstallerProfiles.Layouts == 10)
    assert(not offered["Sha Season 1"] and not Suite.InstallerProfiles.Find("sha"), label .. ": private preset in setup")
    assert(Suite.Presets.Layout("sha", "Frames") == Suite.ShaFramesCompact, label .. ": private preset unavailable")
    assert(offered.Nexus and offered.Nexus == Suite.NexusFramesCompact, label .. ": Nexus frames")
    -- Pre-Midnight's WoW Forever edition only runs on Forever (Bootstrap.lua reads Suite.Client).
    assert((Suite.PreMidnightForeverFramesCompact ~= nil) == forever, label .. ": Forever Pre-Midnight edition")
    local preMidnight = forever and Suite.PreMidnightForeverFramesCompact or Suite.PreMidnightFramesCompact
    assert(offered["Modern Raid UI"] == preMidnight, label .. ": Pre-Midnight frames")
    assert(Suite.HostBridge.LayoutFrameCompact("darkRaid") == Suite.DarkRaidFramesCompact, label .. ": Dark Raid layout")
    assert(Suite.HostBridge.LayoutFrameCompact("forever") == Suite.HostBridge.FactoryFrameCompact(true),
        label .. ": the standard Forever layout")
    assert(Suite.Presets.Load() and Loads() == 1, label .. ": the presets loaded again")
end

-- A host with its own Modern Dark frames needs no presets for them.
do
    local Suite, Loads = Boot({ root = root })
    MSUF_NS.MSUF_MODERN_DARK_PROFILE_COMPACT = "MSUF3:host-modern-dark"
    assert(Suite.HostBridge.LayoutFrameCompact("modernDark") == "MSUF3:host-modern-dark", "host Modern Dark frames")
    assert(Loads() == 0, "the host's Modern Dark frames loaded the presets")
    MSUF_NS.MSUF_MODERN_DARK_PROFILE_COMPACT = nil
end

-- A missing presets addon: those layouts are unavailable, the standard ones stay.
do
    local Suite, Loads = Boot({ root = root, addons = { [ADDON] = false } })
    for _, layout in ipairs({ "wayfarer", "darkRaid", "blizzard", "preMidnight", "modernDark" }) do
        assert(Suite.HostBridge.LayoutFrameCompact(layout) == nil, layout .. " fell back to other frames")
    end
    assert(Suite.HostBridge.LayoutFrameCompact("suite") == Suite.HostBridge.FactoryFrameCompact(false),
        "the standard layout needs no presets")
    assert(Suite.Presets.Load() == false and Loads() == 1, "a missing presets addon is asked for once per session")
end
print("suite_presets_lod_contract: ok")
