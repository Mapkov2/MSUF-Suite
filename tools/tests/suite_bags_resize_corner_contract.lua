-- "Keep the nearest corner in place on resize": the bag opens at its saved
-- place at its own size, and only a window the Suite laid out for that place
-- keeps its nearest corner when it changes size.
local root = assert(arg[1], "suite root required")
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local floor, abs = math.floor, math.abs
local PANEL, COMPACT = 2, 1
local FULL_HD, WIDE, SMALL = { 1920, 1080 }, { 1820, 1024 }, { 1366, 768 }

-- Different items lie in the first slots of the backpack and four 32 slot bags.
local function Fill(W, first, last)
    local index = 0
    for bag = 0, 4 do
        for slot = 1, W.sizes[bag] do
            index = index + 1
            if index >= first and index <= last then W.Put(bag, slot, index, 1) end
        end
    end
end

local restricted = {}
local function IsSecret(value) return rawequal(value, restricted) end
local function World(client, screen, items, config, protected)
    config.inventoryView, config.animationMode = config.inventoryView or 1, config.animationMode or 1
    if config.keepResizeCorner == nil then config.keepResizeCorner = true end
    local W = H.New(root, { client = client, isSecret = IsSecret, unprotectedBags = not protected, catalogPresentation = true,
        screenWidth = screen[1], screenHeight = screen[2], config = config })
    -- ContainerFrame.xml: movable, not clamped to the screen.
    W.CF:SetMovable(true)
    -- GetContainerScale shrinks the only open bag until it fits above the action bars; the offsets shrink with it.
    local pass = UpdateContainerFrameAnchors
    UpdateContainerFrameAnchors = function()
        local scale = 1
        while scale > .75 and (W.screenHeight - 85) / scale < W.CF:GetHeight() do scale = scale - .01 end
        W.nativeScale = math.max(scale, .75)
        pass()
    end
    -- ContainerFrameCombinedBagsMixin:OnShow lays the native grid out, too.
    local shown = W.CF.scripts.OnShow
    W.CF.scripts.OnShow = function(self)
        self:UpdateFrameSize()
        self:UpdateItemLayout()
        UpdateContainerFrameAnchors()
        if shown then shown(self) end
    end
    W.sizes[0], W.sizes[1], W.sizes[2], W.sizes[3], W.sizes[4] = 20, 32, 32, 32, 32
    for id = 1, 148 do W.Define(id, { name = "Item " .. id }) end
    Fill(W, 1, items)
    W.Apply()
    return W
end
local function Open(W) W.OpenBags() W.Settle() end
local function Close(W) W.CloseBags() W.Settle() end

local function Rect(W)
    local left, bottom, width, height = W.Rect(W.CF)
    return { left = left, bottom = bottom, right = left + width, top = bottom + height }
end
local function Text(r) return ("x %.0f to %.0f, y %.0f to %.0f"):format(r.left, r.right, r.bottom, r.top) end
local function Same(got, want, what)
    for _, edge in ipairs({ "left", "right", "bottom", "top" }) do
        assert(abs(got[edge] - want[edge]) < 1, ("%s: %s instead of %s"):format(what, Text(got), Text(want)))
    end
end
local function Edge(got, want, edge, what)
    assert(abs(got[edge] - want[edge]) < 1, ("%s: %s edge at %.0f instead of %.0f"):format(what, edge, got[edge], want[edge]))
end
-- The bottom right corner is what windowX and windowY save.
local function AtPlace(W, x, y, what)
    local r, scale = Rect(W), W.CF:GetEffectiveScale()
    assert(abs(r.right - W.screenWidth - x * scale) < 1 and abs(r.bottom - y * scale) < 1,
        ("%s: corner at %.0f / %.0f instead of %.0f / %.0f"):format(what, r.right - W.screenWidth, r.bottom, x * scale, y * scale))
