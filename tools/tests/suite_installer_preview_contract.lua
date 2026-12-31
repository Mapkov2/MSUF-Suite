-- Owned overview only: no installation, saved settings or optional addon loads.
local root = assert(arg[1], "repository root required")
local H = assert(loadfile(root .. "/tools/tests/suite_installer_harness.lua"))()
local Suite = H.Setup({ root = root, uiWidth = 800, uiHeight = 600 })
local Preview, Model = assert(Suite.InstallerPreview), assert(Suite.InstallerPreviewModel)
local function Equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for key, value in pairs(a) do if not Equal(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
local function Copy(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = Copy(item) end
    return copy
end
local saved, rootDB = Copy(MSUF_DB), Copy(Suite.RootDB)
local frames = { player = { width = 275, height = 40, offsetX = -326, offsetY = -180 },
    bars = { classPowerWidthMode = "player", classPowerOffsetX = 0, classPowerOffsetY = -41, classPowerHeight = 4 } }
local modules = { actionbars = { enabled = true, bar3Point = 7, bar3X = 2480, bar3Y = 236,
    bar3Buttons = 12, bar3Rows = 12, bar3Size = 40, bar3Spacing = 2,
    bar5Point = 7, bar5X = 2520, bar5Y = 233, bar5Buttons = 12, bar5Rows = 12,
    bar5Size = 40, bar5Spacing = 2, bar5Visibility = Suite.ActionBarEnum.VISIBILITY.NEVER },
    dataTexts = { enabled = true, bar1Enabled = true, bar1Point = 8, bar1X = 1020, bar1Y = 170,
        bar1Width = 521, bar1Height = 26 },
    cooldownManager = { enabled = true, ess_x = -14, ess_y = -218, ess_size = 40, ess_spacing = 0 },
    damageMeter = { enabled = true, bgColor = "101010", borderColor = "333333", barColor = "e6ecf2" } }
local profile, original = { suite = { modules = modules } }, Copy(modules)
local function ByKey(scene, key)
    for _, item in ipairs(scene) do if item.key == key then return item end end
end
-- A screen-anchored row stays at the upper right even with a bottom-left map.
do
    local map = { enabled = true, point = 7, size = 160, x = 12, y = 16 }
    local a = { enabled = true, anchorToScreen = true, x = -12, y = -8, debuffX = -6, debuffOffset = 72,
        spacing = 4, perRow = 5, iconWidth = 28, iconHeight = 24, debuffIconWidth = 32, debuffIconHeight = 24 }
    local source = { suite = { modules = { minimap = map, playerAuras = a } } }
    local function CheckRows(x, y)
        local preview = Model.Build(source, frames, "forever", nil, { width = 1280, height = 720 })
        local buffs, debuffs = assert(preview.playerAuras), assert(preview.playerDebuffs)
        assert(buffs.x + buffs.width == x - 27 and buffs.y == y + 8, "buff preview followed the wrong anchor")
        assert(debuffs.x + debuffs.width == x - 18 and debuffs.y == y + 80, "debuff preview lost its offsets")
    end
    CheckRows(1280, 0)
    map.enabled = false
    CheckRows(1280, 0)
    -- Only the fallback for an absent map clamps to the sample viewport.
    a.x, a.y = 50, 8
    for _, enabled in ipairs({ true, false }) do
        map.enabled = enabled
        local preview = Model.Build(source, frames, "forever", nil, { width = 1280, height = 720 })
        local buffs, debuffs = assert(preview.playerAuras), assert(preview.playerDebuffs)
        assert(buffs.x + buffs.width == 1315 and buffs.y == -8, "map visibility changed screen-relative buffs")
        assert(debuffs.x + debuffs.width == 1324 and debuffs.y == 64, "map visibility changed screen-relative debuffs")
    end
    a.anchorToScreen, a.x, a.y = false, 500, 48
    local fallback = Model.Build(source, frames, "forever", nil, { width = 1280, height = 720 }).playerAuras
    assert(fallback.x + fallback.width == 1280 and fallback.y == 0, "missing minimap fallback left the viewport")
    a.x, a.y = -12, -8
    map.enabled, map.point, map.x, map.y = true, 3, -20, -32
    CheckRows(1100, 32)
    a.anchorToScreen = nil
    CheckRows(1100, 32)
end
-- A saved profile stands as it does live: a surface's scale moves its offsets too (S.PlaceHost, the docked tracker's host).
do
    local xp = { enabled = true, point = 7, x = 100, y = 200, width = 400, height = 20 }
    local res = { enabled = true, point = 7, x = 30, y = 40, width = 200, height = 50, anchorTarget = 1 }
    local map = { enabled = true, point = 3, size = 200, x = 0, y = 0 }
    local quests = { enabled = true, width = 300, height = 500, dockBelowMinimap = true, minimapDockGap = 10 }
    local source = { suite = { modules = { xpBar = xp, battleRes = res, minimap = map, objectives = quests } } }
    for _, percent in ipairs({ 100, 150, 80 }) do
        local scale = percent / 100
        xp.scale, res.scale, quests.scale = percent, percent, percent
        local preview = Model.Build(source, nil, nil, nil, { width = 1280, height = 1000, keepFrames = true })
        for key, c in pairs({ experience = xp, battleRes = res }) do
            local rect = assert(ByKey(preview, key), key)
            assert(rect.width == c.width * scale and rect.height == c.height * scale and rect.x == c.x * scale
                and math.abs(rect.y - (1000 - (c.y + c.height) * scale)) < .01, key .. " stands elsewhere than live at " .. percent)
        end
        local docked = assert(ByKey(preview, "quests"))
        assert(docked.width == 300 * scale and docked.height == 500 * scale and docked.x + docked.width == 1280
            and docked.y == 200 + 10 * scale, "the docked quest tracker ignores its scale at " .. percent)
    end
    source.suite.modules.chat, res.anchorTarget = { enabled = true, lockWindowPosition = true, lockWindowSize = true }, 2
    res.scale = 100
    local plain = Model.Build(source, nil, nil, nil, { width = 1280, height = 1000, keepFrames = true }).battleRes
    res.scale = 150
    local large = Model.Build(source, nil, nil, nil, { width = 1280, height = 1000, keepFrames = true }).battleRes
    assert(large.x == plain.x and large.width == 300 and large.y + large.height == plain.y + plain.height,
        "the card above the chat ignores its scale")
end
Suite.Client.isForever = true
local scene = Model.Build(profile, frames, "classic")
local player, resource = assert(ByKey(scene, "player")), assert(ByKey(scene, "resource"))
assert(player.x == 816.5 and player.y == 880, "factory player does not use CENTER offsets")
assert(resource.x == 816.5 and resource.y == 923 and resource.width == 275,
    "resource offsets did not resolve relative to the player TOPLEFT")
assert(ByKey(scene, "bar5") == nil, "a permanently hidden action bar appears in the overview")
local right = assert(ByKey(scene, "bar3"))
assert(right.x == 2480 and right.width == 40 and right.height == 502,
    "Modern installer edge conversion changed its action bar geometry")
assert(ByKey(scene, "data1").x == 2039, "Modern data text did not stay on the right edge")
assert(ByKey(scene, "cooldowns").y == 938, "sample Essential row ignores its staged screen offset")
assert(Equal(modules, original), "preview edge anchoring edited the cached factory")
Suite.Client.isForever = false
local modern = Model.Build(profile, frames, "classic")
assert(modern.resource.x == 816.5 and modern.resource.y == 923 and not modern.playerPower,
    "Modern inherited the Retail-Forever resource stack")
local retail = Model.Build(profile, frames, "forever")
local stacked, essential = assert(ByKey(retail, "resource")), assert(ByKey(retail, "cooldowns"))
assert(stacked.x == essential.x and stacked.width == essential.width and stacked.y == essential.y - 18,
    "Retail installer resource-stack follow-up is absent from the sample")
local power = assert(ByKey(retail, "playerPower"))
assert(power.y + power.height == essential.y - 4, "detached sample power loses the Essential gap")
assert(frames.bars.classPowerWidthMode == "player" and frames.bars.classPowerOffsetY == -41,
    "sample stack altered the cached frame factory")
local disabled = Model.Build(profile, frames, "classic", { actionbars = false, dataTexts = false })
assert(not ByKey(disabled, "bar1") and not ByKey(disabled, "data1"), "module choices do not reach the preview")
assert(Equal(modules, original), "preview choices changed cached module enable states")
-- Modern Raid UI retains the player and power anchors as the viewport
-- changes. The seventh icon wraps instead of hiding an active trinket.
do
    local cd = { enabled = true, raidEssentials = true, ess_on = true, ess_size = 31, ess_spacing = 1, ess_perRow = 9,
        ess_y = -152, uti_on = true, uti_perRow = 12, uti_maxIcons = 0, uti_size = 23, uti_gap = 4,
        def_on = true, def_size = 24, def_align = 3, def_side = 2, ext_on = true, ext_size = 25, ext_align = 2, ext_side = 1,
        buf_on = true, buf_side = 2, buf_perRow = 11, buf_size = 24, buf_gap = 34 }
    local source = { suite = { modules = { cooldownManager = cd } } }
    local sample = { player = { anchorFrameName = "EssentialCooldownViewer", width = 209, height = 33,
        detachedPowerBarHeight = 6, detachedPowerBarOffsetY = -1 },
        bars = { classPowerWidthMode = "cooldown", classPowerOffsetY = -7, classPowerHeight = 6 } }
    for _, view in ipairs({ { 1024, 720 }, { 1280, 800 }, { 1920, 1080 }, { 3440, 1440 } }) do
        local scene, _, fitted = Model.Build(source, sample, "preMidnight", nil, { width = view[1], height = view[2] })
        local row, player, essential = fitted.cooldownManager, scene.player, scene.cooldowns
        assert(row.buf_perRow == 6 and scene.utilityCooldowns.count == 6 and row.uti_maxIcons == 0)
        local buffs = assert(scene.trackedBuffs, "the preview omits the combat buff row")
        assert(buffs.count == 6 and buffs.module == "cooldownManager" and buffs.y + buffs.height <= scene.resource.y)
        assert(buffs.x + buffs.width / 2 == essential.x + essential.width / 2)
        assert(row.ext_perRow == 6 and row.def_perRow == 6 and row.ext_size + 1 + row.ext_laterSize <= 42)
        assert(essential.width == 287 and scene.resource.width == essential.width and scene.playerPower.x == essential.x)
        assert(scene.defensiveCooldowns.y + scene.defensiveCooldowns.height <= player.y)
        assert(scene.externalCooldowns.x == player.x and scene.externalCooldowns.y >= player.y + player.height)
        assert(scene.utilityCooldowns.y + row.uti_size + 1 + row.uti_laterSize + 18 + 130 <= view[2])
    end
    cd.uti_on = false
    local withoutUtility = Model.Build(source, sample, "preMidnight", nil, { width = 1280, height = 720 })
    assert(withoutUtility.trackedBuffs and not withoutUtility.utilityCooldowns, "buffs depend on Utility")
    assert(cd.buf_perRow == 11 and cd.uti_perRow == 12, "one preview changed the next layout")
end
local A = Suite.InstallerAppearance
local step = {}
local function PreviewWindow(readProfile, readFrames)
    local window = H.Widget("Frame")
    window:SetSize(A.WIDTH, A.HEIGHT)
    window.moduleRows = {}
    Preview.Build(window, function() return readProfile(), nil, step end, function() return step end, readFrames)
    return window
end
-- The preset is read over the next frames; the installer then paints its page again.
local function Show(window, layout)
    Suite.Installer.Refresh = function() Preview.Show(window, true, layout) end
    Preview.Show(window, true, layout)
    H.RunTimers()
end
local reads = 0
local window = PreviewWindow(function()
    reads = reads + 1
    return profile
end, function() return frames end)
local panel = window.layoutPreview
assert(not panel:IsShown(), "overview is visible outside the profile step")
step.layoutStep = true
Preview.Show(window, true, "classic")
assert(panel:IsShown() and panel.still:IsShown() and reads == 0 and not panel.layoutScene,
    "a preset seen for the first time is read while its page is painted")
Show(window, "classic")
assert(not panel.still:IsShown() and panel.layoutScene.layout == "classic", "the scene did not replace the preset's picture")
A.Fit(window)
assert(window:GetWidth() == A.WIDTH and window:GetScale() < 1 and A.WIDTH * window:GetScale() <= 768
    and A.HEIGHT * window:GetScale() <= 568, "expanded installer escapes a small viewport")
local galleryWidth, builds, Build = panel:GetWidth(), 0, Model.Build
Model.Build = function(...)
    builds = builds + 1
    return Build(...)
end
Preview.Show(window, true, "classic")
assert(builds == 0, "painting a page again redrew an unchanged scene")
step.layoutStep = false
Show(window, "classic")
assert(builds == 1 and panel:GetWidth() == A.STAGE_WIDTH - 1 and galleryWidth < panel:GetWidth(),
    "the scene did not grow for the later steps")
Model.Build = Build
Show(window, "forever")
local regions = #panel.regions
-- Reused row textures must regain full opacity when they become icons.
local compactModules = { damageMeter = modules.damageMeter }
local compactProfile = { suite = { modules = compactModules } }
local current = compactProfile
local pooledWindow = PreviewWindow(function() return current end, function() return nil end)
Show(pooledWindow, "forever")
local pooled = pooledWindow.layoutPreview.regions[1]
assert(pooled.details[1]:GetAlpha() == .8, "sample meter does not use muted rows")
current = { suite = { modules = { actionbars = modules.actionbars } } }
Show(pooledWindow, "forever")
assert(pooledWindow.layoutPreview.regions[1] == pooled and pooled.details[1]:GetAlpha() == 1,
    "pooled icons retained the meter's muted alpha")
Show(window, "classic")
Show(window, "forever")
assert(#panel.regions == regions, "refresh allocated another set of overview widgets")
Preview.Show(window, false, "classic")
assert(window:GetWidth() == A.WIDTH and not panel:IsShown() and not panel.layoutScene,
    "leaving the preview kept its scene or resized the window")
-- Host bridges cache successes, retry unavailable exports, and choose the
-- same host factory as ApplyClassic/ApplyForever on both supported clients.
local bridge, decode = Suite.HostBridge, MSUF_TryDecodeCompactString
MSUF_TryDecodeCompactString = nil
assert(bridge.FactoryFramePreview("classic") == nil, "missing host codec did not fail closed")
local decodes, last = 0
MSUF_TryDecodeCompactString = function(compact)
    decodes, last = decodes + 1, compact
    return { payload = frames }
end
MSUF_NS.MSUF_FACTORY_DEFAULT_PROFILE_COMPACT = "MSUF3:new-host"
assert(bridge.FactoryFramePreview("classic") == frames and last == "MSUF3:new-host", "host factory was ignored")
assert(bridge.FactoryFramePreview("classic") == frames and decodes == 1, "frame factory was decoded every refresh")
bridge.ReleaseFramePreviews()
assert(bridge.FactoryFramePreview("classic") == frames and decodes == 2, "closed preview kept the decoded frame factory")
Suite.Client.isForever = true
MSUF_NS.MSUF_FOREVER_FACTORY_DEFAULT_PROFILE_COMPACT = "MSUF3:forever-host"
assert(bridge.FactoryFramePreview("forever") == frames and last == "MSUF3:forever-host", "Forever host factory was ignored")
MSUF_TryDecodeCompactString = decode
assert(Equal(MSUF_DB, saved) and Equal(Suite.RootDB, rootDB) and #H.appliedScales == 0,
    "overview changed saved settings or applied a global UI scale")
assert(next(H.loaded) == nil and #H.reported == 0, "overview loaded an optional addon or raised a client error")
print("installer overview: resource anchors, hidden bars, module choices, viewport, cache and read-only state passed")
