-- Resizing (corner grip) and moving (header) a meter window with a held mouse
-- button, on Retail and WoW Forever. The client takes the mouse capture from a
-- frame that hides (Blizzard's ScrollUtil.lua hands a drag to a delegate that
-- stays visible for that reason): no OnMouseUp and no OnDragStop follows, while
-- StartSizing/StartMoving run on until StopMovingOrSizing. A gesture must
-- therefore end when its grip or header hides, without saving in combat.
local root = assert(arg[1], "repository root required")
local realLoad, clean = loadfile, {}
for key in pairs(_G) do clean[key] = true end

local function Boot(fixture)
    for key in pairs(_G) do if not clean[key] then _G[key] = nil end end
    local private
    loadfile = function(path)
        local chunk = assert(realLoad(path))
        return function(addon, namespace)
            if path:find("MSUF_Suite_DamageMeter/Data.lua", 1, true) then private = namespace end
            return chunk(addon, namespace)
        end
    end
    assert(realLoad(root .. "/tools/tests/" .. fixture))()
    loadfile = realLoad
    return assert(private, "the fixture did not load the meter")
end

-- The mouse, the client's own moving/sizing and combat, on top of a fixture.
local function Client(private)
    local D, S, M = private.DamageMeter, private.Suite, private.DamageMeter.M
    local w = { D = D, S = S, M = M, stops = 0, over = false }
    local Region = getmetatable(UIParent).__index
    local fighting, locked, held, visible = false, false, nil, {}
    -- More players than any window here has rows for: every row that fits is painted.
    local session = { combatSources = {}, maxAmount = 2000, totalAmount = 21000 }
    for i = 1, 20 do
        session.combatSources[i] = { name = "Player" .. i, classFilename = "MAGE", specIconID = 0, sourceGUID = "Player-" .. i,
            totalAmount = 2100 - i * 100, amountPerSecond = 21 - i, isLocalPlayer = i == 1, deathRecapID = 0, deathTimeSeconds = 0 }
    end
    C_DamageMeter.GetCombatSessionFromType = function() return session end
    InCombatLockdown = function() return locked end
    UnitAffectingCombat = function(unit) return unit == "player" and fighting end

    -- Children first, like the client; only what the gestures listen to.
    local function Tracked()
        local win = D.windows[1]
        return { M.visibilityProbe, win.grip, win.header }
    end
    local function Sweep()
        for _, region in ipairs(Tracked()) do
            local now = region:IsVisible()
            local before = visible[region]
            visible[region] = now
            if before and not now then
                if held == region then held = nil end
                if region.scripts.OnHide then region.scripts.OnHide(region) end
            elseif before == false and now and region.scripts.OnShow then
                region.scripts.OnShow(region)
            end
        end
    end
    function Region:SetShown(shown)
        shown = shown and true or false
        if shown == self.shown then return end
        self.shown = shown
        if D.windows[1] and self.kind ~= "Texture" and self.kind ~= "FontString" then Sweep() end
    end
    function Region:Show() self:SetShown(true) end
    function Region:Hide() self:SetShown(false) end
    function Region:IsMouseOver() return w.over end
    function Region:StartMoving() self.gesture = "move" end
    function Region:StartSizing(point) self.gesture = point end
    function Region:StopMovingOrSizing()
        self.gesture = nil
        w.stops = w.stops + 1
    end
    -- A placed window hangs from UIParent's bottom right corner; a moved one keeps its own place.
    function Region:ClearAllPoints() self.points, self.moved = {}, nil end
    function Region:GetRight()
        if self == UIParent then return self.width end
        return self.moved and self.moved.right or UIParent.width + self.points[1][4]
    end
    function Region:GetBottom()
        if self == UIParent then return 0 end
        return self.moved and self.moved.bottom or self.points[1][5]
    end

    -- The pointer travels: the client drags whatever is moving or sizing along.
    function w.Travel(dx, dy)
        local win = D.windows[1]
        local frame = win.frame
        if not frame.gesture then return end
        if frame.gesture == "move" then
            frame.moved = { right = frame:GetRight() + dx, bottom = frame:GetBottom() - dy }
        else
            frame.width, frame.height = frame.width + dx, frame.height + dy
            frame.scripts.OnSizeChanged(frame, frame.width, frame.height)
        end
    end
    function w.Hover(on)
        w.over = on
        local frame = D.windows[1].frame
        frame.scripts[on and "OnEnter" or "OnLeave"](frame)
    end
    function w.Grab(region)
        assert(region:IsVisible(), "the player cannot press a hidden region")
        held = region
        if region == D.windows[1].grip then region.scripts.OnMouseDown(region, "LeftButton")
        else region.scripts.OnDragStart(region, "LeftButton") end
        assert(D.windows[1].frame.gesture, "the gesture did not start")
    end
    -- Only the frame that still holds the mouse hears the release.
    function w.Release()
        local region = held
        held = nil
        if not region then return false end
        region.scripts[region == D.windows[1].grip and "OnMouseUp" or "OnDragStop"](region, "LeftButton")
        return true
    end
    function w.Event(name, ...)
        local holder = M.context.directFrame
        if not (holder and holder.events[name]) then holder = M.context.frame end
        assert(holder.events[name], "event not registered: " .. name)
        holder.scripts.OnEvent(holder, name, ...)
    end
    -- PLAYER_REGEN_DISABLED comes before the lockdown, PLAYER_REGEN_ENABLED after it.
    function w.Pull()
        fighting = true
        w.Event("PLAYER_REGEN_DISABLED")
        locked = true
    end
    function w.EndPull()
        fighting, locked = false, false
        w.Event("PLAYER_REGEN_ENABLED")
    end
    function w.Start(values)
        assert(not fighting)
        assert(S.Reset("damageMeter"))
        local settings = { enabled = true, windowCount = 1, visibility = D.VISIBILITY.ALWAYS, w1Type = 1, w1Session = 1,
            w1Width = 300, w1Height = 170, w1X = -400, w1Y = 200, barHeight = 18, barSpacing = 1 }
        for key, value in pairs(values or {}) do settings[key] = value end
        assert(S.SetMany("damageMeter", settings))
        w.stops, w.win = 0, D.windows[1]
        w.Hover(false)
        w.Hover(true)
        for _, region in ipairs(Tracked()) do visible[region] = region:IsVisible() end
        assert(w.win.shown and w.win.grip:IsVisible() and w.win.header:IsVisible(), "the hovered window offers its corner")
        return w.win, M.config
    end
    return w