end
local function Drag(W, x, y)
    local handle = W.M.windows[W.CF].dragHandle
    W.mouseX, W.mouseY = 900, 400
    handle.scripts.OnDragStart(handle)
    assert(W.M.dragWindow, "the drag did not start")
    W.mouseX, W.mouseY = 900 + x, 400 + y
    handle.scripts.OnDragStop(handle)
    W.Settle()
end
local function Rows(W) return W.P.InventoryView.geometry.rows end

local OPENINGS = {
    { "side panel", WIDE, 12, { windowPresentation = PANEL }, -700, 150 },
    { "compact window", WIDE, 12, { windowPresentation = COMPACT }, -700, 150 },
    { "small compact window near the top", WIDE, 12, { windowPresentation = COMPACT, hideEmptySlots = true }, -200, 550 },
    { "side panel in the top left corner", FULL_HD, 148, { windowPresentation = PANEL }, -1200, 440 },
}
local function OpeningConfig(case, keep, x, y)
    local config = { keepResizeCorner = keep, windowX = x, windowY = y, windowMoved = x and true or nil }
    for key, value in pairs(case[4]) do config[key] = value end
    return config
end

-- Returns the anchor passes of one opening.
local function Opening(client, case, keep)
    local what = client .. " " .. case[1] .. (keep and "" or ", option off")
    local W = World(client, case[2], case[3], OpeningConfig(case, keep))
    Open(W)
    Drag(W, case[5], case[6])
    local dropped, x, y, passes = Rect(W), W.config.windowX, W.config.windowY, nil
    for _ = 1, 2 do
        Close(W)
        local before = W.anchorPasses
        Open(W)
        passes = W.anchorPasses - before
        Same(Rect(W), dropped, what .. " opened where it was dropped")
    end
    assert(W.config.windowX == x and W.config.windowY == y, what .. ": opening changed the saved place")
    -- The first opening of a session has no earlier Suite size to take back.
    W = World(client, case[2], case[3], OpeningConfig(case, keep, x, y))
    Open(W)
    Same(Rect(W), dropped, what .. " after a login")
    return passes
end

local function ClosedChange(client)
    local W = World(client, FULL_HD, 148, { windowPresentation = PANEL, windowMoved = true, windowX = -100, windowY = 40 })
    Open(W) Close(W)
    W.S.SetMany("bags", { windowX = -600, windowY = 400 })
    Open(W)
    AtPlace(W, -600, 400, client .. " place changed while the bag was closed")
end

-- Blizzard scales its own bag to the screen height: the top edge is the nearest one in the default place.
local function DefaultPlace(client)
    local W = World(client, SMALL, 12, { windowPresentation = COMPACT })
    Open(W)
    local first, rows = Rect(W), Rows(W)
    assert(rows == 10 and first.bottom > first.top - W.screenHeight + 84, "the default place changed")
    for opening = 2, 6 do
        Close(W) Open(W)
        assert(Rows(W) == rows, ("%s opening %d shows %d rows instead of %d"):format(client, opening, Rows(W), rows))
        Same(Rect(W), first, client .. " default place")
    end
end

-- What the option is for: the open window keeps its nearest corner.
local function OpenResize(client, animation)
    local what = client .. " open window, animation " .. animation
    local W = World(client, FULL_HD, 148, { windowPresentation = PANEL, animationMode = animation, autoSizeWindow = false,
        inventoryRows = 8 })
    Open(W)
    Drag(W, -1200, 440)
    Close(W) Open(W)
    local before = Rect(W)
    W.S.SetMany("bags", { inventoryRows = 6, inventoryColumns = 10 })
    for _ = 1, 40 do
        W.Frame()
        local now = Rect(W)
        Edge(now, before, "top", what)
        Edge(now, before, "left", what)
    end
    local after = Rect(W)
    assert(after.right < before.right - 40 and after.bottom > before.bottom + 40, what .. ": the size did not change")
    -- The saved place counts again for the next opening.
    Close(W) Open(W)
    AtPlace(W, W.config.windowX, W.config.windowY, what .. ", next opening")
end

