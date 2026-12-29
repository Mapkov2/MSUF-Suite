-- WoW reports motion only to the topmost frame under the pointer. The drawer button, an information text, its secure
-- click overlay and an addon button on the rim end flush with the hover area or reach past it, so the way out can
-- cross neither the map nor the hover catcher: each of them has to end the minimap's mouseover state itself.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local MOUSEOVER = 4
local failures = {}

local function New(client, values)
    local W = H.New(root, client, { clientSecurity = true })
    W.editModeReady = true
    function W.Icon(name)
        local icon = W.Button(name, W.map, 31, 31)
        icon:SetScript("OnEnter", function() end)
        icon:SetScript("OnLeave", function() end)
        return icon
    end
    W.Icon("LibDBIcon10_Alpha")
    W.Icon("LibDBIcon10_Beta")
    values.captured, values.infoClock, values.infoLocation, values.infoLocationClick = true, true, true, true
    H.Enable(W, values)
    W.Advance(1)
    -- frame is the topmost one under the pointer, nil outside. Everything tested here lies in the catcher's rectangle.
    local over
    local function Move(frame)
        local before = over
        over = frame
        if before then before.mouseOver = false end
        W.MM.catcher.mouseOver = frame ~= nil
        if frame then frame.mouseOver = true end
        if before then W.Fire(before, "OnLeave") end
        if frame then W.Fire(frame, "OnEnter") end
    end
    function W.Point(frame)
        Move(frame)
        local overlay = W.MM.infoOverlay
        if frame and overlay and overlay.owner == frame then Move(overlay) end
        W.Advance(1)
    end
    return W
end

local function DrawerToggle(W)
    for _, frame in ipairs(W.MM.host.children) do
        if frame.kind == "Button" and frame.minimapOffsetKey == "drawer" then return frame end
    end
end
local function Text(key)
    return function(W) return W.M.infoEntries[key].button end
end

local CASES = {
    { "drawer button", {}, DrawerToggle },
    { "clock text", {}, Text("Clock") },
    { "zone text under its secure click", {}, Text("Location"), overlay = true },
    { "addon button without the drawer", { collectButtons = false }, function(W) return W.G.LibDBIcon10_Alpha end },
    { "late addon button without the drawer", { collectButtons = false }, function(W)
        local icon = W.Icon("LibDBIcon10_Late")
        W.Event("ADDON_LOADED", "Late")
        W.Advance(1)
        return icon
    end },
}
for _, client in ipairs({ "Mainline", "Forever" }) do
    for _, case in ipairs(CASES) do
        for _, visibility in ipairs({ 1, MOUSEOVER }) do
            local values = { visibility = visibility }
            for key, value in pairs(case[2]) do values[key] = value end
            local W = New(client, values)
            local frame = assert(case[3](W), case[1] .. " is missing")
            local shown = visibility == MOUSEOVER and W.MM.host or W.MM.zoomHolder
            local function check(value, message)
                if not value then
                    failures[#failures + 1] = ("%s, %s, visibility %d: %s"):format(client, case[1], visibility, message)
                end
            end
            check(not shown:IsShown(), "shown before the map was hovered")
            W.Point(visibility == MOUSEOVER and W.MM.catcher or W.map)
            check(shown:IsShown(), "hidden on a hovered map")
            W.Point(frame)
            check((W.MM.infoOverlay ~= nil and W.MM.infoOverlay.owner == frame) == (case.overlay == true), "secure click")
            check(shown:IsShown(), "hid under the pointer")
            W.Point(nil)
            check(not shown:IsShown(), "stayed after the pointer left")
        end
    end
    -- A dedicated collector owns the buttons: the Suite leaves them alone.
    local W = New(client, {})
    W.Suite.MinimapButtonCollector = function() return "Collector" end
    W.MM.ForgetButtonCollector()
    local icon = W.Icon("LibDBIcon10_Collected")
    assert(W.S.Set("minimap", "collectButtons", false))
    W.Event("ADDON_LOADED", "Collected")
    W.Advance(1)
    if icon.hookedScripts.OnEnter then failures[#failures + 1] = client .. ": a button of a collector was hooked" end
end

if #failures > 0 then error("minimap mouseover state:\n" .. table.concat(failures, "\n"), 0) end
print("Leaving the minimap over a button or text on its edge ends the mouseover state on Retail and Forever")
