local root = assert(arg[1], "repository root required")
local forever = arg[2] == "Forever"
local gcdSpell = forever and 29515 or 61304
local cursor
local combat, instance, gcdActive = false, false, false
local gcdDuration, castDuration, channelDuration = { gcd = true }, nil, nil
local cursorReads, castReads, gcdReads = 0, 0, 0
hooksecurefunc = function() error("the cursor highlight hooks no Blizzard function") end
local function Region(_, _, _, template)
    local r = { scripts = {}, shown = false, fill = template == "CooldownFrameTemplate" }
    function r:SetPoint(...) self.point = { ... } end
    function r:SetAllPoints() self.fill = true end
    function r:ClearAllPoints() self.point, self.fill = nil, false end
    function r:SetSize(w, h) self.width, self.height = w, h end
    function r:SetAlpha(a) self.alpha = a end
    function r:SetColorTexture(...) self.color = { ... } end
    function r:SetVertexColor(...) self.vertex = { ... } end
    function r:SetRotation() end
    function r:SetTexture(v) self.texture = v end
    function r:SetTexCoord(left, right, top, bottom)
        assert(top == 0 and bottom == 1 and right - left == .25)
        self.cell = left * 4 + 1
    end
    function r:SetSwipeTexture(v,r,g,b,a) self.swipe, self.tint = v, {r,g,b,a} end
    function r:SetStartPoint(_,_,x,y) self.sx, self.sy = x,y end
    function r:SetEndPoint(_,_,x,y) self.ex, self.ey = x,y end
    function r:SetThickness(v) self.thickness = v end
    function r:CreateLine() return Region() end
    function r:CreateAnimationGroup() return Region() end
    function r:CreateAnimation() return self end
    function r:SetFromAlpha() end
    function r:SetToAlpha() end
    function r:SetDuration(v) self.seconds = v end
    function r:Play() self.runs = (self.runs or 0) + 1 end
    function r:Stop() self.stopped = true end
    function r:GetLeft() return 0 end
    function r:GetBottom() return 0 end
    function r:SetScale(v) self.scale = v end
    function r:GetWidth() return self.width end
    function r:GetHeight() return self.height end
    function r:Pause() self.paused = true end
    function r:Resume() self.paused = false end
    function r:RegisterForClicks() end
    function r:SetFrameStrata() end
    function r:EnableMouse() end
    function r:SetDrawBling() end
    function r:SetHideCountdownNumbers() end
    function r:SetSwipeColor() end
    function r:SetDrawEdge(on) self.edge = on end
    function r:SetEdgeScale(scale) self.edgeScale = scale end
    function r:SetCooldownFromDurationObject(duration, autoHide)
        assert(type(duration) == "table", "native cooldown requires a duration object")
        self.duration, self.autoHide = duration, autoHide
    end
    function r:SetCooldown(start, duration) self.sample = { start, duration } end
    function r:Clear() self.sample, self.duration = nil, nil end
    function r:SetScript(key, handler) self.scripts[key] = handler end
    function r:SetShown(on) self.shown = on == true end
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:GetEffectiveScale() return 2 end
    return r
end
UIParent = Region()
GetTime = function() return 100 end
-- GetMouseFoci returns the regions under the pointer; WorldFrame is the 3D world.
WorldFrame = Region()
local underPointer = { WorldFrame }
GetMouseFoci = function() return underPointer end
GetCursorPosition = function() cursorReads = cursorReads + 1; return 100, 140 end
IsInInstance = function() return instance end
UnitCastingDuration = function() castReads = castReads + 1; return castDuration end
UnitChannelDuration = function() castReads = castReads + 1; return channelDuration end
C_Spell = {
    GetSpellCooldownDuration = function(id)
        assert(id == gcdSpell, "wrong GCD duration spell " .. id)
        gcdReads = gcdReads + 1
        return gcdDuration
    end,
    GetSpellCooldown = function(id)
        assert(id == gcdSpell, "wrong GCD activity spell " .. id)
        return { isActive = gcdActive, startTime = "secret", duration = "secret" }
    end,
}
local movers = {}
local s = {
    CreateFrame = Region, CreateTexture = Region,
    RGB = function(hex)
        if hex == "ff0000" then return 1, 0, 0 end
        return 1, 1, 1
    end,
    Public = function(v) return v ~= "secret" end,
    Finite = function(v) return type(v) == "number" and v == v end,
    Install = function(id, m) assert(id == "cursorEffects"); cursor = m end,
    RegisterOwnedMover = function(id, element, spec)
        assert(id == "cursorEffects" and element == "gcd", "the cursor has one Edit Mode element")
        movers.gcd = spec
    end,
}
local ns = {
    Client = { isForever = forever },
    IsSecret = function(v) return not s.Public(v) end,
    IsCombatLocked = function() return combat end, AnchorPoints = { [5] = "CENTER", [8] = "BOTTOM" } }
