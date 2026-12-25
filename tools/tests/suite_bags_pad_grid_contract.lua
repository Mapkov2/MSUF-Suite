-- WoW Forever's Gamepad UI: a D-pad step from an item leads to the item beside
-- it in the native grid, irrespective of the selected mouse layout. The fixture follows
-- Blizzard_GamepadSmartNavigation (SmartNavigation.lua, Utility.lua,
-- SecureHelper.lua), FrameControlsManager.lua and ContainerFrame.lua of 1.60.2:
-- the combined bag is walked as a strict grid of equal columns, set again with
-- every opening.
local root = assert(arg[1], "suite root")
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local COLUMNS, CELL, CONTAINERS = 10, 37 + 5, 7
local STEP = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
local BUTTON = { Button = true, ItemButton = true, DropdownButton = true, CheckButton = true, EditBox = true }

------------------------------------------------------------------ rectangles
-- The harness reads one anchor; strips and fields stretch between two.
local EDGE = { TOPLEFT = { 0, 1 }, TOP = { .5, 1 }, TOPRIGHT = { 1, 1 }, LEFT = { 0, .5 }, CENTER = { .5, .5 },
    RIGHT = { 1, .5 }, BOTTOMLEFT = { 0, 0 }, BOTTOM = { .5, 0 }, BOTTOMRIGHT = { 1, 0 } }
local function Span(at, size)
    if at[0] and at[1] then return at[0], at[1] - at[0] end
    if at[0] then return at[0], size end
    if at[1] then return at[1] - size, size end
    return at[.5] - size / 2, size
end
local function Rect(W, frame)
    if frame == UIParent then return 0, 0, W.screenWidth, W.screenHeight end
    if #frame.points == 0 then return nil end
    local scale, x, y = frame:GetEffectiveScale(), {}, {}
    for _, p in ipairs(frame.points) do
        local l, b, w, h = Rect(W, p[2])
        if not l then return nil end
        x[EDGE[p[1]][1]] = l + w * EDGE[p[3]][1] + p[4] * scale
        y[EDGE[p[1]][2]] = b + h * EDGE[p[3]][2] + p[5] * scale
    end
    local l, w = Span(x, frame.width * scale)
    local b, h = Span(y, frame.height * scale)
    return l, b, w, h
end

