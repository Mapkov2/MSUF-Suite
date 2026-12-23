-- The map's "Tracking menu" click with the tracking button switched off.
-- Blizzard's menu manager closes a menu on its next update once the button
-- that opened it is not visible (Blizzard_Menu/Menu.lua, GenerateMenuInternal,
-- on every declared client), so the switched off button must stay visible to
-- the client while the player neither sees nor hits it.
local root = assert(arg[1], "suite root required")
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")

local function Fraction(point)
    return point:find("LEFT") and 0 or point:find("RIGHT") and 1 or .5,
        point:find("BOTTOM") and 0 or point:find("TOP") and 1 or .5
end
-- Screen position of one point of a frame, from the anchors the module wrote.
local function At(frame, point)
    local x, y = Fraction(point)
    if frame.name == "UIParent" then return x * frame.width, y * frame.height end
    local own, relative, relativePoint, dx, dy = frame:GetPoint(1)
    local left, bottom = At(relative, relativePoint)
    local scale, ownX, ownY = frame:GetEffectiveScale(), Fraction(own)
    return left + (dx + (x - ownX) * frame:GetWidth()) * scale, bottom + (dy + (y - ownY) * frame:GetHeight()) * scale
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local function check(value, message) return assert(value, flavor .. ": " .. message) end
    -- DropdownButton.lua: a disabled button opens nothing, a second OpenMenu keeps the open menu.
    local function New(values)
        local W = H.New(root, flavor, { clientSecurity = true })
        W.editModeReady = true
        local tracking = W.cluster.Tracking
        local button, menu = tracking.Button, nil
        function button:OpenMenu() if self:IsEnabled() and not menu then menu = { owner = self } end end
        function button:CloseMenu() menu = nil end
        function button:IsMenuOpen() return menu ~= nil end
        function button:RegisterCallback() end
        function button:UnregisterCallback() end
        -- Rendered frames: the module's deferred work, then the menu's OnUpdate.
        function W.Frames()
            for _ = 1, 5 do
                W.Advance(1 / 60)
                if menu and not menu.owner:IsVisible() then menu = nil end
            end
            return menu ~= nil
        end
        values.captured = true
        H.Enable(W, values)
        W.Frames()
        return W, tracking, button
    end
    local function Click(W, mouse)
        W.MapMouseUp(mouse)
        return W.Frames()
    end
    -- The menu hangs with its top right corner on the button's bottom left one
    -- (MinimapTrackingButton.xml): beside the map, at its height.
    local function MenuBesideMap(W, button)
        local x, y = At(button, "BOTTOMLEFT")
        local left, bottom = At(W.MM.host, "BOTTOMLEFT")
        local _, top = At(W.MM.host, "TOPLEFT")
        return x > left - 60 and x < left + 1 and y > bottom and y < top + 1
    end
    -- A frame takes the mouse at alpha 0 too; only no size on screen or a disabled mouse keeps it out.
    local function TakesMouse(frame)
        return frame:IsVisible() and frame:IsMouseEnabled()
            and frame:GetWidth() * frame:GetEffectiveScale() > .1
    end

    -- Control: the shown button.
    local W, tracking, button = New({ showTracking = true })
    local rowWithButton = W.MM.rowCount
    check(button:GetEffectiveAlpha() == 1 and TakesMouse(button), "the shown tracking button cannot be used")
    check(Click(W, "MiddleButton") and MenuBesideMap(W, button), "the shown button's menu did not open beside the map")
    check(not Click(W, "MiddleButton"), "the second click did not close the menu")

    -- Switched off in the menu: the default middle click still opens the menu.
    check(W.S.Set("minimap", "showTracking", false), "the button cannot be switched off")
    W.Frames()
    check(Click(W, "MiddleButton"), "the tracking menu closed at once with the button switched off")
    check(MenuBesideMap(W, button), "the menu does not open beside the map")
    W.cluster.IndicatorFrame.MailFrame:Show()
    check(W.Frames(), "new mail closed the open tracking menu")
    check(not Click(W, "MiddleButton"), "the second click did not close the switched off button's menu")
    W.cluster.IndicatorFrame.MailFrame:Hide()
    W.Frames()
    check(button:GetEffectiveAlpha() == 0, "the switched off button is on screen")
    check(not TakesMouse(button) and not TakesMouse(tracking), "the switched off button takes the mouse")
    check(W.MM.rowCount == rowWithButton - 1, "the switched off button keeps its place in the row")

    W.SetCombat(true)
    check(not Click(W, "MiddleButton"), "the click opened the menu in combat")
    W.SetCombat(false)
    -- WoW Forever's gamepad radial opens the same menu from Blizzard's code (GamepadRadial.lua).
    if flavor == "Forever" then
        W.Blizzard(function() button:OpenMenu() end)
        check(W.Frames(), "the gamepad radial's tracking menu closed at once")
        button:CloseMenu()
    end

    -- Back on: the button stands in its row again, to be seen and used.
    check(W.S.Set("minimap", "showTracking", true), "the button cannot be switched on")
    W.Frames()
    check(button:GetEffectiveAlpha() == 1 and TakesMouse(button) and W.MM.rowCount == rowWithButton,
        "the button did not return to its row")

    -- Off at login, on the right click, then the module off: Blizzard gets its button back.
    local point = { H.New(root, flavor).cluster.Tracking:GetPoint(1) }
    W, tracking, button = New({ showTracking = false, rightClick = 2, middleClick = 1 })
    check(Click(W, "RightButton") and not Click(W, "RightButton"), "the right click does not toggle the tracking menu")
    check(not Click(W, "MiddleButton"), "the middle click opened a menu it is not set to")
    check(W.S.Set("minimap", "enabled", false), "the module cannot be switched off")
    W.Frames()
    local own, relative, relativePoint, x, y = tracking:GetPoint(1)
    check(tracking:GetParent() == W.cluster and tracking:GetScale() == 1 and tracking:GetAlpha() == 1
        and button:GetAlpha() == 1 and TakesMouse(button), "the module kept hold of Blizzard's button")
    check(own == point[1] and relative == W.cluster.BorderTop and relativePoint == point[3]
        and x == point[4] and y == point[5], "Blizzard's button did not return to its place")
end
print("Minimap tracking click: the menu opens and toggles with the button shown or switched off on both clients")