ns.InCombat = assert(loadfile(root .. "/tools/tests/suite_test_support.lua"))().InCombat(root,
    function() return combat end)
assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/CursorEffects.lua"))("cursor", { NS = ns, Suite = s })
cursor.context = { events = {} }
function cursor.context:Event(event, callback) self.events[event] = callback end
function cursor.context:RemoveEvent(event) self.events[event] = nil end
cursor.active = true
cursor.config = {
    color = "ffffff", ringShape = 1, ringThickness = 2, size = 36, opacity = 85, showTrail = false,
    ringOpacity = 100, dotColor = "", dotStyle = 1, dotOpacity = 100, dotThickness = 2,
    gcdCursorSize = 0, gcdCursorOpacity = 100, gcdThickness = 2,
    castStyle = 1, castColor = "59ccff", castOpacity = 75, castSize = 0, castThickness = 2, castEdgeScale = 100,
    trailDotSize = 0, trailDotSpacing = 100, trailDotColor = "",
    showGCD = true, showCast = true, combatOnly = false, zone = 1,
    showDot = false, dotSize = 4, cameraHoldOnly = false, castSpark = false,
    gcdDetached = false, gcdSize = 40, gcdOpacity = 80, gcdPoint = 5, gcdX = 0, gcdY = -140,
    ringWhen = 1, gcdWhen = 1, castWhen = 1,
}
local function Shown()
    return cursor.ring.shown and 1 or 0
end
local function TickCost(host, tick)
    local source = debug.getinfo(tick, "S").source
    local cost = 0
    debug.sethook(function()
        if debug.getinfo(2, "S").source == source then cost = cost + 1 end
    end, "", 1)
    tick(host, 1 / 60)
    debug.sethook()
    return cost
end
cursor:Enable()
cursor:RegisterMovers() -- the controller registers movers after Enable
assert(not cursor.gcd.fill and not cursor.cast.fill and cursor.gcdFree.fill,
    "template anchors force the attached swipes to match the host instead of their own diameters")
assert(cursor.host.shown and cursor.host.scripts.OnUpdate, "ring did not follow")
assert(cursor.host.point[4] == 50 and cursor.host.point[5] == 70, "UI scale was not applied")
do
    local host = cursor.host
    local point, reads = host.point, cursorReads
    local tick = host.scripts.OnUpdate
    local cost = TickCost(host, tick)
    assert(cursorReads == reads + 1 and host.point == point, "stationary cursor moved or was sampled twice")
    assert(cost > 0 and cost <= 29, "stationary cursor cost " .. cost)
    local sample = GetCursorPosition
    GetCursorPosition = function() return "secret", 160 end
    tick(host, 1 / 60)
    GetCursorPosition = function() return 120, 0 / 0 end
    tick(host, 1 / 60)
    assert(host.point == point, "invalid cursor coordinates reached SetPoint")
    GetCursorPosition = sample
end
assert(Shown() == 1 and not cursor.gcd.shown, "inactive GCD must stay hidden despite a duration object")

gcdActive = true
cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
assert(cursor.gcd.shown and cursor.gcd.duration == gcdDuration and cursor.gcd.autoHide,
    "GCD did not use the native duration")
