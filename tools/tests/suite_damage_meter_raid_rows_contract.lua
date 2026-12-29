-- How many rows a meter window shows (Rows in raids, or what fits its height) at screen sizes and UI scales where
-- one UI unit is no whole pixel, on Retail and WoW Forever. The window's edges sit on whole pixels, so its height
-- can lack a part of the last one. SetSize and ClearAllPoints only invalidate the client's rect: OnSizeChanged comes
-- with the next measuring call or layout pass (Blizzard's ScrollBox.lua FullUpdateInternal, ScrollBar.lua OnLoad),
-- after the placement is over. The same counts must hold if a client reports inside SetSize.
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

-- The client keeps a rect as 32-bit floats in screen units.
local function Float(value)
    local mantissa, exponent = math.frexp(value)
    return math.ldexp(math.floor(mantissa * 2 ^ 24 + .5) / 2 ^ 24, exponent)
end

-- The client's layout, screen, raid and combat on top of a fixture. w.late: OnSizeChanged waits for the layout.
local function Client(private)
    local D, S, M = private.DamageMeter, private.Suite, private.DamageMeter.M
    local w = { D = D, S = S, M = M, sized = 0, late = true }
    local Region = getmetatable(UIParent).__index
    local physical, uiScale, raid, locked = 1080, 1, false, false
    local session = { combatSources = {}, maxAmount = 5000, totalAmount = 100000 }
    for i = 1, 40 do
        session.combatSources[i] = { name = "Raider" .. i, classFilename = "MAGE", specIconID = 0, sourceGUID = "Player-" .. i,
            totalAmount = 5000 - i * 100, amountPerSecond = 50 - i, isLocalPlayer = i == 1, deathRecapID = 0, deathTimeSeconds = 0 }
    end
    C_DamageMeter.GetCombatSessionFromType = function() return session end
    GetPhysicalScreenSize = function() return physical * 16 / 9, physical end
    InCombatLockdown = function() return locked end
    IsInRaid = function() return raid end

    function Region:SetScale(scale) self.scale = scale end
    function Region:GetEffectiveScale()
        if self == UIParent then return uiScale end
        return (self.scale or 1) * self.parent:GetEffectiveScale()
    end
    local dirty = {}
    local function Resolve(frame)
        if not dirty[frame] then return end
        dirty[frame] = nil
        local scale = frame:GetEffectiveScale() / 768
        local width, height = Float(Float(frame.width * scale) / Float(scale)), Float(Float(frame.height * scale) / Float(scale))
        if width == frame.laidWidth and height == frame.laidHeight then return end
        frame.laidWidth, frame.laidHeight = width, height
        if frame.scripts.OnSizeChanged then
            w.sized = w.sized + 1
            frame.scripts.OnSizeChanged(frame, width, height)
        end
    end
    function Region:SetSize(width, height)
        self.width, self.height = width, height
        dirty[self] = true
        if not w.late then Resolve(self) end
    end
    function Region:ClearAllPoints()
        self.points, self.corner = {}, nil
        dirty[self] = true
    end
    function Region:GetWidth() Resolve(self) return self.laidWidth or self.width end
    function Region:GetHeight() Resolve(self) return self.laidHeight or self.height end
    -- A placed window hangs from UIParent's bottom right corner; a dragged corner keeps its own place.
    function Region:GetRight()
        if self == UIParent then return 768 * 16 / 9 / uiScale end
        Resolve(self)
        return self.corner and self.corner.right or UIParent:GetRight() / self.scale + self.points[1][4]
    end
    function Region:GetBottom()
        if self == UIParent then return 0 end
        Resolve(self)
        return self.corner and self.corner.bottom or self.points[1][5]
    end
    function Region:IsMouseOver() Resolve(self) return false end
    function Region:StartSizing(point) self.sizing = point end
    function Region:StopMovingOrSizing() self.sizing = nil end

    -- The end of a frame: the layout pass, then the paint that became due.
    local function Layout()
        local frame = next(dirty)
        while frame do
            Resolve(frame)
            frame = next(dirty)
        end
    end
    function w.Frame()
        Layout()
        if D.paintJob.pending then D.paintJob.tick() end
        Layout()
    end
    function w.Event(name, ...)
        local holder = M.context.directFrame
        if not (holder and holder.events[name]) then holder = M.context.frame end
        assert(holder.events[name], "event not registered: " .. name)
        holder.scripts.OnEvent(holder, name, ...)
    end
    function w.Set(values)
        assert(S.SetMany("damageMeter", values))
        w.Frame()
    end
    function w.Raid(joined)
        raid = joined
        w.Event("GROUP_ROSTER_UPDATE")
        w.Frame()
    end
    function w.Screen(height, scale) physical, uiScale = height, scale end
    function w.Pixel(frame) return 768 / physical / frame:GetEffectiveScale() end
    -- Turned on again as after a /reload: the frames have not been laid out yet.
    function w.Start(height, scale, joined, values)
        locked = false
        S.Set("damageMeter", "enabled", false)
        w.Screen(height, scale)
        raid = joined
        assert(S.Reset("damageMeter"))
        for index = 1, D.MAX do
            local win = D.windows[index]
            if win then win.frame.laidWidth, win.frame.laidHeight, win.styleGen = nil, nil, nil end
        end
        local settings = { enabled = true, windowCount = 1, visibility = D.VISIBILITY.ALWAYS, w1Type = 1, w1Session = 1 }
        for key, value in pairs(values) do settings[key] = value end
        w.Set(settings)
        return D.windows[1], M.config
    end
    function w.Lock(value) locked = value end
    -- The held corner follows the pointer, a layout pass per step.
    function w.Travel(dx, dy)
        local frame = D.windows[1].frame
        assert(frame.sizing == "BOTTOMRIGHT", "nothing holds the corner")
        frame.corner = { right = frame:GetRight() + dx, bottom = frame:GetBottom() - dy }
        frame.width, frame.height = frame:GetWidth() + dx, frame:GetHeight() + dy
        dirty[frame] = true
        w.Frame()
    end
    function w.Grab() D.windows[1].grip.scripts.OnMouseDown(D.windows[1].grip, "LeftButton") end
    function w.Release()
        D.windows[1].grip.scripts.OnMouseUp(D.windows[1].grip, "LeftButton")
        w.Frame()
    end
    return w
end

-- { physical height, UI scale }: one UI unit is 1.41, 1.13, 1.2, 1.41 and 1.97 pixels, then exactly one.
local SCREENS = { { 1080, 1 }, { 1080, .8 }, { 1440, .64 }, { 1440, .75 }, { 2160, .7 }, { 1080, 768 / 1080 } }

local function Contract(client, w)
    local D = w.D
    local where = client .. (w.late and "" or ", size reported inside SetSize")
    local function Check(value, text) return assert(value, where .. ": " .. text) end
    local function Rows(text, want, index)
        local win, shown = D.windows[index or 1], 0
        for _, row in pairs(win.rows) do if row.shown then shown = shown + 1 end end
        Check(shown == want, ("%s: %d rows instead of %d, window %.2f high"):format(text, shown, want, win.frame:GetHeight()))
    end
    -- A window is never more than a pixel off the height its rows need.
    local function Fits(text, win)
        local height, own = win.frame:GetHeight(), D.WindowHeight(win)
        Check(math.abs(height - own) <= w.Pixel(win.frame) + .001, ("%s: the window is %.2f high instead of %d"):format(text, height, own))
    end

    for _, screen in ipairs(SCREENS) do
        local height, scale = screen[1], screen[2]
        local at = ("%dp, UI scale %.2f"):format(height, scale)
        -- The group becomes a raid, and a /reload inside it.
        local win = w.Start(height, scale, false, { w1RaidRows = 10 })
        local solo = win.capacity
        for _, rows in ipairs({ 5, 8, 10, 13, 20, 25, 30 }) do
            w.Raid(false)
            w.Set({ w1RaidRows = rows })
            Rows(at .. ", outside a raid", solo)
            w.sized = 0
            w.Raid(true)
            Check(w.sized > 0, at .. ": the window did not change its size")
            Rows(at .. ", " .. rows .. " rows in raids, joined", rows)
            Fits(at .. ", joined", win)
            w.Raid(true)
            Rows(at .. ", another roster change", rows)
        end
        w.Start(height, scale, true, { w1RaidRows = 10 })
        Rows(at .. ", /reload in a raid", 10)
        -- A window scale of its own and a second window that hangs from the first.
        w.Start(height, scale, true, { windowCount = 2, w1RaidRows = 10, w1Scale = 90, w2RaidRows = 7, w2Type = 3,
            w2Scale = 110, w2AnchorWindow = 2 })
        Rows(at .. ", window scale 90%", 10)
        Rows(at .. ", second window", 7, 2)
        -- Without a raid: a height that holds its rows exactly.
        for rows = 6, 12 do
            local c = w.M.config
            win = w.Start(height, scale, false, { w1Height = c.headerHeight + 2 + rows * c.barHeight + (rows - 1) * c.barSpacing })
            Rows(at .. ", height for exactly " .. rows, rows)
            Fits(at .. ", exact height", win)
        end
    end

    -- Another UI scale or screen size places the windows again, the rows stay.
    local win = w.Start(1080, 768 / 1080, true, { w1RaidRows = 20 })
    for _, screen in ipairs(SCREENS) do
        w.Screen(screen[1], screen[2])
        w.Event("UI_SCALE_CHANGED")
        w.Frame()
        Rows(("20 rows after a change to %dp, UI scale %.2f"):format(screen[1], screen[2]), 20)
    end

    -- While the player holds the corner the rows follow the height, also in a raid, whose row count then returns.
    local c
    win, c = w.Start(1440, .64, true, { w1RaidRows = 10 })
    local saved = c.w1Height
    w.Grab()
    w.Travel(12, 0)
    Rows("a wider window in a raid", 10)
    w.Travel(0, 61)
    Rows("three rows higher in a raid", 13)
    w.Travel(0, -101)
    Rows("two rows lower in a raid", 8)
    w.Release()
    Rows("released in a raid", 10)
    Fits("released in a raid", win)
    Check(c.w1Height == saved, "a resize in a raid replaced the height outside it")
    -- The corner sizes from a fixed top left. The rows decide the height in a raid, so the bottom edge goes back to them.
    for _, drag in ipairs({ { 0, 60 }, { 0, -40 }, { 40, 7 } }) do
        win, c = w.Start(1440, .64, true, { w1RaidRows = 10 })
        local function Edges() return win.frame:GetBottom() + win.frame:GetHeight(), win.frame:GetRight() - win.frame:GetWidth() end
        local top, left = Edges()
        local y = c.w1Y
        w.Grab()
        w.Travel(drag[1], drag[2])
        w.Release()
        local newTop, newLeft = Edges()
        local text = ("the corner dragged by %d, %d in a raid"):format(drag[1], drag[2])
        Rows(text, 10)
        Check(math.abs(newTop - top) <= 1 and math.abs(newLeft - left) <= 1,
            ("%s moved the top left by %.1f, %.1f"):format(text, newLeft - left, newTop - top))
        Check(c.w1Y == y, ("%s saved Y %s instead of %s"):format(text, c.w1Y, y))
    end

    -- The options preview draws the window with the raid's rows too while the player is in a raid, whatever its sample:
    -- its grips then size the width only. A height they wrote would move the window on the screen.
    local page = { S = w.S, catalog = w.S.catalog, Tr = function(text) return text end, Combat = function() return false end,
        Get = function(id, key) return w.S.Config(id)[key] end, SetMany = function(_, values) w.Set(values) end,
        DamageMeterWindow = { OwnTab = function() return true end } }
    IsShiftKeyDown = function() return false end
    for _, file in ipairs({ "PreviewMeta", "PreviewGeometry" }) do
        assert(realLoad(root .. "/MSUF_Suite_Options/Pages/DamageMeter/DamageMeter" .. file .. ".lua"))("options", page)
    end
    local body, stage = { metaId = "body", IsVisible = function() return true end }, CreateFrame("Frame", nil, UIParent)
    for _, case in ipairs({ { raid = false }, { raid = true }, { raid = false, sample = "raid" }, { raid = true, sample = "raid" } }) do
        win, c = w.Start(1080, 768 / 1080, case.raid, { w1RaidRows = 8, w1Height = 260 })
        local text = ("the preview in %s, sample %s"):format(case.raid and "a raid" or "no raid", case.sample or "normal")
        local preview = { selected = function() return 1 end, sample = case.sample,
            win = w.S.DamageMeterDrawMenuPreview(stage, 1, false, case.sample) }
        local rows = (case.raid or case.sample) and true or false
        Check(rows == (preview.win.frame:GetHeight() ~= 260), text .. ": the sample has another height")
        local spec = page.DamageMeterPreviewGeometry.Spec(preview, body)
        Check(spec.axes == (rows and "x" or "xy"), text .. ": the grips size " .. spec.axes)
        local top, width, height = win.frame:GetBottom() + win.frame:GetHeight(), spec.read()
        spec.write(width + 20, height and height + 60)
        Check(math.abs(win.frame:GetBottom() + win.frame:GetHeight() - top) < .01, text .. ": the grips moved the window's top edge")
    end
    -- The next paint follows the player into a raid and out of it.
    for _, joined in ipairs({ false, true, false }) do
        w.Raid(joined)
        local rows = w.S.DamageMeterDrawMenuPreview(stage, 1).raidRows
        Check(rows == (joined and 8 or nil), "the open preview kept the rows from before the player's group changed")
    end

    -- Outside a raid the release saves the size. The rows of the drag are the rows of the saved height.
    win, c = w.Start(1440, .64, false, { w1Height = 182 })
    Rows("before the drag", 8)
    w.Grab()
    w.Travel(12, 0)
    Rows("a wider window", 8)
    w.Travel(0, 40)
    Rows("two rows higher", 10)
    w.Release()
    Rows("released", 10)
    Check(c.w1Height == 222, "the drag saved another height: " .. c.w1Height)
    Fits("released", win)
    -- One unit short of the last row: the row goes, in the drag, after the release and from the settings.
    win, c = w.Start(1080, 768 / 1080, false, { w1Height = 182 })
    w.Grab()
    w.Travel(0, -1)
    Rows("one unit lower", 7)
    w.Release()
    Rows("released one unit lower", 7)
    Check(c.w1Height == 181, "one unit lower was saved as " .. c.w1Height)

    -- A release that cannot save (combat) puts the old size back, and the rows with it.
    for _, case in ipairs({ { raid = true, rows = 10 }, { raid = false, rows = 8 } }) do
        win, c = w.Start(1440, .64, case.raid, { w1RaidRows = 10, w1Height = 182 })
        w.Grab()
        w.Travel(20, 81)
        Rows("held", case.rows + 4)
        w.Lock(true)
        w.Release()
        Check(c.w1Height == 182 and not win.sizing, "a release in combat was saved")
        Fits("refused save", win)
        Rows("refused save", case.rows)
        w.Lock(false)
        -- Dragged there and back again: the client has no new size to report.
        w.Grab()
        w.Travel(0, 81)
        w.Travel(0, -81)
        w.Lock(true)
        w.Release()
        Rows("refused save of the same size", case.rows)
        w.Lock(false)
    end
end

for _, client in ipairs({ { "Retail", "suite_damage_meter_contract.lua" }, { "WoW Forever", "suite_damage_meter_threat_contract.lua" } }) do
    local w = Client(Boot(client[2]))
    Contract(client[1], w)
    w.late = false
    Contract(client[1], w)
end
print("suite_damage_meter_raid_rows_contract: OK (rows in raids and exact heights at every pixel size, live resize, refused save)")
