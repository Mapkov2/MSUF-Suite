-- A side grip in a preview sizes the side it drags and leaves the other size as it is stored. On the real menu pages of
-- MSUF 8.0, both clients, through the grips' own scripts:
--   * a stored 0 stays automatic (the chat's input line, a nameplate's cast bar and detached power bar);
--   * a size of the player's own next to the look's value is not pulled to it (a data bar, a nameplate's health bar);
--   * the value tag names only the size that changes;
--   * a corner grip still writes both sizes;
--   * the chat window: its first resize turns the size lock on, so it stores both drawn sizes; once locked, one.
--   * one value around both sides (the minimap's background plate) still follows every side grip.
-- usage: lua suite_preview_side_grip_contract.lua <root>
local root = assert(arg[1]):gsub("\\", "/")
local HOST = root .. "/../MidnightSimpleUnitFrames-8.0"
local wrong, checks = {}, 0

-- At the tracker width limit, Alt changes the warning color alone.
local function TrackerLimit(F, Drawn, Check)
    local P, env = F.P, F.env
    local config = P.S.Config("objectives")
    config.enabled, config.width = true, 310
    local layer = Drawn(env.CreateFrame("Frame", nil, env.UIParent), 600, 300)
    local tracker = Drawn(env.CreateFrame("Frame", nil, layer), 310, 100)
    tracker:SetPoint("TOPRIGHT", layer, "TOPRIGHT")
    tracker.entry = P.HUDPreviewMeta.Handles("objectives").tracker
    local grips = P.HUDPreviewGeometry.New({ module = "objectives", layer = layer }).grips
    assert(grips:Attach(tracker))
    local grip
    for _, button in ipairs(grips.grips) do if button.point == "LEFT" then grip = button end end
    assert(grip and grip:IsShown())
    local x, alt = 400, false
    env.GetCursorPosition = function() return x, 100 end
    env.IsMouseButtonDown = function() return true end
    env.IsAltKeyDown = function() return alt end
    local tag, colors, measures = grips.tag, 0, 0
    local label, r, g, b, a = tag.text
    local width = label.GetStringWidth
    function label:GetStringWidth()
        measures = measures + 1
        return width(self)
    end
    function label:SetTextColor(red, green, blue, alpha)
        colors, r, g, b, a = colors + 1, red, green, blue, alpha
    end
    grip:GetScript("OnMouseDown")(grip, "LeftButton")
    x = 150
    local tick = grip:GetScript("OnUpdate")
    tick(grip, .02)
    local point, parent, anchor, dx, dy = tag:GetPoint()
    local normal = P.T.colors.text
    local function Verify(free, changes)
        local color = free and normal or { 1, .72, .25, 1 }
        Check(r == color[1] and g == color[2] and b == color[3] and a == (color[4] or 1), "wrong tracker limit color")
        Check(colors == changes and measures == 0, "tracker limit repainted an unchanged label")
        local p, owner, relative, xOffset, yOffset = tag:GetPoint()
        Check(point and p == point and parent == grip and owner == grip and relative == anchor and dx == xOffset and dy == yOffset,
            "tracker limit moved the tag")
        Check(tag:IsShown() and tracker:GetWidth() == 520 and label:GetText() == P.Tr("W %d"):format(520), "wrong tracker limit label")
    end
    assert(colors > 0 and measures > 0)
    colors, measures = 0, 0
    Verify(false, 0)
    for _, free in ipairs({ true, false }) do
        alt = free
        tick(grip, .02)
        Verify(free, 1)
        colors = 0
        tick(grip, .02)
        Verify(free, 0)
    end
    grips:Cancel()
    Check(not tag:IsShown() and not grip:GetScript("OnUpdate") and config.width == 310, "tracker cancel did not restore")
end

local function Client(flavor)
    arg = { root, flavor, HOST, "fixture" }
    local F = dofile(root .. "/tools/tests/suite_menu_geometry_contract.lua")
    local M, P, mw, env = F.M, F.P, F.mw, F.env
    local function Check(ok, message)
        checks = checks + 1
        if not ok then wrong[#wrong + 1] = flavor .. ": " .. message end
    end
    local function Open(page)
        assert(M.SelectPage(page), page .. " did not open")
        mw:RunTimers(1000)
    end
    local x, y, held = 400, 300, false
    env.GetCursorPosition = function() return x, y end
    env.IsMouseButtonDown = function() return held end
    env.IsAltKeyDown = function() return false end
    -- The fixture lays out no anchors: an element gets the rectangle the client draws it with.
    local function Drawn(handle, width, height)
        handle:SetSize(width, height)
        handle.GetRect = function(self) return 0, 0, self:GetWidth(), self:GetHeight() end
        handle.GetEffectiveScale = function() return 1 end
        return handle
    end
    -- Presses a grip, pulls it by dx, dy (a side grip drifts a little on the way) and lets go; returns the last value tag.
    local function Pull(grips, point, dx, dy)
        local grip
        for _, candidate in ipairs(grips.grips) do if candidate.point == point then grip = candidate end end
        assert(grip and grip:IsShown(), "no " .. point .. " grip")
        x, y, held = 400, 300, true
        grip:GetScript("OnMouseDown")(grip, "LeftButton")
        for _, step in ipairs({ .5, 1 }) do
            x, y = 400 + (dx ~= 0 and dx * step or 3 * step), 300 + (dy ~= 0 and dy * step or 3 * step)
            grip:GetScript("OnUpdate")(grip, .02)
        end
        local tag = grips.tag.text:GetText()
        held = false
        grip:GetScript("OnMouseUp")(grip, "LeftButton")
        return tag
    end
    -- One gesture from the settings `start`: the stored values afterwards and, when given, the tag.
    local function Gesture(name, id, start, attach, move, expected, text)
        assert(P.S.SetMany(id, start))
        mw:RunTimers(200)
        local tag = Pull(attach(), unpack(move))
        for key, value in pairs(expected) do
            Check(P.Get(id, key) == value, ("%s, %s grip: %s is %s, not %s"):format(name, move[1], key,
                tostring(P.Get(id, key)), tostring(value)))
        end
        if text then Check(tag == text, ("%s, %s grip: the tag says %s, not %s"):format(name, move[1], tostring(tag), text)) end
    end

    -- Chat: 0 is the chat's width and Blizzard's height; the window follows Blizzard's size until it is locked.
    Open("suite_chat")
    local mod = P.EditorRegistry.Modules().chat
    mod.adapter.SetHomesTab(mod.nav.ui, "chat")
    mw:RunTimers(200)
    local chat = assert(P.ChatEditorPreview.Current(), "the Chat page has no preview")
    local function Element(target, key, width, height)
        return function()
            assert(mod.adapter.SelectInPreview(target, key))
            assert(chat.grips:Attach(Drawn(chat.targets[target], width, height)), target .. " has no grips")
            return chat.grips
        end
    end
    local input, auto = Element("input", "inputHeight", 420, 32), { enabled = true, inputWidth = 0, inputHeight = 0, inputTop = false }
    Gesture("input line", "chat", auto, input, { "BOTTOM", 0, -12 }, { inputWidth = 0, inputHeight = 44 }, P.Tr("H %d"):format(44))
    Gesture("input line", "chat", auto, input, { "RIGHT", 40, 0 }, { inputWidth = 460, inputHeight = 0 }, P.Tr("W %d"):format(460))
    Gesture("input line", "chat", auto, input, { "BOTTOMRIGHT", 40, -12 }, { inputWidth = 460, inputHeight = 44 },
        P.Tr("W %d \194\183 H %d", true):format(460, 44))
    local window = Element("window", "windowWidth", 500, 240)
    Gesture("unlocked window", "chat", { lockWindowSize = false, windowWidth = 420, windowHeight = 180 }, window, { "RIGHT", 30, 0 },
        { lockWindowSize = true, windowWidth = 530, windowHeight = 240 })
    Gesture("locked window", "chat", { lockWindowSize = true, windowWidth = 500, windowHeight = 240 }, window, { "TOP", 0, 20 },
        { lockWindowSize = true, windowWidth = 500, windowHeight = 260 })

    -- Nameplates: the cast bar's 0 is the automatic height, the detached power bar's the health bar's width.
    Open("suite_nameplates")
    local ui = P.EditorRegistry.Modules().nameplates.nav.ui
    local function Bar(key, width, height)
        return function()
            local handle = assert(ui.kit.entries[key], "no " .. key .. " in the preview").region
            ui:Select(handle)
            assert(ui.grips:Attach(Drawn(handle, width, height)), key .. " has no grips")
            return ui.grips
        end
    end
    local function Look(key) return assert(tonumber(P.NameplatesSettingRows.LookValue(key)), "the look has no " .. key) end
    local cast, castAuto = Bar("enemy.Cast", 120, 20), { enemyCastWidthMode = 1, enemyCastWidthDelta = 0, enemyCastHeight = 0 }
    Gesture("cast bar", "nameplates", castAuto, cast, { "RIGHT", 40, 0 }, { enemyCastHeight = 0 })
    Check(P.Get("nameplates", "enemyCastWidthDelta") > 0, "the cast bar's right grip did not size its width")
    Gesture("cast bar", "nameplates", castAuto, cast, { "BOTTOM", 0, -8 }, { enemyCastWidthDelta = 0 })
    Check(P.Get("nameplates", "enemyCastHeight") > 20, "the cast bar's bottom grip did not size its height")
    Gesture("cast bar", "nameplates", castAuto, cast, { "BOTTOMRIGHT", 40, -6 }, { enemyCastHeight = 26 })
    Gesture("detached power bar", "nameplates", { enemyPowerEnabled = true, enemyPowerDetached = true, enemyPowerDetachedWidth = 0,
        enemyPowerDetachedHeight = 20 }, Bar("enemy.Power", 120, 20), { "BOTTOM", 0, -30 }, { enemyPowerDetachedWidth = 0 })
    local ownHeight = Look("enemyHealthHeightDelta") + 2
    Gesture("health bar", "nameplates", { enemyHealthWidthDelta = 0, enemyHealthHeightDelta = ownHeight },
        Bar("enemy.Health", 120, 24), { "LEFT", -40, 0 }, { enemyHealthHeightDelta = ownHeight })

    -- Data texts: a bar whose height is 2 px off the look's.
    Open("suite_dataTexts")
    mod = P.EditorRegistry.Modules().dataTexts
    assert(P.S.SetMany("dataTexts", { bar2Enabled = true, bar2Slot1 = P.Suite.DataTextSourceIndex.clock, bar2Vertical = false,
        bar2FullScreen = false }))
    mod.adapter.SetScope("bar2")
    mw:RunTimers(200)
    local lookHeight = assert(tonumber(P.EditorShell.Module("dataTexts").rows.LookValue("bar2Height")), "the look has no bar height")
    local function DataBar()
        mod.nav.SelectPart(nil)
        mw:RunTimers(200)
        return mod.nav.ui.dataTextGrips
    end
    local own = { bar2Width = 500, bar2Height = lookHeight + 2 }
    Gesture("data bar", "dataTexts", own, DataBar, { "RIGHT", 60, 0 }, { bar2Height = lookHeight + 2 })
    Check(P.Get("dataTexts", "bar2Width") > 500, "the data bar's right grip did not size its width")
    Gesture("data bar", "dataTexts", own, DataBar, { "BOTTOM", 0, -20 }, { bar2Width = 500 })
    Check(P.Get("dataTexts", "bar2Height") > lookHeight + 2, "the data bar's bottom grip did not size its height")

    -- Minimap: the space around the map is one value for both sides.
    Open("suite_minimap")
    local map = assert(M.cache.suite_minimap.context.minimapPreview, "the Minimap page has no preview")
    local function Plate()
        for _, handle in ipairs(map.handles) do
            if handle.previewKey == "plate" then
                map.SelectElement(handle)
                assert(map.tools.grips:Attach(Drawn(handle, map.art.width + 8, map.art.height + 8)), "the plate has no grips")
                return map.tools.grips
            end
        end
    end
    for point, move in pairs({ RIGHT = { "RIGHT", 6, 0 }, TOP = { "TOP", 0, 6 } }) do
        Gesture("background plate", "minimap", { styleBackdrop = true, styleBackdropPadding = 4 }, Plate, move, {})
        Check(P.Get("minimap", "styleBackdropPadding") > 4, "the background plate's " .. point .. " grip did not size its space")
    end
    TrackerLimit(F, Drawn, Check)
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do Client(flavor) end
assert(#wrong == 0, "side grips:\n  " .. table.concat(wrong, "\n  "))
print(("PASS side grips size one side on both clients (%d checks)"):format(checks))