do
    local duration, info = gcdDuration, C_Spell.GetSpellCooldown
    local calls = 0
    C_Spell.GetSpellCooldown = function(id)
        calls = calls + 1
        return info(id)
    end
    gcdDuration = "secret"
    cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
    assert(not cursor.gcd.shown and calls == 0, "secret duration queried the cooldown table")
    gcdDuration = nil
    cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
    assert(not cursor.gcd.shown and calls == 0, "absent duration queried the cooldown table")
    gcdDuration = false
    cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
    assert(not cursor.gcd.shown and calls == 0, "invalid duration reached the native setter")
    gcdDuration = duration
    C_Spell.GetSpellCooldown = function() return { isActive = "secret" } end
    cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
    assert(not cursor.gcd.shown, "restricted GCD flag kept the swipe visible")
    C_Spell.GetSpellCooldown = function() return nil end
    cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
    assert(cursor.gcd.shown and cursor.gcd.duration == duration, "lost a valid duration without metadata")
    C_Spell.GetSpellCooldown = info
end
castDuration = { cast = true }
cursor.context.events.UNIT_SPELLCAST_START(cursor)
assert(cursor.cast.shown and not cursor.gcd.shown, "the cast did not take the place of the global cooldown")
castDuration, channelDuration = "secret", { channel = true }
cursor.context.events.UNIT_SPELLCAST_CHANNEL_START(cursor)
assert(cursor.cast.shown and cursor.cast.duration == channelDuration, "a public channel after a restricted cast was lost")
channelDuration = "secret"
cursor.context.events.UNIT_SPELLCAST_CHANNEL_STOP(cursor)
assert(not cursor.cast.shown, "two restricted durations kept the cast visible")
castDuration, channelDuration = nil, nil
cursor.context.events.UNIT_SPELLCAST_STOP(cursor)
assert(not cursor.cast.shown and cursor.gcd.shown, "the global cooldown did not return after the cast")
gcdActive = false
cursor.gcd.scripts.OnCooldownDone()
assert(not cursor.gcd.shown, "completed GCD stayed visible")