end

local function Contract(client, fixture)
    local w = Client(Boot(fixture))
    local D, S, M = w.D, w.S, w.M
    local function Check(value, text) return assert(value, client .. ": " .. text) end
    local win, c

    local function Placed(text)
        local frame, point = win.frame, win.frame.points[1]
        Check(math.abs(frame.width - c.w1Width) < 1 and math.abs(frame.height - D.WindowHeight(win)) < 1,
            text .. ": the window has not its saved size, but " .. frame.width .. " x " .. frame.height)
        Check(point and point[1] == "BOTTOMRIGHT" and point[2] == UIParent and math.abs(point[4] - c.w1X) < 1
            and math.abs(point[5] - c.w1Y) < 1 and not frame.moved, text .. ": the window is not at its saved place")
    end
    local function Painted(text)
        if D.paintJob.pending then D.paintJob.tick() end
        local shown = 0
        for _, row in pairs(win.rows) do if row.shown then shown = shown + 1 end end
        Check(shown == win.capacity, text .. ": " .. shown .. " rows painted, " .. win.capacity .. " fit")
    end
    -- The gesture is over: nothing follows the pointer, and a release that still arrives does nothing more.
    local function Ended(text, rows)
        Check(not win.frame.gesture and w.stops == 1, text .. ": the window still follows the cursor, stops " .. w.stops)
        Check(not win.sizing and not win.moving, text .. ": the window still counts as held")
        Check(not w.Release(), text .. ": a hidden frame kept the mouse")
        win.grip.scripts.OnMouseUp(win.grip, "LeftButton")
        win.header.scripts.OnDragStop(win.header, "LeftButton")
        Check(w.stops == 1 and c.w1Width == 300 and c.w1Height == 170 and c.w1X == -400 and c.w1Y == 200,
            text .. ": the cancelled gesture was saved or ended twice")
        w.Travel(90, 90)
        Placed(text)
        Check(win.capacity == rows, text .. ": " .. win.capacity .. " rows fit instead of " .. rows)
    end

    -- Out of combat a release saves the new size and place.
    win, c = w.Start()
    local rows = win.capacity
    w.Grab(win.grip)
    w.Travel(40, 57)
    Check(win.capacity == rows + 3, "a live resize did not follow the height")
    Check(w.Release() and w.stops == 1 and not win.sizing, "the release did not end the resize")
    Check(c.w1Width == 340 and c.w1Height == 227 and win.capacity == rows + 3, "the resize was not saved")
    Placed("release")
    win, c = w.Start()
    w.Grab(win.header)
    w.Travel(-30, 20)
    Check(w.Release() and w.stops == 1 and c.w1X == -430 and c.w1Y == 180, "the move was not saved")
    Placed("move")

    -- The pull hides the pressed grip.
    win, c = w.Start()
    w.Grab(win.grip)
    w.Travel(40, 76)
    Check(win.capacity == rows + 4, "the drag did not add rows")
    Painted("live resize")
    w.Pull()
    Check(not win.grip:IsVisible() and win.shown, "the grip must hide in combat, the window stays")
    Ended("combat start", rows)
    Painted("combat start")
    w.EndPull()
    Check(w.stops == 1, "the end of combat ended the resize again")
    w.Hover(true)
    w.Grab(win.grip)
    w.Travel(10, 19)
    Check(w.Release() and c.w1Width == 310 and c.w1Height == 189, "the window cannot be resized after the fight")

    -- A fixed row count in raids stays fixed.
    IsInRaid = function() return true end
    win, c = w.Start({ w1RaidRows = 5 })
    Check(win.capacity == 5, "the raid row count was not used")
    w.Grab(win.grip)
    w.Travel(0, 57)
    Check(win.capacity == 8, "a live resize did not follow the height in a raid")
    w.Pull()
    Ended("combat start in a raid", 5)
    Painted("combat start in a raid")
    w.EndPull()
    IsInRaid = function() return false end

    -- The window itself hides: the view hotkey, Alt+Z, the module's switch and a window for out of combat.
    win, c = w.Start()
    w.Grab(win.grip)
    w.Travel(40, 76)
    S.ToggleDamageMeterViews()
    Check(not win.shown, "the hotkey did not hide the window")
    Ended("view hotkey", rows)
    S.ToggleDamageMeterViews()
    Placed("view hotkey, shown again")
    Painted("view hotkey, shown again")

    win, c = w.Start()
    w.Grab(win.grip)
    w.Travel(40, 76)
    UIParent:Hide()
    Ended("Alt+Z", rows)
    UIParent:Show()
    Placed("Alt+Z, shown again")
    Painted("Alt+Z, shown again")

    win, c = w.Start()
    w.Grab(win.header)
    w.Travel(-30, 20)
    S.ToggleDamageMeterViews()
    Ended("view hotkey during a move", rows)
    S.ToggleDamageMeterViews()

    win, c = w.Start({ visibility = D.VISIBILITY.OUT_OF_COMBAT })
    w.Grab(win.header)
    w.Travel(-30, 20)
    w.Pull()
    Check(not win.shown, "a window for out of combat stayed")
    Ended("combat start during a move", rows)
    w.EndPull()
    Check(win.shown, "the window did not return after the fight")
    Placed("after the fight")
    Painted("after the fight")

    win, c = w.Start()
    w.Grab(win.grip)
    w.Travel(40, 76)
    Check(S.Set("damageMeter", "enabled", false) and not M.active, "the meter did not turn off")
    Ended("module off", rows)

    -- The header stays in combat, so a move that began before the pull ends with the release, unsaved.
    win, c = w.Start()
    w.Grab(win.header)
    w.Travel(-30, 20)
    w.Pull()
    Check(win.moving and win.frame.gesture == "move" and w.stops == 0, "the hidden grip ended a move of the header")
    Check(w.Release() and w.stops == 1 and c.w1X == -400, "the move into combat was saved")
    Placed("move into combat")
    w.EndPull()

    -- At the size limits the pointer runs ahead of the corner. The pressed grip stays and the release counts.
    win, c = w.Start()
    w.Grab(win.grip)
    w.Travel(40, 57)
    w.over = false
    win.grip.scripts.OnLeave(win.grip)
    Check(win.grip:IsVisible() and win.sizing and w.stops == 0, "leaving the window ended a held resize")
    Check(w.Release() and c.w1Width == 340 and c.w1Height == 227, "the resize was lost outside the window")
    Check(not win.hover and not win.grip:IsVisible(), "the corner stayed after a release outside the window")
end

Contract("Retail", "suite_damage_meter_contract.lua")
Contract("WoW Forever", "suite_damage_meter_threat_contract.lua")
print("suite_damage_meter_resize_contract: OK (a hidden grip or header ends its gesture, saved size, rows and place return)")
