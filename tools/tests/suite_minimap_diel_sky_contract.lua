local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local function check(value, message) if not value then error(message, 2) end end

local MEDIA = "Interface\\AddOns\\MSUF_Suite_Modules\\Media\\Minimap\\"

-- WoW Forever's day/night ring (Blizzard_Minimap/Camelot/Diel.lua) gets a
-- living sky while the suite map shows it (MSUF_Suite_Minimap/DielSky.lua):
-- sun and moon follow the game clock, the sky follows the time of day and
-- the weather lays its own layer over it. Blizzard's ring is never painted.
do
    local weather, reads = { type = 0, intensity = 0 }, 0
    local W = H.New(root, "Forever", { beforeModules = function(W)
        W.G.C_Weather = { GetCurrentWeather = function()
            reads = reads + 1
            return weather
        end }
    end })
    local clock = { 12, 0 }
    W.G.GetGameTime = function() return clock[1], clock[2] end
    -- The painter is the core's (MSUF_Suite/Core/MinimapSky.lua), shared with the options preview: the
    -- runtime builds, sizes, paints and lays the weather through it.
    local Sky = assert(W.Suite.MinimapSky, "WoW Forever has no sky painter")
    local painted = {}
    for _, name in ipairs({ "Build", "Size", "ReadWeather", "ApplyWeather", "Paint" }) do
        local original = Sky[name]
        Sky[name] = function(first, ...)
            local result = original(first, ...)
            painted[name] = name == "Build" and result or first
            return result
        end
    end
    -- The weather text reads the same API; off, so every read here is the sky's.
    H.Enable(W, { captured = true, shape = 2, infoWeather = false })
    W.Step()
    local S, ring = W.S, W.cluster.DielFrame
    check(#ring.children == 0 and W.Pending(60) == 0, "the sky was built while the ring is off")
    assert(S.Set("minimap", "showDayNight", true)); W.Step()
    local sky = ring.children[1]
    check(sky and sky:IsVisible() and sky.level > ring.level, "the sky is not shown above the ring")
    for _, name in ipairs({ "Build", "Size", "ReadWeather", "ApplyWeather", "Paint" }) do
        check(painted[name] == sky, "the runtime did not call the shared sky painter's " .. name)
    end
    check(#ring.regions == 0, "Blizzard's ring gained or lost textures")
    -- A copy of Blizzard's ring stays on top; every sky layer is clipped round.
    local copies = 0
    for _, region in ipairs(sky.regions) do
        if region.atlas == "UI-HUD-Minimap-Frame-Cycle" then
            copies = copies + 1
            check(region.layer == "OVERLAY", "the ring copy is not above the sky")
        elseif not region.isMask then
            check(region.masks and region.masks[1] == sky.mask, "a sky layer is not clipped by the round mask")
        end
    end
    check(copies == 1, "the ring copy is missing")
    check(sky.mask.texture == MEDIA .. "Circle.tga" and H.Near(sky.mask.width, ring:GetWidth() * .84),
        "the sky disc does not fill the ring opening")

    local function X(texture)
        local _, relative, _, x, y = texture:GetPoint(1)
        check(relative == sky, "a body is not placed on the sky")
        return x, y
    end
    local function Top() return sky.base.gradient[3] end
    -- Noon: the sun stands in the middle, high, under a day sky.
    local x, y = X(sky.sun)
    check(sky.sun.shown and H.Near(x, 0) and y > 0 and not sky.moon.shown, "the noon sun is not centred")
    check(sky.base.gradient[1] == "VERTICAL" and H.Near(Top()[3], .85) and sky.stars.alpha == 0, "noon is not a day sky")
    check(W.Pending(60) == 1, "the clock is not read once a minute")
    -- The same minute repaints nothing.
    local gradient = sky.base.gradient
    W.Advance(60)
    check(sky.base.gradient == gradient and W.Pending(60) == 1, "an unchanged minute repainted the sky")
    -- Midnight: the moon is centred under the stars, the sun has set.
    clock[1], clock[2] = 0, 0
    W.Advance(60)
    x = X(sky.moon)
    check(sky.moon.shown and H.Near(x, 0) and not sky.sun.shown and sky.stars.alpha == 1
        and H.Near(Top()[3], .12), "midnight is not a moonlit night sky")
    -- Dawn: the moon sets on the left while the sun rises on the right.
    clock[1], clock[2] = 5, 30
    W.Advance(60)
    check(sky.sun.shown and X(sky.sun) > 0 and sky.moon.shown and X(sky.moon) < 0, "dawn does not cross the bodies")
    check(sky.stars.alpha > 0 and sky.stars.alpha < 1, "the stars do not fade at dawn")
    -- Dusk: the sun goes down on the left.
    clock[1], clock[2] = 18, 30
    W.Advance(60)
    check(sky.sun.shown and X(sky.sun) < 0, "the dusk sun is not on the left")
    clock[1], clock[2] = 12, 0
    W.Advance(60)

    -- Weather: read on its event and zone transitions, never polled.
    local before = reads
    W.Advance(600)
    check(reads == before, "the sky polled the weather")
    local size = sky.mask.width
    check(not sky.near.shown and not sky.tint.shown, "clear weather shows a weather layer")
    weather = { type = 1, intensity = .5 }
    W.Event("WEATHER_CHANGED")
    check(reads == before + 1 and sky.near.shown and sky.far.shown and sky.tint.shown
        and sky.near.texture == MEDIA .. "SkyRain.tga", "rain does not show")
    check(sky.near.motion.playing and sky.far.motion.playing and not sky.flash.motion.playing,
        "the rain does not fall")
    check(sky.near.move.offsetX == 0 and H.Near(sky.near.move.offsetY, -size), "rain does not fall one period")
    check(sky.far.coords and sky.far.coords[1] == 1 and sky.far.coords[3] == 1, "the far rain is not turned")
    check(H.Near(sky.sun.alpha, .7), "rain does not dim the sun")
    weather = { type = 1, intensity = .9 }
    W.Event("WEATHER_CHANGED")
    check(sky.flash.motion.playing and H.Near(sky.sun.alpha, .3), "heavy rain has no storm")
    weather = { type = 3, intensity = .5 }
    W.Event("ZONE_CHANGED_NEW_AREA")
    check(sky.near.texture == MEDIA .. "SkySand.tga" and H.Near(sky.near.move.offsetX, size)
        and sky.near.move.offsetY == 0 and not sky.flash.motion.playing, "the sandstorm does not drift")
    weather = { type = 4, intensity = .5 }
    W.Event("WEATHER_CHANGED")
    check(sky.near.texture == MEDIA .. "SkyHaze.tga", "other weather is not haze")
    weather = { type = 2, intensity = .5 }
    W.Event("WEATHER_CHANGED")
    check(sky.near.texture == MEDIA .. "SkySnow.tga" and H.Near(sky.near.move.offsetY, -size), "snow does not fall")
    weather = W.secret
    W.Event("WEATHER_CHANGED")
    check(not sky.near.shown and not sky.near.motion.playing, "secret weather was read as weather")

    -- A hidden map stops the clock and the motion; showing it resumes both.
    weather = { type = 1, intensity = .5 }
    W.Event("WEATHER_CHANGED")
    assert(S.Set("minimap", "visibility", 5)); W.Step()
    check(not sky:IsVisible() and not sky.near.motion.playing and W.ContextPending(W.M.context) == 0,
        "the hidden sky still runs")
    local hidden = reads
    W.Event("WEATHER_CHANGED")
    check(reads == hidden, "the hidden sky read the weather")
    clock[1], clock[2] = 0, 0
    assert(S.Set("minimap", "visibility", 1)); W.Step()
    check(sky:IsVisible() and sky.near.motion.playing and sky.moon.shown and W.Pending(60) >= 1,
        "the shown sky did not resume")

    -- Turning the ring off hides the sky and drops its weather events.
    assert(S.Set("minimap", "showDayNight", false)); W.Step()
    check(not sky:IsShown() and not sky.near.motion.playing, "the sky outlived its ring")
    hidden = reads
    W.Event("WEATHER_CHANGED")
    check(reads == hidden, "the sky kept its weather event")
    assert(S.Set("minimap", "showDayNight", true)); W.Step()
    check(sky:IsVisible() and #ring.children == 1, "the sky was not reused")
    -- Disabling the minimap returns Blizzard's own picture.
    assert(S.Set("minimap", "enabled", false))
    check(ring:GetParent() == W.cluster and not sky:IsShown() and #ring.regions == 0,
        "disabling the minimap left the sky over Blizzard's ring")
    print("Minimap day/night sky (clock, weather, visibility, release) passed")
end

-- Retail has no ring: nothing is built and no weather is read for it.
do
    local reads = 0
    local W = H.New(root, "Mainline", { beforeModules = function(W)
        W.G.C_Weather = { GetCurrentWeather = function()
            reads = reads + 1
            return { type = 1, intensity = 1 }
        end }
    end })
    -- The core painter returns on Retail before it defines anything.
    check(W.Suite.MinimapSky == nil, "Retail loaded the day/night sky painter")
    H.Enable(W, { captured = true, showDayNight = true, infoWeather = false })
    W.Step()
    W.Event("WEATHER_CHANGED")
    check(W.cluster.DielFrame == nil and reads == 0 and W.Pending(60) == 0, "Retail built a day/night sky")
    print("Minimap day/night sky stays off on Retail passed")
end