-- One antialiased region replaces the old rectangle fan.
local original = cursor.ring
assert(original.cell == 2, "cursor did not select the original ring thickness")
for _, shape in ipairs({ "Segments", "Thin", "Dots", "Disc", "Arc", "Arc1", "Arc3", "Arc4", "Stroke" }) do
    local asset = assert(io.open(root .. "/MSUF_Suite/Media/Cursor" .. shape .. ".tga", "rb"))
    local bytes = asset:read("*a")
    asset:close()
    local size = shape == "Stroke" and 64 or 128
    local ring = shape == "Segments" or shape == "Thin" or shape == "Dots"
    local width = ring and 512 or size
    assert(bytes:byte(3) == 2 and bytes:byte(13) + 256 * bytes:byte(14) == width and bytes:byte(15) == size and bytes:byte(17) == 32)
    assert(#bytes == 18 + width * size * 4, "incomplete RGBA mask " .. shape)
    if ring then
        -- Measure the colored stroke along the horizontal radius through a segment or dot.
        local first, last
        for thickness = 1, 4 do
            local inner, outer
            for x = 64, 127 do
                local pixel = 63 * width + (thickness - 1) * size + x
                if bytes:byte(19 + pixel * 4) >= 128 then inner, outer = inner or x, x end
            end
            assert(inner and (not first or inner < first), "ring did not grow inward: " .. shape)
            assert(not last or outer == last, "thickness changed the outer radius: " .. shape)
            first, last = inner, outer
        end
    elseif shape:match("^Arc") then
        local level = tonumber(shape:sub(4)) or 2
        local inner, outer
        for x = 64, 127 do
            if bytes:byte(22 + (63 * width + x) * 4) >= 128 then inner, outer = inner or x, x end
        end
        assert(math.abs((inner - 64) / 64 - (.945 - .105 * level)) < .01 and outer == 123, "wrong arc " .. shape)
    end
    local soft, solid = false, false
    for i = 22, #bytes, 4 do
        local alpha = bytes:byte(i)
        if alpha > 16 and alpha < 224 then soft = true end
        if alpha > 230 then solid = true end
    end
    assert(soft and solid, "missing edge smoothing or opaque center " .. shape)
end
assert(original.texture:find("CursorSegments") and cursor.pieces == nil)
assert(cursor.dot.texture:find("CursorDisc"))
cursor.config.ringShape = 2
cursor:Refresh()
assert(Shown() == 1 and cursor.ring == original and original.texture:find("CursorThin"), "thin mask not reused")
cursor.config.ringShape = 3
cursor:Refresh()
assert(Shown() == 1 and cursor.ring == original and original.texture:find("CursorDots"), "stale shape")
-- No ring and no progress: nothing follows the pointer.
cursor.config.ringShape, cursor.config.showTrail = 4, false
cursor:Refresh()
local before = cursorReads
assert(Shown() == 0 and not cursor.host.shown and not cursor.host.scripts.OnUpdate,
    "an empty highlight kept sampling the pointer")
assert(cursorReads == before)
gcdActive = true
cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
cursor.gcdFree.scripts.OnCooldownDone(cursor.gcdFree)
assert(cursor.host.shown and cursor.gcd.shown and cursor.host.scripts.OnUpdate,
    "a ring-less progress fill did not follow the pointer")
gcdActive = false
cursor.gcd.scripts.OnCooldownDone()
assert(not cursor.host.shown and not cursor.host.scripts.OnUpdate, "an ended fill kept the pointer callback")
cursor.config.ringShape = 1

-- Location rule for the whole highlight.
cursor.config.zone = 2
cursor:Refresh()
assert(not cursor.host.shown and not cursor.host.scripts.OnUpdate, "instances-only highlight showed outside instances")
instance = true
cursor.context.events.ZONE_CHANGED_NEW_AREA(cursor, "ZONE_CHANGED_NEW_AREA")
assert(cursor.host.shown, "entering an instance did not show the highlight")
cursor.config.zone = 3
cursor:Refresh()
assert(not cursor.host.shown, "outside-only highlight showed inside an instance")
instance, cursor.config.zone = false, 1

-- Combat only: PLAYER_REGEN_DISABLED arrives before the lockdown starts.
cursor.config.combatOnly, cursor.config.showTrail = true, true
cursor:Refresh()
assert(not cursor.host.shown and not cursor.trailHost.shown and not cursor.host.scripts.OnUpdate,
    "combat-only highlight showed outside combat")
cursor.context.events.PLAYER_REGEN_DISABLED(cursor, "PLAYER_REGEN_DISABLED")
assert(cursor.host.shown and cursor.trailShown and cursor.host.scripts.OnUpdate,
    "combat-only highlight did not appear on combat entry")
combat = true
castDuration = { cast = true }
cursor.context.events.UNIT_SPELLCAST_START(cursor)
assert(cursor.cast.shown, "combat-only highlight dropped a cast in combat")
combat, castDuration = false, nil
cursor.context.events.PLAYER_REGEN_ENABLED(cursor, "PLAYER_REGEN_ENABLED")
assert(not cursor.host.shown and not cursor.host.scripts.OnUpdate, "combat-only highlight stayed after combat")
cursor.config.combatOnly, cursor.config.showTrail = false, false
cursor:Refresh()

-- The centre dot, also without a ring.
cursor.config.showDot, cursor.config.dotSize = true, 6
cursor:Refresh()
assert(cursor.dot.shown and cursor.dot.width == 6 and Shown() == 1, "the dot did not show with the ring")
cursor.config.ringShape = 4
cursor:Refresh()
assert(cursor.dot.shown and Shown() == 0 and cursor.host.scripts.OnUpdate, "a dot alone did not follow the pointer")
cursor.config.ringShape, cursor.config.showDot = 1, false
cursor:Refresh()
assert(not cursor.dot.shown, "a switched-off dot stayed")

-- A bright edge on the cast fill.
cursor.config.castSpark = true
cursor:Refresh()
assert(cursor.cast.edge == true, "the cast fill drew no edge")
cursor.config.castSpark = false
cursor:Refresh()
assert(cursor.cast.edge == false, "a switched-off edge stayed")

-- Only while the camera turns: a mouse button held down on the 3D world.
cursor.config.cameraHoldOnly, cursor.config.showDot = true, true
cursor:Refresh()
assert(cursor.context.events.GLOBAL_MOUSE_DOWN and not cursor.host.shown and not cursor.dot.shown,
    "the camera mode showed the pointer without a camera turn")
local Mouse = function(event, button) cursor.context.events[event](cursor, event, button) end
Mouse("GLOBAL_MOUSE_DOWN", "RightButton")
assert(cursor.host.shown and Shown() == 1 and cursor.dot.shown, "turning the camera did not show the ring")
Mouse("GLOBAL_MOUSE_DOWN", "LeftButton")
Mouse("GLOBAL_MOUSE_UP", "RightButton")
assert(cursor.host.shown, "the other held button stopped counting")
Mouse("GLOBAL_MOUSE_UP", "LeftButton")
assert(not cursor.host.shown and not cursor.host.scripts.OnUpdate, "releasing the camera kept the ring")
underPointer = "secret"
Mouse("GLOBAL_MOUSE_DOWN", "LeftButton")
assert(not cursor.host.shown, "unreadable focus was taken for a camera turn")
Mouse("GLOBAL_MOUSE_UP", "LeftButton")
underPointer = { Region() }
Mouse("GLOBAL_MOUSE_DOWN", "LeftButton")
assert(not cursor.host.shown, "a click on a frame counted as a camera turn")
Mouse("GLOBAL_MOUSE_UP", "LeftButton")
underPointer = { WorldFrame }
Mouse("GLOBAL_MOUSE_DOWN", "MiddleButton")
assert(not cursor.host.shown, "another mouse button counted as a camera turn")
cursor.config.cameraHoldOnly, cursor.config.showDot = false, false
cursor:Refresh()
assert(not cursor.context.events.GLOBAL_MOUSE_DOWN and cursor.host.shown, "the camera mode kept its listeners")

-- The global cooldown on its own circle, placed in MSUF Edit Mode.
assert(movers.gcd and movers.gcd.getFrame() == cursor.gcdHost and movers.gcd.pointKey == "gcdPoint"
    and movers.gcd.sizeKeys[1] == "gcdSize" and not movers.gcd.visible(), "the circle's Edit Mode element is wrong")
cursor.config.gcdDetached, cursor.config.gcdPoint, cursor.config.gcdY = true, 8, -90
cursor:Refresh()
assert(movers.gcd.visible() and cursor.gcdHost.point[1] == "BOTTOM" and cursor.gcdHost.point[5] == -90
    and cursor.gcdHost.width == 40 and cursor.gcdHost.alpha == .8, "the circle ignored its placement")
gcdActive = true
cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
assert(cursor.gcdFree.shown and cursor.gcdHost.shown and cursor.gcdFree.duration == gcdDuration
    and not cursor.gcd.shown, "the detached circle did not take the global cooldown")
castDuration = { cast = true }
cursor.context.events.UNIT_SPELLCAST_START(cursor)
assert(cursor.cast.shown and cursor.gcdFree.shown, "a cast hid the detached circle")
castDuration = nil
cursor.context.events.UNIT_SPELLCAST_STOP(cursor)
gcdActive = false
cursor.gcdFree.scripts.OnCooldownDone()
assert(not cursor.gcdFree.shown and not cursor.gcdHost.shown, "an ended global cooldown kept the circle")
s.editMode = true
cursor:Refresh()
assert(cursor.gcdHost.shown and cursor.gcdFree.shown and cursor.gcdFree.sample, "Edit Mode showed no circle to place")
cursor:HideEditPreview()
s.editMode = false
cursor:Refresh()
assert(not cursor.gcdHost.shown and not cursor.gcdFree.sample, "the Edit Mode circle stayed")
cursor.config.gcdDetached = false
cursor:Refresh()

-- Each part keeps its own combat rule.
cursor.config.ringWhen, cursor.config.castWhen = 2, 3
cursor:Refresh()
assert(cursor.context.events.PLAYER_REGEN_DISABLED and Shown() == 0, "a combat-only ring showed outside combat")
gcdActive = true
cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
assert(cursor.gcd.shown and cursor.host.shown, "the always-shown global cooldown waited for the ring")
cursor.context.events.PLAYER_REGEN_DISABLED(cursor, "PLAYER_REGEN_DISABLED")
combat = true
assert(Shown() == 1, "the combat-only ring did not appear on combat entry")
castDuration = { cast = true }
castReads, gcdReads = 0, 0
cursor.context.events.UNIT_SPELLCAST_START(cursor)
assert(castReads == 0 and gcdReads == 1, "hidden cast queried its duration or skipped the visible GCD")
cursor.config.gcdWhen = 3
cursor:Refresh()
castReads, gcdReads = 0, 0
cursor.context.events.UNIT_SPELLCAST_START(cursor)
cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
assert(castReads == 0 and gcdReads == 0 and not cursor.gcd.shown, "hidden fills still requested durations")
combat = false
cursor.context.events.PLAYER_REGEN_ENABLED(cursor, "PLAYER_REGEN_ENABLED")
assert(cursor.cast.shown and cursor.cast.duration == castDuration, "a cast in progress was not restored on combat exit")
cursor.config.gcdWhen = 1
cursor.context.events.PLAYER_REGEN_DISABLED(cursor, "PLAYER_REGEN_DISABLED")
combat = true
assert(not cursor.cast.shown, "an out-of-combat cast fill showed in combat")
combat, castDuration, gcdActive = false, nil, false
cursor.context.events.PLAYER_REGEN_ENABLED(cursor, "PLAYER_REGEN_ENABLED")
assert(Shown() == 0, "the combat-only ring stayed after combat")
cursor.config.ringWhen, cursor.config.castWhen = 1, 1
cursor:Refresh()
assert(not cursor.context.events.PLAYER_REGEN_DISABLED, "per-part rules kept the combat listener")

local c = cursor.config
c.showTrail, c.trailStyle, c.trailWidth, c.trailDuration = true, 2, 14, 150
c.trailColor, c.trailOpacity, c.gcdStyle, c.gcdColor = "88faff", 80, 2, "fdec87"
c.showGCD, c.gcdDetached = true, false
cursor:Refresh()
assert(cursor.gcd.swipe:find("CursorArc") and cursor.gcdFree.swipe == cursor.gcd.swipe)
-- Each ring, size and GCD side shares the cursor center. A previous Edit
-- Mode offset must affect only a free circle. Check the actual mask edges.
local function close(a,b) return math.abs(a-b) < .001 end
local function moving(region)
    return region.point[1] == "CENTER" and region.point[2] == cursor.host and region.point[3] == "CENTER"
end
do
    local saved = cursor.config
    local custom = setmetatable({
        ringOpacity = 70, dotStyle = 2, dotThickness = 1, dotColor = "ff0000", dotOpacity = 30,
        showDot = true, dotSize = 10, gcdThickness = 3, gcdCursorSize = 55, gcdCursorOpacity = 65,
        showCast = true, castStyle = 2, castThickness = 4, castSize = 25, castOpacity = 45,
        castColor = "ff0000", castSpark = true, castEdgeScale = 175,
        trailStyle = 1, trailDotSize = 8, trailDotSpacing = 150, trailDotColor = "ff0000",
    }, { __index = saved })
    cursor.config = custom
    cursor:Refresh()
    assert(cursor.ring.vertex[4] == .7 and cursor.dot.width == 10 and cursor.dot.texture:find("CursorArc1"))
    assert(cursor.dot.vertex[2] == 0 and cursor.dot.vertex[4] == .3 and cursor.ring.vertex[2] == 1)
    assert(close(cursor.gcd.width * .945, 55) and cursor.gcd.alpha == .65 and cursor.gcd.swipe:find("CursorArc3"))
    assert(close(cursor.cast.width * .945, 25) and cursor.cast.swipe:find("CursorArc4"))
    assert(cursor.cast.edgeScale == 1.75 and cursor.cast.tint[2] == 0 and cursor.cast.tint[4] == .45)
    assert(cursor.trail[1].width == 8 and cursor.trail[5].width < 8 and cursor.trail[1].vertex[2] == 0)
    assert(close(cursor.trailInterval, .05))
    custom.gcdOutside, custom.gcdStyle, custom.gcdCursorSize = true, 1, 0
    cursor:Refresh()
    assert(close(cursor.gcd.width * .63, cursor.ring.width * .962) and cursor.gcd.swipe:find("CursorArc3"))
    custom.gcdDetached, custom.gcdOutside, custom.gcdStyle = true, false, 2
    cursor:Refresh()
    assert(cursor.gcdHost.width == saved.gcdSize and cursor.gcdFree.swipe:find("CursorArc3"))
    local pad = s.DrawCursorPreview(Region(), custom, { group = "cast" }, { width=450, height=168, scale=1 })
    assert(pad.view.cast.shown and pad.view.cast.width == cursor.cast.width and pad.view.cast.swipe == cursor.cast.swipe)
    assert(pad.view.dot.texture == cursor.dot.texture and pad.view.trail[1].width == cursor.trail[1].width)
    cursor.config = saved
end
gcdActive = true
for shape = 1,4 do
    for _, size in ipairs({ 20, 36, 72 }) do
        c.ringShape, c.size, c.gcdOutside, c.gcdStyle = shape, size, false, 2
        c.ringThickness = 2
        cursor:Refresh()
        assert(moving(cursor.gcd) and moving(cursor.ring) and cursor.gcd.shown and not movers.gcd.visible())
        local rim = shape == 3 and .114 or .097
        local inner = shape == 4 and size or cursor.ring.width * (.865 - rim)
        local outer = shape == 4 and size or cursor.ring.width * (.865 + rim)
        assert(close(cursor.gcd.width * .945, inner) and not cursor.gcdHost.shown)
        c.gcdOutside, c.gcdStyle, castDuration = true, 1, {}
        cursor:Refresh()
        assert(cursor.cast.shown and cursor.gcd.shown and cursor.gcd.swipe:find("CursorArc"))
        assert(close(cursor.gcd.width * .735, outer) and cursor.radius > cursor.gcd.width / 2)
        c.gcdOutside = false
        cursor:Refresh()
        assert(not cursor.gcd.shown and cursor.cast.shown and close(cursor.gcd.width * .91, inner))
        castDuration = nil
        for thickness = 1, 4 do
            c.ringThickness = thickness
            cursor:Refresh()
            assert(original == cursor.ring and close(original.width, size * 1.12) and original.height == original.width)
            assert(shape == 4 and not original.shown or shape ~= 4 and original.shown and original.cell == thickness)
            local inside = shape == 4 and size or inner - original.width * .05 * (thickness - 2)
            assert(close(cursor.gcd.width * .91, inside) and close(cursor.cast.width * .91, inside))
            c.gcdOutside = true
            cursor:Refresh()
            assert(close(cursor.gcd.width * .735, outer), "ring thickness moved the outer GCD")
            c.gcdOutside = false
        end
    end
end
gcdActive, c.ringShape, c.size, c.gcdStyle, c.ringThickness = false, 1, 36, 2, 2
cursor:Refresh()
local mx, my = 100, 140
GetCursorPosition = function() return mx, my end
local function step()
    cursor.host.scripts.OnUpdate(cursor.host, .025)
end
step()
mx = 210
step()
local stroke = cursor.strokes[1]
local cooldownInfo = C_Spell.GetSpellCooldown
C_Spell.GetSpellCooldown = function() return "secret" end
cursor.context.events.UNIT_SPELLCAST_SUCCEEDED(cursor)
assert(not cursor.gcd.shown)
C_Spell.GetSpellCooldown = cooldownInfo
assert(stroke.line.shown and stroke.line.sx == 50 and stroke.line.ex == 105)
assert(stroke.line.thickness == 14 and stroke.fade.seconds == .15)
for _ = 1, 120 do step() end
assert(stroke.group.runs == 1 and not cursor.strokes[2].line.shown, "idle movement drew more strokes")
stroke.group.scripts.OnFinished(stroke.group)
assert(not stroke.line.shown, "trail remained over a resting pointer")
do
    local host = cursor.host
    local tick = host.scripts.OnUpdate
    local point = host.point
    local cost = TickCost(host, tick)
    assert(cost > 0 and cost <= 35 and host.point == point, "stationary ribbon cost " .. cost)
    -- Faster than the 60 Hz trail sample, the pointer stops one frame before the tip.
    cursor:Refresh()
    step()
    mx = mx + 12
    local runs = stroke.group.runs
    tick(host, 1 / 120)
    assert(host.point[4] == mx / 2 and stroke.group.runs == runs, "pointer waited for the ribbon")
    tick(host, 1 / 120)
    assert(stroke.group.runs == runs + 1 and stroke.line.ex == mx / 2, "last ribbon segment never caught up")
    my = my + 6
    tick(host, .2)
    assert(cursor.head == 1 and cursor.tailY == my / 2, "hitch drew a stale segment")
    my = my + 4
    step()
    assert(cursor.strokes[2].line.sy == (my - 4) / 2 and cursor.strokes[2].line.ey == my / 2, "vertical stroke lost its seed")
end
for i = 1, 100 do mx = mx + 20; step() end
assert(#cursor.strokes <= 16 and stroke == cursor.strokes[1] and stroke.group.runs > 1)
c.showTrail = false
cursor:Refresh()
for _, part in ipairs(cursor.strokes) do assert(not part.line.shown) end
local stage = Region()
local pad = s.DrawCursorPreview(stage, c, {}, {width=450,height=168,scale=1})
assert(not pad.scripts.OnUpdate and cursor.host.shown)
do
    local draft = setmetatable({ showTrail = true, trailStyle = 1 }, { __index = c })
    local preview, size = stage.suiteCursorPreview, { width = 450, height = 168, scale = 1 }
    draft.ringShape, draft.ringThickness = 2, 4
    s.DrawCursorPreview(stage, draft, {}, size)
    assert(preview.ring.cell == 4 and preview.ring.width == original.width and original.cell == 2,
        "preview failed to change ring thickness independently")
    s.DrawCursorPreview(stage, draft, { trialTrail = true }, size)
    assert(preview.trail[1].shown and not pad.scripts.OnUpdate, "hovering Dots did not draw the trail at rest")
    draft.trailStyle = 2
    s.DrawCursorPreview(stage, draft, { trialTrail = true }, size)
    assert(preview.strokes[1].line.shown and not preview.trail[1].shown, "hovering Light streak left a blank trail")
    s.DrawCursorPreview(stage, c, {}, size)
    assert(not c.showTrail and not preview.strokes[1].line.shown and cursor.host.shown, "cancel left a trial trail")
end
mx,my = 202,124
pad.scripts.OnEnter(pad)
assert(pad.scripts.OnUpdate and not cursor.host.shown, "two pointers over preview")
pad.scripts.OnUpdate(pad, .02)
pad.scripts.OnClick(pad, "LeftButton")
local view = stage.suiteCursorPreview
assert(view.gcd.sample[2] == 1.5 and view.gcd.shown and not view.gcd.paused and not cursor.gcd.shown)
pad.scripts.OnClick(pad, "RightButton")
assert(view.cast.sample[2] == 2 and view.cast.shown and not view.gcd.shown)
c.gcdOutside = true
cursor:Refresh()
s.DrawCursorPreview(stage, c, {}, {width=450,height=168,scale=.8})
assert(not view.gcd.fill and not view.cast.fill and not view.gcdFree.fill)
assert(view.gcd.width == cursor.gcd.width and view.gcd.point[2] == view.host and view.gcd.shown)
c.gcdDetached, c.gcdOutside = true, false
assert(pad == s.DrawCursorPreview(stage, c, {}, {width=450,height=168,scale=.8}))
pad.scripts.OnClick(pad, "LeftButton")
assert(view.gcdFree.shown and not view.gcd.shown and view.gcdFree.point[1] == "RIGHT"
    and view.gcdFree.width == c.gcdSize and pad.scale == .8 and not cursor.gcdFree.shown)
pad.scripts.OnHide(pad)
assert(not pad.scripts.OnUpdate and cursor.host.shown and not view.cast.shown)
assert(c.showGCD and not c.showTrail and not cursor.gcdActive, "sample mutated user or combat state")
cursor.config.gcdDetached, cursor.config.showDot = true, true
cursor:Refresh()
cursor:Disable()
assert(not cursor.dot.shown and not cursor.gcdHost.shown, "disable kept the dot or the circle")
assert(not cursor.host.shown and not cursor.host.scripts.OnUpdate and not cursor.gcd.shown
    and not cursor.trailHost.shown, "disable left an effect or cursor callback alive")
print("PASS cursor highlight shapes, dot, camera mode, own GCD circle, edge, per-part and combat rules", arg[2] or "Mainline")