-- Held at its top edge the window grows down and has the room below it.
local function GrowDown(client, reopen, animation)
    local what = client .. (reopen and " reopened" or " dragged") .. " window near the top"
    local W = World(client, WIDE, 12, { windowPresentation = COMPACT, hideEmptySlots = true, animationMode = animation })
    Open(W)
    Drag(W, -200, 500)
    if reopen then Close(W) Open(W) end
    local before = Rect(W)
    assert(Rows(W) == 2 and W.screenHeight - before.top < before.bottom, "the window is not near the top")
    Fill(W, 13, 148)
    for bag = 1, 4 do W.Fire("BAG_UPDATE", bag) end
    W.BagChanged(0)
    W.Settle()
    Edge(Rect(W), before, "top", what)
    assert(Rows(W) == 10, ("%s: %d of 10 rows for a full bag"):format(what, Rows(W)))
    assert(Rect(W).bottom >= 0, what .. " left the screen")
    -- Fewer rows and back: the same height again.
    W.S.Set("bags", "inventoryRows", 5) W.Settle()
    W.S.Set("bags", "inventoryRows", 10) W.Settle()
    assert(Rows(W) == 10, what .. ": the rows did not come back")
    Edge(Rect(W), before, "top", what)
    -- A fight takes the window to its saved place, where only the room above it counts.
    W.EnterCombat() W.Settle()
    AtPlace(W, W.config.windowX, W.config.windowY, what .. " in a fight")
    assert(Rect(W).top <= W.screenHeight, what .. ": the title left the screen in a fight")
end

-- A new width alone also gives the window its room below.
local function Wider(client)
    local W = World(client, WIDE, 148, { windowPresentation = COMPACT, windowMoved = true, windowX = -200, windowY = 585,
        inventoryColumns = 16 })
    Open(W)
    local before = Rect(W)
    assert(Rows(W) == 5, "the room above the saved place changed")
    W.S.Set("bags", "inventoryColumns", 18) W.Settle()
    Edge(Rect(W), before, "top", client .. " wider window")
    assert(Rows(W) == 10, ("%s wider window: %d of 10 rows"):format(client, Rows(W)))
end

-- The side panel has more rows than fit above or below a held corner: it slides back into the screen.
local function PanelStays(client, x, y, edge)
    local what = client .. " side panel held at the " .. edge
    local W = World(client, FULL_HD, 148, { windowPresentation = PANEL, windowMoved = true, windowX = x, windowY = y,
        inventoryRows = 4, inventoryColumns = 8, autoSizeWindow = false })
    Open(W)
    local before = Rect(W)
    W.S.SetMany("bags", { inventoryRows = 16, inventoryColumns = 20 }) W.Settle()
    local after = Rect(W)
    assert(Rows(W) == 16 and after.left >= -1 and after.right <= W.screenWidth + 1 and after.bottom >= -1
        and after.top <= W.screenHeight + 1, what .. ": " .. Text(after))
    -- Back at its first size it stands in its corner again.
    W.S.SetMany("bags", { inventoryRows = 4, inventoryColumns = 8 }) W.Settle()
    Same(Rect(W), before, what .. ", first size again")
end

-- Rows measured for the room below the held top edge do not count in a fight, not even at the first size again.
local function FightRoom(client)
    local what = client .. " window near the top in a fight"
    local W = World(client, WIDE, 12, { windowPresentation = COMPACT, hideEmptySlots = true })
    Open(W)
    Drag(W, -200, 500)
    local dropped = Rect(W)
    local function Items(count)
        W.items = {}
        Fill(W, 1, count)
        for bag = 0, 4 do W.BagChanged(bag) end
        W.Settle()
    end
    Items(148)
    assert(Rows(W) == 10, "the window did not grow down")
    Items(12) Items(11)
    Same(Rect(W), dropped, what .. ", items sold")
    W.EnterCombat() W.Settle()
    Items(148)
    Edge(Rect(W), dropped, "bottom", what)
    assert(Rows(W) > 2 and Rect(W).top <= W.screenHeight, ("%s: %s after loot"):format(what, Text(Rect(W))))