------------------------------------------------------------------ Blizzard_GamepadSmartNavigation
local function Navigation(W)
    local nav, panels = { blocked = {}, asked = 0 }, {}
    -- SecureHelper: addon calls pass outside of combat only, else the player
    -- reads "Interface action failed because of an AddOn".
    local function Allowed(what)
        if W.secure then return true end
        if not what:find("Ignore", 1, true) then nav.asked = nav.asked + 1 end
        if not (W.combat or W.fighting) then return true end
        nav.blocked[#nav.blocked + 1] = what
        return false
    end
    local function Mark(frame, value, what)
        assert(frame, what .. " without a frame")
        if Allowed(what) then frame.smartNavigationIgnored = value end
    end
    function SmartNavigation_MarkFrameIgnored(frame) Mark(frame, true, "MarkFrameIgnored") end
    function SmartNavigation_ClearIgnoreStatus(frame) Mark(frame, nil, "ClearIgnoreStatus") end
    local function Ignored(frame)
        while frame do
            if frame.smartNavigationIgnored then return true end
            frame = frame.parent
        end
        return false
    end
    local function Valid(button)
        if Ignored(button) or not button:IsVisible() then return false end
        local l, b, w, h = Rect(W, button)
        if not l then return false end
        return true, l + w / 2, b + h / 2
    end
    nav.Valid = Valid
    local function Find(frame, found, top)
        if not top and (BUTTON[frame.kind] or frame.scripts.OnMouseUp or frame.scripts.OnMouseDown) then
            found[#found + 1] = frame
        end
        for _, child in ipairs({ frame:GetChildren() }) do Find(child, found) end
        return found
    end
    local function UpdateGrid(info)
        info.grid, info.edges = {}, {}
        if not info.useGrid then return end
        local sorted, lastX, column = {}, nil, nil
        for _, button in ipairs(info.buttons) do
            local ok, x, y = Valid(button)
            if ok and not button.smartNavigationIgnoreGrid then sorted[#sorted + 1] = { button = button, x = x, y = y } end
        end
        table.sort(sorted, function(a, b)
            if a.x == b.x then return a.y > b.y end
            return a.x < b.x
        end)
        for _, cell in ipairs(sorted) do
            if lastX ~= cell.x then
                column = {}
                info.grid[#info.grid + 1] = column
            end
            column[#column + 1], lastX = cell.button, cell.x
        end
        for x, cells in ipairs(info.grid) do
            for row = 1, #cells do
                info.edges[row] = info.edges[row] or { first = x }
                info.edges[row].last = x
            end
        end
    end
    -- A new panel hears SmartNavPanelInfoAdded, which sets the grid.
    function nav:GetPanelInfo(frame, found)
        if not panels[frame] and not found then
            assert(W.S.GamepadUI(), "SmartNavPanelInfoAdded called outside gamepad mode!")
            panels[frame] = { buttons = {}, useGrid = true, grid = {}, edges = {} }
        end
        return panels[frame]
    end
    function nav:RefreshButtonGroups(frame)
        if not Allowed("RefreshButtonGroups") then return end
        local info = nav:GetPanelInfo(frame)
        info.buttons = Find(frame, {}, true)
        UpdateGrid(info)
    end
    function nav:SetUseGridNavigation(frame, use)
        if not Allowed("SetUseGridNavigation") or not panels[frame] then return end
        panels[frame].useGrid = use
        UpdateGrid(panels[frame])
    end
    function nav.Open(frame)
        nav:RefreshButtonGroups(frame)
        nav.first = not Ignored(GamepadBagBar:GetBagButton(0))
    end
    function nav.Close(frame) panels[frame] = nil end
    function nav.Grid(frame) return panels[frame] and panels[frame].useGrid end

    -- GetButtonInDirectionGrid; rows count from the bottom (gridHeightCompensate).
    local function GridStep(info, from, name)
        local grid, step, cx, cy = info.grid, STEP[name], 1, 1
        for x, column in ipairs(grid) do
            for y, button in ipairs(column) do
                if button == from then cx, cy = x, y end
            end
        end
        local function Clamp(value, high) return math.max(1, math.min(high, value)) end
        local nx = cx + step[1]
        local ny = cy - step[2] + #grid[Clamp(nx, #grid)] - #grid[cx]
        local button = grid[nx] and grid[nx][ny]
        if not button then
            local edges = info.edges[#grid[cx] - cy + 1]
            if name == "UP" then
                nx, ny = cx, #grid[cx]
            elseif name == "DOWN" then
                nx, ny = cx, 1
            else
                nx = name == "RIGHT" and edges.first or edges.last
                ny = cy + #grid[nx] - #grid[cx]
            end
            button = grid[nx][Clamp(ny, #grid[nx])]
        end
        return button or from
    end
    function nav.Press(frame, from, name)
        local info = assert(panels[frame], "the pad does not know the bag window")
        assert(info.useGrid, "the native pad grid was replaced")
        return GridStep(info, from, name)
    end
    return nav
end

------------------------------------------------------------------ the pad's side of the bag window
-- One button per bag stands among the items (GamepadBagBar, UpdateItemLayout);
-- the client hides its sort button and X and keeps its own controls out.
local function GamepadUI(W, nav, clientFirst)
    local frame, pad = W.CF, { on = true }
    W.S.GamepadUI = function() return pad.on end
    W.Native(function()
        frame.SmartNavigationCloseHandler = ToggleBackpack_Combined
        W.closeHandler = frame.SmartNavigationCloseHandler
        local bar = CreateFrame("Frame", "GamepadBagBar", frame)
        bar:SetSize(215, 50)
        bar.buttons = {}
        for bag = 0, 5 do
            local button = CreateFrame("ItemButton", nil, bar)
            button:SetSize(37, 37)
            button.isBag, button.bag = 1, bag
            function button:GetBagID() return self.bag end
            function button:GetID() return 0 end
            bar.buttons[bag] = button
        end
        function bar:GetBagButton(bag) return self.buttons[bag] end
    end)
    local function Before(a, b)
        if a:GetBagID() ~= b:GetBagID() then return a:GetBagID() > b:GetBagID() end
        if a.isBag ~= b.isBag then return b.isBag ~= nil end
        return a:GetID() > b:GetID()
    end
    function frame:UpdateItemLayout()
        local cells = {}
        for _, button in self:EnumerateValidItems() do cells[#cells + 1] = button end
        for bag = 0, 5 do cells[#cells + 1] = GamepadBagBar:GetBagButton(bag) end
        table.sort(cells, Before)
        for i, button in ipairs(cells) do
            local row, column = math.floor((i - 1) / COLUMNS), (i - 1) % COLUMNS
            button:ClearAllPoints()
            button:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -8 - column * CELL, 28 + row * CELL)
        end
    end
    function frame:UpdateFrameSize()
        local rows = math.ceil((self:GetBagSize() + CONTAINERS) / COLUMNS)
        self:SetSize(COLUMNS * 37 + (COLUMNS - 1) * 5 + 15, rows * 37 + (rows - 1) * 5 + 63 + 28)
    end
    -- ContainerFrame.xml 8, 205, 311, 323
    W.backpackRouter.smartNavigationIgnored = true
    frame.MoneyFrame.smartNavigationIgnored = true
    BagItemSearchBox.smartNavigationIgnored = true
    frame.PortraitButton.smartNavigationIgnoreGrid = true
    BagItemAutoSortButton.shown, frame.CloseButton.shown = false, false
    -- ContainerFrame.OpenBag registers the panel, then the frame lays itself out;
    -- RunNextFrame reads the buttons again, before or after the Suite's own pass.
    -- Closed while another window has the focus, the bag does not take it with its
    -- next OnShow, and that registers no panel.
    local shown, hidden, held = frame.scripts.OnShow, frame.scripts.OnHide, nil
    frame.scripts.OnShow = function(self)
        shown(self)
        if pad.on and held ~= false then nav.Open(self) end
        held = nil
        self:UpdateFrameSize()
        self:UpdateItemLayout()
        UpdateContainerFrameAnchors()
        if not pad.on then return end
        local function Refresh() W.Native(function() if self:IsShown() then nav:RefreshButtonGroups(self) end end) end
        if clientFirst then table.insert(W.timers, 1, Refresh) else C_Timer.After(0, Refresh) end
    end
    frame.scripts.OnHide = function(self)
        held = not pad.other
        nav.Close(self)
        hidden(self)
    end
    -- ContainerFrame_GenerateFrame ends with Update, whose UpdateSearchBox reads the
    -- buttons. Alt+Z and films only run the scripts: IsShown stays true.
    local open = W.OpenBags
    function W.OpenBags()
        open()
        if pad.on then W.Native(nav.RefreshButtonGroups, nav, frame) end
    end
    function pad.Interface(visible)
        UIParent.shown = visible
        W.Native(function() frame.scripts[visible and "OnShow" or "OnHide"](frame) end)
        W.Settle()
    end
    return pad
end

local function New(config, clientFirst)
    local W = H.New(root, { client = "Forever", catalogPresentation = true, unprotectedBags = true, config = config,
        screenWidth = 1600, screenHeight = 900 })
    W.sizes[0], W.sizes[1], W.sizes[2], W.sizes[3], W.sizes[4], W.sizes[5] = 16, 14, 14, 0, 0, 0
    for bag = 0, 2 do
        for slot = 1, W.sizes[bag] do
            local id = 1000 + bag * 100 + slot
            W.Define(id, { name = "Thing " .. id, class = ({ 0, 2, 4, 7, 15 })[id % 5 + 1] })
            W.Put(bag, slot, id, 1)
        end
    end
    local nav = Navigation(W)
    SmartNavigation = nav
    return W, nav, GamepadUI(W, nav, clientFirst)
end

-- Every press toward an item right beside this one must land on it.
local function Check(W, nav, name)
    assert(#W.errors == 0 and #W.taint == 0 and #W.combatLayout == 0, W.errors[1] or W.taint[1] or W.combatLayout[1])
    assert(#nav.blocked == 0, name .. ": the client refused " .. tostring(nav.blocked[1]) .. " in combat")
    assert(nav.Grid(W.CF) and not W.P.InventoryView.active, name .. ": lost the native gamepad layout")
    assert(W.CF.SmartNavigationCloseHandler == W.closeHandler, name .. ": close binding was replaced")
    for bag = 0, 5 do
        assert(nav.Valid(GamepadBagBar:GetBagButton(bag)), name .. ": a shoulder target became inaccessible")
    end
    local grip = W.P.BagResize.scaleGrip
    if grip and grip:IsVisible() then
        assert(not nav.Valid(grip), name .. ": the pad can select the mouse resize grip")
    end
    local items = {}
    for _, button in W.CF:EnumerateValidItems() do
        local ok, x, y = nav.Valid(button)
        if ok then
            local _, _, w = Rect(W, button)
            items[#items + 1] = { button = button, x = x, y = y, w = w }
        end
    end
    local presses, wrong = { 0, 0 }, { 0, 0 }
    for _, a in ipairs(items) do
        for direction, step in pairs(STEP) do
            local axis, best, distance = step[1] ~= 0 and 1 or 2, nil, nil
            for _, b in ipairs(items) do
                local dx, dy = b.x - a.x, b.y - a.y
                local along = dx * step[1] + dy * step[2]
                if along > 1 and math.abs(axis == 1 and dy or dx) < 1 and (not distance or along < distance) then
                    best, distance = b.button, along
                end
            end
            if best and distance < 1.5 * a.w then
                presses[axis] = presses[axis] + 1
                if nav.Press(W.CF, a.button, direction) ~= best then wrong[axis] = wrong[axis] + 1 end
            end
        end
    end
    assert(presses[1] + presses[2] > 10, name .. ": no neighbouring items to test")
    assert(wrong[1] + wrong[2] == 0, ("%s: %d of %d steps left/right and %d of %d steps up/down miss the item beside"):format(
        name, wrong[1], presses[1], wrong[2], presses[2]))
end

local function Set(W, key, value)
    assert(W.S.Set("bags", key, value))
    W.Settle()
end
local function Open(W)
    W.OpenBags()
    W.Settle()
end
local VIEW = { ALL = 1, BAG = 2, CATEGORIES = 3, BLIZZARD = 4, ONE = 5 }

-- Blizzard's own window works in this model.
do
    local W, nav = New({})
    Open(W)
    Check(W, nav, "Bags module off")
end

-- All saved mouse layouts use the native grid on the pad, regardless of opening order.
for _, clientFirst in ipairs({ false, true }) do
    for _, case in ipairs({ { "All items", {} }, { "compact window", { windowPresentation = 1 } },
        { "By bag", { inventoryView = VIEW.BAG } }, { "Categories", { inventoryView = VIEW.CATEGORIES } },
        { "One bag", { inventoryView = VIEW.ONE } }, { "list", { listView = true } },
        { "Blizzard grid", { inventoryView = VIEW.BLIZZARD } } }) do
        local W, nav = New(case[2], clientFirst)
        W.Apply()
        Open(W)
        Check(W, nav, case[1])
        assert(nav.first, case[1] .. ": the pad does not start at the backpack")
        W.CloseBags()
        W.Settle()
        Open(W)
        Check(W, nav, case[1] .. ", opened again")
        assert(nav.first, case[1] .. ": the pad does not start at the backpack again")
    end
end

-- Another window has the focus, a merchant's for example.
for _, clientFirst in ipairs({ false, true }) do
    local W, nav, pad = New({}, clientFirst)
    W.Apply()
    Open(W)
    pad.other = true
    W.CloseBags()
    W.Settle()
    Open(W)
    Check(W, nav, "opened under another window")
    pad.Interface(false)
    pad.Interface(true)
    Check(W, nav, "back with the interface, under another window")
    pad.other = false
    pad.Interface(false)
    pad.Interface(true)
    Check(W, nav, "back with the interface")
    Set(W, "inventoryView", VIEW.BLIZZARD)
    pad.other = true
    pad.Interface(false)
    pad.Interface(true)
    assert(nav.Grid(W.CF), "Blizzard's grid came back with the interface without the pad's grid")
end

-- Delete cheapest item stands on the title of Blizzard's grid, at its right end.
for _, case in ipairs({ { "Bags module off" }, { "Blizzard grid", { inventoryView = VIEW.BLIZZARD } } }) do
    local W, nav = New(case[2])
    ContainerFrameUtil_GetShownFrameForID = function() return W.CF.shown and W.CF or nil end
    SpellIsTargeting = function() return false end
    C_Texture = { GetAtlasInfo = function() return nil end }
    GetNumLootItems = function() return 0 end
    ERR_INV_FULL = "Inventory is full."
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/InventoryTools.lua"))("MSUF_Suite", W.NS)
    local Path, private = dofile(root .. "/tools/tests/addon_file.lua"), { NS = W.NS, Suite = W.S }
    for _, file in ipairs({ "SharedItems", "InventoryProtection", "CheapestItem" }) do
        W.Insecure(assert(loadfile(Path(root, "MSUF_Suite_QualityOfLife", file) .. ".lua")), "MSUF_Suite_QualityOfLife", private)
    end
    local M = assert(W.S.CheapestItem)
    M.config = { enabled = true, quality = W.NS.CheapestItemQuality.POOR, confirm = true, keep = "" }
    M.active, M.context = true, W.S.NewContext("cheapestItem")
    W.Insecure(M.Enable, M)
    if case[2] then W.Apply() end
    Open(W)
    assert(nav.Valid(M.natives[W.CF]), "Delete cheapest item is out of the pad's reach")
    Check(W, nav, case[1] .. ", Delete cheapest item on")
end

-- Changing the mouse layout must preserve the open native pad grid.
do
    local W, nav = New({})
    W.Apply()
    Open(W)
    Set(W, "inventoryView", VIEW.BAG)
    Check(W, nav, "All items, then By bag")
    Set(W, "inventoryView", VIEW.BLIZZARD)
    assert(nav.Grid(W.CF), "Blizzard's grid came back without the pad's grid")
    Check(W, nav, "By bag, then Blizzard grid")
    Set(W, "inventoryView", VIEW.CATEGORIES)
    Check(W, nav, "Blizzard grid, then Categories")
    Set(W, "enabled", false)
    assert(nav.Grid(W.CF), "the stopped module kept the pad's grid")
    W.Native(nav.RefreshButtonGroups, nav, W.CF) -- UpdateSearchBox, with the next bag update
    Check(W, nav, "module stopped")
end

-- A fight: the client refuses addon calls to its navigation until it ends.
do
    local W, nav = New({})
    W.Apply()
    Open(W)
    W.EnterCombat()
    W.Settle()
    Check(W, nav, "open since before the fight")
    W.LeaveCombat()
    W.Settle()
    Check(W, nav, "after the fight")
    W.CloseBags()
    W.Settle()

    W.EnterCombat()
    Open(W)
    Check(W, nav, "opened in a fight")
    assert(BagItemSearchBox:GetAlpha() == 1, "the gamepad search prompt targets a hidden field")
    W.Search(function(item) return item.id ~= 1001 end)
    W.Search(nil)
    W.Settle()
    Check(W, nav, "changed in a fight")
    W.LeaveCombat()
    W.Settle()
    Check(W, nav, "opened in a fight that has ended")
    W.EnterCombat()
    W.Settle()
    Check(W, nav, "the next fight")

    -- Closed and opened again before it ends: the client is asked nothing.
    W.CloseBags()
    Open(W)
    assert(W.P.InventoryView.layout == "native" and nav.Grid(W.CF) and #nav.blocked == 0,
        "opened again in the same fight: not Blizzard's grid")
    W.LeaveCombat()
    W.Settle()
    Check(W, nav, "opened again in a fight that has ended")
    W.CloseBags()
    Open(W)
    assert(nav.first, "after two fights the pad does not start at the backpack")

    -- Closing in combat must leave the backpack available before another opening.
    W.EnterCombat()
    W.Native(W.CF.SmartNavigationCloseHandler)
    W.Settle()
    assert(not W.CF:IsShown(), "the native close handler did not close the bag")
    W.LeaveCombat()
    W.Settle()
    assert(not GamepadBagBar.smartNavigationIgnored, "the bag bar stayed ignored after combat")
    Open(W)
    assert(nav.first, "the backpack was not selected after closing during combat")
    Check(W, nav, "reopened after closing in a fight")

    -- The module stops in a fight and hands its window back at the end.
    W.EnterCombat()
    W.Settle()
    W.M.active = false
    W.Insecure(W.M.Disable, W.M)
    W.M.context:Release()
    W.LeaveCombat()
    W.Settle()
    W.Native(nav.RefreshButtonGroups, nav, W.CF)
    Check(W, nav, "module stopped in a fight")
end

-- The fight begins in the opening frame, before the Suite's first pass.
do
    local W, nav = New({})
    W.Apply()
    W.OpenBags()
    W.EnterCombat()
    W.Settle()
    Check(W, nav, "opened as the fight began")
    W.LeaveCombat()
    W.Settle()
    Check(W, nav, "opened as a fight began that has ended")
end

-- Mouse and keyboard: nothing asks the pad's navigation, and the view stays in a fight.
do
    local W, nav, pad = New({})
    pad.on = false
    W.Apply()
    Open(W)
    W.CloseBags()
    W.EnterCombat()
    Open(W)
    assert(W.P.InventoryView.SuiteLayout(), "a mouse player lost the view in a fight")
    W.LeaveCombat()
    W.Settle()
    assert(nav.asked == 0 and #nav.blocked == 0, "the mouse interface changed the pad's navigation")

    -- The pad closes the bag in a fight and is put away before the next opening.
    W.CloseBags()
    pad.on = true
    W.Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
    W.Settle()
    Open(W)
    Check(W, nav, "switched from mouse to pad")
    W.EnterCombat()
    W.CloseBags()
    W.LeaveCombat()
    pad.on = false
    W.Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
    W.Settle()
    Open(W)
    assert(#W.errors == 0 and #nav.blocked == 0, W.errors[1] or "the pad's navigation was asked in a fight")
    assert(W.P.InventoryView.SuiteLayout() and not nav:GetPanelInfo(W.CF, true), "the mouse opened the pad's window")

    -- Switched in a fight, both ways: the window changes hands at its end.
    for _, on in ipairs({ true, false }) do
        W.CloseBags()
        W.EnterCombat()
        pad.on, W.queuedApply = on, nil
        W.Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
        W.Settle()
        W.LeaveCombat()
        if W.queuedApply then W.Apply() end
        W.Settle()
        Open(W)
        assert(W.P.InventoryView.SuiteLayout() ~= on, "a switch in a fight left the other device's bag window")
        if on then Check(W, nav, "switched from mouse to pad in a fight") end
    end

    -- A fight without a switch asks for nothing.
    W.EnterCombat()
    W.queuedApply = nil
    W.Settle()
    W.LeaveCombat()
    assert(not W.queuedApply, "an ordinary fight queued the bags")
end

-- Retail has no bag buttons in the window and no Gamepad UI.
do
    GamepadBagBar = nil
    local W = H.New(root, { catalogPresentation = true, unprotectedBags = true })
    local nav = Navigation(W)
    SmartNavigation = nav
    W.sizes[0] = 16
    W.Define(1, { name = "Thing" })
    W.Put(0, 1, 1, 1)
    W.Apply()
    Open(W)
    W.CloseBags()
    W.Settle()
    assert(#W.errors == 0 and nav.asked == 0 and #nav.blocked == 0, W.errors[1] or "Retail changed the pad's navigation")
end
print("D-pad navigation in the native Forever bag grid passed")
