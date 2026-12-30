local _, NS = ...
-- Shared identities for the runtime painter, settings and preview handles.
local Layout = { Texts = {}, ByID = {}, SINGLE_ROW = 4 }
NS.ExperienceBarLayout = Layout
local function Text(id, region, label, point, relative, x, y, toggle)
    local spec = { id = id, region = region, prefix = region, label = label,
        point = point, relative = relative, x = x, y = y, toggle = toggle }
    Layout.Texts[#Layout.Texts + 1] = spec
    Layout.ByID[id] = spec
end
Text("level", "levelText", "Level text", "LEFT", "LEFT", 6, 0)
Text("xp", "xpText", "Current XP", "LEFT", "LEFT", 50, 0)
Text("percent", "percentText", "Percentage", "RIGHT", "RIGHT", -6, 0)
Text("session", "sessionText", "Session XP", "TOPLEFT", "BOTTOMLEFT", 6, -4, "showSession")
Text("rate", "rateText", "XP per hour", "TOP", "BOTTOM", 0, -4, "showRate")
Text("eta", "etaText", "Time to level", "TOPRIGHT", "BOTTOMRIGHT", -6, -4, "showETA")
Text("levelTime", "levelTimeText", "Time played this level", "TOPRIGHT", "BOTTOMRIGHT", -6, -18, "showLevelTime")

function Layout.BottomPadding(config)
    local xpOnly = (config.track or 1) == 1
    if xpOnly and (config.displayStyle == 2 or config.displayStyle == Layout.SINGLE_ROW) and not (config.showSession or config.showRate
        or config.showETA or config.showLevelTime) then return 0 end
    return config.showLevelTime and 33 or 23
end

-- Fresh profiles only. The thin strips between action rows and beside
-- the minimap carry one value. Exact XP and session details stay on hover.
local palettes = {
    --              earned    rested    track     edge      text
    default     = { "367693", "30435e", "0e1821", "304654", "f5faff" },
    blizzard    = { "8b4ddb", "2c5076", "181423", "967446", "fff5dc" },
    preMidnight = { "746294", "343641", "101114", "38353f", "f6f5fa" },
    modernDark  = { "217b75", "293f4b", "0b1114", "253a3a", "f0faf9" },
    wayfarer    = { "916635", "344741", "151713", "7c6440", "fff2d6" },
    nexus       = { "1770bd", "29554e", "17131e", "203651", "f4faff" },
    centered    = { "366fa7", "2e455e", "0b121b", "2c435f", "f2f8ff" },
    deck        = { "a9591b", "493950", "1a1516", "6e4629", "fff6e8" },
    glow        = { "954cbf", "2d5264", "151322", "513666", "f9f5ff" },
    sha         = { "11b48b", "356655", "080a09", "1a211e", "ffffff" },
    yulu        = { "bb882e", "544b39", "080809", "141415", "ffdb6d" },
    cinematic   = { "956434", "493d32", "1a1613", "56432c", "fff1d2" },
}

function Layout.Style(c, layout)
    local colors = palettes[layout or "default"]
    if not c or not colors then return end
    c.look, c.barTexture, c.borderSize = 4, "MSUF Lucent", 1
    c.customFill, c.customRested, c.customPanel, c.customBorder, c.customText = unpack(colors)
    c.separateTextColor, c.showRested, c.showSegments = true, true, false
    c.showSession, c.showRate, c.showETA, c.showLevelTime = false, false, false, false
    c.levelTextFormat, c.xpTextFormat, c.xpTextNumbers, c.percentTextFormat = 2, 2, 2, 3
    c.showOnGain = layout == "cinematic" or layout == "yulu" or layout == "sha"
    local quiet = c.showOnGain or layout == "glow" or layout == "centered"
    local wayfarer = layout == "wayfarer"
    c.displayStyle = (quiet or wayfarer) and 2 or Layout.SINGLE_ROW
    c.levelTextVisibility = (quiet or wayfarer) and 3 or 1
    c.percentTextVisibility = wayfarer and 3 or 1
    c.xpTextVisibility = wayfarer and 2 or (quiet or layout == "deck") and 3 or 1
    if quiet then c.percentTextFormat = 2 end
    local size = (wayfarer or layout == "centered") and 9 or layout == "deck" and 12 or 11
    c.levelTextSize, c.xpTextSize, c.percentTextSize = size, size, size
    if layout == "modernDark" then c.height = 18 end
end

-- Keep light shared accents (including a white class color) legible
-- behind the labels. A custom palette retains its exact color choices.
function Layout.Opacity(index, color, alpha, limit)
    if index == 4 then return alpha end
    local r, g, b = NS.Suite.RGB(color)
    return math.min(alpha, limit / math.max(.01, .213 * r + .715 * g + .072 * b))
end

-- Unprotected visual container under view.host: stays hidden while showOnGain
-- or cover keeps alpha at 0 so C++ skips all dividers, fills and FontStrings
-- while view.host stays in the layout for hover, mover and reputation anchors.
function Layout.CreateVisual(host)
    local visual = NS.Suite.CreateFrame("Frame", nil, host)
    visual:SetAllPoints(host)
    visual:EnableMouse(false)
    host.suiteVisual = visual
    return visual
end

local function HideVisual(host)
    local visual = host and host.suiteVisual
    if visual and host:GetAlpha() <= 0 then visual:Hide() end
end

-- Leave the host in the layout for reputation anchors and flight replacement.
-- A hidden bar is click-through. Timers belong to the live module only.
local function SetInput(view, enabled)
    view.inputSuspended = not enabled
    view.host:EnableMouse(enabled)
    if view.routeButton then view.routeButton:EnableMouse(enabled) end
end

local function Expire(view)
    if not view.gainOnly or view.hovered or view.covered then return end
    SetInput(view, false)
    NS.HUDVisibility.Fade(view.host, 0, view.config.fadeOut, HideVisual)
end

function Layout.Reveal(view)
    if view.covered or not view.hostVisible then return end
    local c = view.config
    if view.visual then view.visual:Show() end
    NS.HUDVisibility.Fade(view.host, 1, c.fadeIn)
    if view.inputSuspended then SetInput(view, true) end
    view.context:After(c.displaySeconds, Expire)
end

function Layout.ResetVisibility(view, gainOnly)
    if view.gainOnly then view.context:Cancel(Expire) end
    view.gainOnly = gainOnly
    local visible = not view.covered and not gainOnly
    if visible and view.visual then view.visual:Show() end
    NS.HUDVisibility.Fade(view.host, visible and 1 or 0, nil, not visible and HideVisual or nil)
    SetInput(view, visible)
end

function Layout.Activity(view, eligible, gained)
    local gainOnly = view.config.showOnGain and eligible and not NS.Suite.editMode
    if view.gainOnly ~= gainOnly then Layout.ResetVisibility(view, gainOnly) end
    if gainOnly and gained then Layout.Reveal(view) end
end

-- Animate the two adjoining fills from opposite edges. The outer rested
-- endpoint, labels and tooltip already show the new values. No frame script
-- or timer runs while the bar is idle.
local function Sweep(region, origin, from)
    local group = region.suiteXPGain
    if not group then
        group = region:CreateAnimationGroup()
        local stretch = group:CreateAnimation("Scale")
        stretch:SetOrigin(origin, 0, 0)
        stretch:SetScaleTo(1, 1)
        stretch:SetDuration(.18)
        stretch:SetSmoothing("OUT")
        group.stretch, region.suiteXPGain = stretch, group
    end
    group.stretch:SetScaleFrom(from, 1)
    group:Play()
end

function Layout.StopGain(view)
    view.lastFraction = nil
    if view.fill.suiteXPGain then view.fill.suiteXPGain:Stop() end
    if view.rested.suiteXPGain then view.rested.suiteXPGain:Stop() end
end

function Layout.Gain(view, level, maximum, fraction, rested, gained)
    if view.lastFraction == fraction and view.lastLevel == level and view.lastMaximum == maximum then return end
    local old = view.lastLevel == level and view.lastMaximum == maximum and view.lastFraction
    Layout.StopGain(view)
    view.lastFraction, view.lastLevel, view.lastMaximum = fraction, level, maximum
    if not gained or not old or (fraction - old) * view.config.width < view.pixel then return end
    if NS.HostBridge.MenuReducedMotion() then return end
    Sweep(view.fill, "LEFT", math.max(.001, old / fraction))
    if rested * view.config.width >= view.pixel then Sweep(view.rested, "RIGHT", 1 + (fraction - old) / rested) end
end

Layout.Points = {
    TOPLEFT = { 0, 1 }, TOP = { .5, 1 }, TOPRIGHT = { 1, 1 },
    LEFT = { 0, .5 }, CENTER = { .5, .5 }, RIGHT = { 1, .5 },
    BOTTOMLEFT = { 0, 0 }, BOTTOM = { .5, 0 }, BOTTOMRIGHT = { 1, 0 },
}