end

-- A place that changes together with the size wins over the corner of the old size.
local function NewPlace(client, presentation)
    local what = client .. " presentation " .. presentation
    local W = World(client, WIDE, 148, { windowPresentation = presentation, windowMoved = true, windowX = -200, windowY = 60,
        inventoryRows = 9 })
    Open(W)
    W.NS.DB = {}
    W.S.SetMany("bags", { windowX = -900, windowY = 500, inventoryRows = 5, inventoryColumns = 9 })
    W.Settle()
    AtPlace(W, -900, 500, what .. ", profile switched with the bag open")
    -- Undo after sizing with the grip restores both as well.
    W.S.SetMany("bags", { windowX = -1000, windowY = 420, inventoryRows = 6, inventoryColumns = 8 })
    W.Settle()
    AtPlace(W, -1000, 420, what .. ", place and size changed at once")
    -- From here the window keeps its corner again.
    local before = Rect(W)
    assert(W.screenHeight - before.top < before.bottom and before.left < W.screenWidth - before.right, "not the top left corner")
    W.S.Set("bags", "inventoryRows", 5) W.Settle()
    Edge(Rect(W), before, "top", what .. ", next size")
    Edge(Rect(W), before, "left", what .. ", next size")
end

-- The combat layout has a size of its own.
local function Combat(client)
    local W = World(client, WIDE, 148, { windowPresentation = PANEL, windowMoved = true, windowX = -900, windowY = 440,
        inventoryRows = 6 }, true)
    Open(W)
    local before = Rect(W)
    W.EnterCombat()
    assert(W.P.InventoryView.layout == "combat", "no combat layout")
    W.Settle()
    W.LeaveCombat()
    W.Settle()
    assert(W.P.InventoryView.layout == "suite", "no Suite layout after the fight")
    Same(Rect(W), before, client .. " after a fight")
end

-- ContainerFrameCombinedBagsMixin:OnTokenWatchChanged with the bag open.
local function Currencies(client)
    local W = World(client, FULL_HD, 148, { windowPresentation = PANEL })
    Open(W)
    Drag(W, -900, 440)
    local before = Rect(W)
    W.Native(function()
        W.CF:UpdateFrameSize()
        W.CF:UpdateItemLayout()
        UpdateContainerFrameAnchors()
    end)
    W.Settle()
    Same(Rect(W), before, client .. " after the tracked currencies changed")
    W.S.Set("bags", "inventoryRows", 6) W.Settle()
    Edge(Rect(W), before, "top", client .. " size after the tracked currencies changed")
end

-- Another screen: the old size at the saved place is not worth keeping either.
local function Screen(client)
    local W = World(client, FULL_HD, 148, { windowPresentation = COMPACT, windowMoved = true, windowX = -500, windowY = 380,
        inventoryRows = 12 })
    Open(W)
    W.screenWidth, W.screenHeight = 1366, 768
    W.UIParent.width, W.UIParent.height = 1366, 768
    W.Fire("UI_SCALE_CHANGED")
    W.Settle()
    AtPlace(W, -500, 380, client .. " on a smaller screen")
    assert(Rect(W).top <= W.screenHeight, client .. ": the title left the smaller screen")
    -- The client also sends this event without another size.
    W.S.SetMany("bags", { windowX = -700, windowY = 150, inventoryRows = 6 }) W.Settle()
    W.Fire("DISPLAY_SIZE_CHANGED") W.Settle()
    local before = Rect(W)
    assert(before.left < W.screenWidth - before.right, "the window is not near the left edge")
    W.S.Set("bags", "inventoryColumns", 17) W.Settle()
    Edge(Rect(W), before, "left", client .. " next size after a screen event")
end

-- Side panel and compact window have their own place and scale: the old size at the new place gives no corner.
local function Presentation(client)
    local want
    for _, keep in ipairs({ false, true }) do
        local what = client .. " side panel made compact" .. (keep and "" or ", option off")
        local W = World(client, SMALL, 148, { windowPresentation = PANEL, windowScale = 1.25, keepResizeCorner = keep })
        Open(W)
        local panel = Rect(W)
        W.S.Set("bags", "windowPresentation", COMPACT) W.Settle()
        W.BagChanged(0) W.Settle()
        local after = Rect(W)
        assert(after.top <= W.screenHeight, what .. ": the title left the screen, " .. Text(after))
        want = want or after
        Same(after, want, what)
        W.S.Set("bags", "windowPresentation", PANEL) W.Settle()
        Same(Rect(W), panel, what .. ", side panel again")
    end
end

-- A window that touches the top of the screen keeps that edge.
local function AtTheTop(client)
    local W = World(client, FULL_HD, 148, { windowPresentation = PANEL, windowScale = 1.07, autoSizeWindow = false,
        inventoryRows = 8 })
    Open(W)
    Drag(W, -1200, 900)
    assert(abs(Rect(W).top - W.screenHeight) < 1, "the window is not at the top of the screen")
    W.S.Set("bags", "inventoryRows", 6) W.Settle()
    assert(abs(Rect(W).top - W.screenHeight) < 1, client .. " window at the top of the screen: " .. Text(Rect(W)))
end

-- The first opening of a session measures at Blizzard's scale for its own larger grid, which can be too many
-- rows. A window that reaches above the screen shrinks at its saved place and does not keep its top edge.
local function FirstUpdate(client)
    local what = client .. " first bag update"
    local W = World(client, SMALL, 148, { windowPresentation = COMPACT, windowMoved = true, windowX = -300, windowY = 130,
        inventoryRows = 14 })
    Open(W)
    W.BagChanged(0) W.Settle()
    assert(Rect(W).top <= W.screenHeight, what .. ": the title stayed above the screen, " .. Text(Rect(W)))
    AtPlace(W, -300, 130, what)
    local before = Rect(W)
    Close(W) Open(W)
    Same(Rect(W), before, what .. ", next opening")
end

local function HeldPresentation(client)
    local W = World(client, FULL_HD, 148, { windowPresentation = COMPACT, autoSizeWindow = false, inventoryRows = 8 })
    Open(W)
    Drag(W, -1100, 400)
    Close(W)
    Open(W)
    assert(W.S.Set("bags", "inventoryRows", 5))
    W.Settle()
    assert(W.M.resizeCorner, "resize did not pick a compact corner")
    assert(W.S.Set("bags", "windowPresentation", PANEL))
    W.Settle()
    assert(not W.M.resizeCorner, "panel kept the compact corner")
    local opened = Rect(W)
    Close(W)
    Open(W)
    Same(Rect(W), opened, client .. " panel after compact resize")
    assert(W.S.Set("bags", "inventoryRows", 6))
    W.Settle()
    assert(W.M.resizeCorner, "no held side panel")
    local scale = UIParent.GetEffectiveScale
    UIParent.GetEffectiveScale = function() return restricted end
    W.M:ApplyWindowLayout()
    UIParent.GetEffectiveScale = scale
    W.M:ApplyWindowLayout()
    assert(W.M.resizeCorner, "a temporarily unreadable scale lost the corner")
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    HeldPresentation(client)
    for _, case in ipairs(OPENINGS) do
        assert(Opening(client, case, false) == Opening(client, case, true), "the option adds a layout pass to an opening")
    end
    ClosedChange(client)
    DefaultPlace(client)
    OpenResize(client, 1)
    OpenResize(client, 3)
    GrowDown(client, false, 3)
    GrowDown(client, true, 1)
    Wider(client)
    PanelStays(client, -550, 370, "bottom right")
    PanelStays(client, -1000, 390, "top left")
    FightRoom(client)
    NewPlace(client, PANEL)
    NewPlace(client, COMPACT)
    Combat(client)
    Currencies(client)
    Screen(client)
    Presentation(client)
    AtTheTop(client)
    FirstUpdate(client)
end
print("Bags nearest corner: opening, open resize, room, place, combat, currencies, screen, presentation passed")
