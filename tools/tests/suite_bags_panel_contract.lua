local root = assert(arg[1])
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")
local function Near(a, b) return math.abs(a - b) < .01 end
local function Inside(W, child, parent)
    if not child:IsVisible() then return end
    local x, y, w, h = W.Rect(child)
    local px, py, pw, ph = W.Rect(parent)
    assert(x >= px - .01 and x + w <= px + pw + .01 and y >= py - .01 and y + h <= py + ph + .01,
        "control outside full panel footprint")
end
local function Fill(W)
    W.sizes[0], W.sizes[1] = 20, 36
    for i = 1, 35 do
        W.Define(i, { name = "Item " .. i, class = i < 16 and 4 or 7, equipLoc = i < 16 and "INVTYPE_CHEST" or "" })
        W.Put(i <= 20 and 0 or 1, i <= 20 and i or i - 20, i, 1)
    end
    W.Apply(); W.OpenBags(); W.Settle()
end
do
    local W = H.New(root, { client = arg[2], catalogPresentation = true, config = { look = 3 } })
    Fill(W)
    local t = W.M.windows[W.CF]
    local lineWrites = 0
    local original = t[4].SetColorTexture
    t[4].SetColorTexture = function(line, ...)
        lineWrites = lineWrites + 1
        return original(line, ...)
    end
    local gradientWrites = 0
    for _, gradient in ipairs({ t[2], t.feather, t.ribbon, t.glow }) do
        local set = gradient.SetGradient
        gradient.SetGradient = function(texture, ...)
            gradientWrites = gradientWrites + 1
            return set(texture, ...)
        end
    end
    W.CloseBags()
    assert(lineWrites == 0, "closed panel repainted its divider: " .. lineWrites)
    W.OpenBags()
    W.Settle()
    assert(lineWrites == 0 and gradientWrites == 0,
        "unchanged panel repainted on reopen: " .. lineWrites .. " dividers, " .. gradientWrites .. " gradients")
    assert(t[4].color[4] == .12 and W.CF.TitleContainer.TitleText:GetAlpha() == 0, "native title obscures panel heading")
    W.CloseBags()
    W.EnterCombat()
    W.OpenBags()
    assert(t[4].color[4] == .24 and not t.heading:IsShown(), "protected reopen initially showed the panel")
    W.Settle()
    W.LeaveCombat()
    W.Settle()
    assert(t[4].color[4] == .12 and t.heading:IsShown(), "panel did not restore after combat")
    local state = W.S.ModuleState
    local function Unavailable(id)
        if id ~= "bags" then return state(id) end
    end
    local function AssertNative(reason)
        assert(t[4].color[4] == .24 and not t.heading:IsShown() and W.CF.TitleContainer.TitleText:GetAlpha() == 1, reason)
    end
    W.CloseBags()
    W.S.ModuleState = Unavailable
    W.OpenBags()
    AssertNative("missing profile on show did not keep the native skin")
    W.Settle()
    W.S.ModuleState = state
    W.P.InventoryView.Request()
    W.Settle()
    W.CloseBags()
    W.OpenBags()
    W.S.ModuleState = Unavailable
    W.Settle()
    AssertNative("profile became unavailable before the deferred pass")
    W.S.ModuleState = state
    W.P.InventoryView.Request()
    W.Settle()
    local owner = next(W.P.InventoryView.visibleButtons)
    W.CloseBags()
    W.OpenBags()
    W.Native(function() W.StackSplitFrame:OpenStackSplitFrame(2, owner) end)
    W.Settle()
    AssertNative("the physical stack-split owner was waiting for the native layout")
    W.SplitCancel()
    W.Settle()
    assert(t.heading:IsShown() and t[4].color[4] == .12, "panel missing after stack split closed")
end
do
    local W = H.New(root, { client = arg[2], catalogPresentation = true, config = { look = 3 } })
    W.sizes[0] = 12
    W.Apply()
    local t = W.M.windows[W.CF]
    local paints, gradients = 0, 0
    local line, body = t[4].SetColorTexture, t[2].SetGradient
    t[4].SetColorTexture = function(texture, ...)
        paints = paints + 1
        return line(texture, ...)
    end
    t[2].SetGradient = function(texture, ...)
        gradients = gradients + 1
        return body(texture, ...)
    end
    W.OpenBags()
    W.Settle()
    assert(paints == 1 and gradients == 1 and t.heading:IsShown(), "the first panel must be painted once")
    W.CloseBags()
    W.S.Set("bags", "inventoryView", W.NS.BagsView.BLIZZARD_GRID)
    W.Settle()
    paints, gradients = 0, 0
    W.OpenBags()
    assert(not t.heading:IsShown() and t[2].gradient[1] == "VERTICAL", "native grid must show its own shell immediately")
    W.Settle()
    assert(paints == 0 and gradients == 0 and not t.heading:IsShown(), "native grid repainted on reopen")
end
for _, height in ipairs({600, 768, 1080}) do
    for _, scale in ipairs({.65, 1, 1.5}) do
        for _, columns in ipairs({8, 12, 20}) do
            local W = H.New(root, { client = arg[2] or "Mainline", catalogPresentation = true,
                screenHeight = height, screenWidth = 960, config = { panelFullHeight = true, windowScale = scale, inventoryColumns = columns,
                inventoryView = 3, showRecent = false, showPinned = false } })
            assert(W.config.windowPresentation == W.NS.BagsPresentation.PANEL, "catalog must default to side panel")
            Fill(W)
            local V, E, g = W.P.InventoryView, W.P.EquippedBags, W.P.InventoryView.geometry
            local t = W.M.windows[W.CF]
            assert(g.panel and not g.compact and g.rail == 112, "side panel uses a reserved rail and vertical sections")
            local fitted = W.P.BagPresentation.Scale(W.config, 0)
            assert(Near(W.CF:GetScale(), fitted), "native bag scale must follow deterministic viewport fit")
            assert(Near(W.CF:GetWidth(), g.rail + g.columns * 40 + 32), "root must contain body and rail")
            assert(Near(W.CF:GetHeight(), height / fitted - 24), "panel fills available screen height")
            assert(t.feather:IsShown() and t.heading:IsShown() and not t[1]:IsShown(), "panel decoration missing")
            assert(W.CF.TitleContainer.TitleText:GetAlpha() == 0, "native title duplicates own panel title")
            for _, control in pairs(V.tabs) do Inside(W, control, W.CF) end
            for _, control in ipairs({V.equipped,V.cleanup,V.manage,V.listToggle}) do Inside(W, control, W.CF) end
            for _, cell in ipairs(V.model.layout) do
                if not cell.row then assert(cell.column == 0, "panel categories must stack vertically") end
            end
            for i = 1, V.labelCount do assert(not V.labels[i].plate.fill:IsShown(), "panel section still has a card fill") end
            for button in pairs(V.visibleButtons) do
                assert(button:GetParent() == W.CF and V.slotState[button].x >= g.rail + 16, "item invades the rail or changes owner")
                Inside(W, button, W.CF)
            end
            W.S.Set("bags", "accentColor", "ff0000"); W.Settle()
            assert(not t[1]:IsShown() and t.feather:IsShown(), "same-mode restyle resurrects compact shadow")
            W.S.Set("bags", "backgroundOpacity", 40); W.Settle()
            assert(not t[1]:IsShown() and Near(t.feather.gradient[2].a, .048) and t.feather.gradient[3].a == 0,
                "panel rail tint ignored background opacity")
            Inside(W, V.free, W.CF)
            Inside(W, t.goldLabel, W.CF)
            local initialHeight, initialWidth = W.CF:GetHeight(), W.CF:GetWidth()
            for i = 1, 3 do W.Native(UpdateContainerFrameAnchors); W.Settle() end
            assert(Near(W.CF:GetHeight(), initialHeight) and Near(W.CF:GetWidth(), initialWidth), "native anchoring feedback changes panel size")
            E.Toggle(); W.Settle()
            assert(g.top == 144 and not E.hint:IsShown(), "panel drawer geometry")
            for _, button in ipairs(E.buttons) do Inside(W, button, W.CF) end
            W.EnterCombat()
            assert(V.layout == "combat" and not t.feather:IsShown() and not t.heading:IsShown(), "combat must use physical-slot surface")
            for _, item in ipairs(V.index.items) do assert(item.button:IsShown(), "combat lost a physical slot") end
            W.CloseBags(); W.OpenBags(); W.Settle()
            assert(not V.chrome:IsShown() and not t.feather:IsShown(), "combat reopen retains panel over native slots")
            W.LeaveCombat(); W.Settle()
            assert(t.feather:IsShown() and V.layout == "suite", "combat end does not restore panel")
            W.CF.movable = true
            local oldHeight = W.CF:GetHeight()
            local cursorY = 500
            GetCursorPosition = function() return 500, cursorY end
            W.M:BeginWindowDrag(W.CF)
            cursorY = cursorY - 40
            W.M:EndWindowDrag(W.CF)
            W.Settle()
            assert(Near(W.CF:GetHeight(), oldHeight), "drag feeds moved bottom back into full-height dock")
            Inside(W, W.CF, W.UIParent)
            W.S.SetMany("bags", {windowX=-4096,windowY=-4096,windowMoved=true}); W.Settle()
            Inside(W, W.CF, W.UIParent)
            W.S.SetMany("bags", {windowX=4096,windowY=4096}); W.Settle()
            Inside(W, W.CF, W.UIParent)
            W.S.Set("bags", "windowMoved", false); W.Settle()
            local frames = #W.frames
            for i = 1, 3 do W.Fire("BAG_UPDATE_DELAYED"); W.Settle() end
            assert(#W.frames == frames, "warm panel refresh allocates frames or decorations")
            W.S.Set("bags", "windowPresentation", W.NS.BagsPresentation.WINDOW); W.Settle()
            assert(not g.panel and not t.feather:IsShown() and W.CF.TitleContainer.TitleText:GetAlpha() == 1, "compact switch fails restoration")
            W.S.Set("bags", "windowPresentation", W.NS.BagsPresentation.PANEL); W.Settle()
            W.S.Set("bags", "inventoryView", W.NS.BagsView.BLIZZARD_GRID); W.Settle()
            assert(not V.active and not t.feather:IsShown(), "native grid keeps panel chrome")
            W.S.Set("bags", "enabled", false); W.Settle()
            assert(not t.shell:IsShown() and not E.frame:IsShown(), "disable retains owned panel")
            assert(#W.taint == 0 and #W.combatLayout == 0 and #W.errors == 0, "panel introduces taint, protected writes or errors")
        end
    end
end
do
    local W = H.New(root, {catalogPresentation=true})
    W.CF.TitleContainer.TitleText:SetAlpha(.4)
    Fill(W)
    W.S.Set("bags", "windowPresentation", W.NS.BagsPresentation.WINDOW)
    W.Settle()
    assert(W.CF.TitleContainer.TitleText:GetAlpha()==.4, "compact handback overwrites native title's previous alpha")
end
do
    local W = H.New(root, { client = arg[2] or "Mainline", catalogPresentation = true,
        config = { look = 3, backgroundOpacity = 98 } })
    Fill(W)
    local t = W.M.windows[W.CF]
    local gradient = assert(t[2].gradient, "the Forever bag body used a flat panel")
    local _, _, _, bodyLeft = t[2]:GetPoint(1)
    assert(gradient[1] == "HORIZONTAL" and gradient[2].a >= .85 and gradient[3].a < 1 and bodyLeft == 0,
        "the Forever bag does not have a darker continuous backdrop under the rail")
    assert(t[3].color[4] > .2 and t[5].color[4] > .4 and t[8]:IsShown(),
        "the Forever panel still has a transparent header, footer or open border")
    W.S.Set("bags", "windowPresentation", W.NS.BagsPresentation.WINDOW); W.Settle()
    assert(t[2].gradient[1] == "VERTICAL" and t[1].color[4] < .12 and t[3].color[4] < .30 and t[5].color[4] < .50,
        "the compact Forever layout stacked opaque chrome over Glass")
    W.S.Set("bags", "look", 2); W.Settle()
    local flat = t[2].gradient
    assert(flat[2].a == flat[3].a and flat[2].a == W.config.backgroundOpacity / 100,
        "switching out of Forever left the former glass gradient attached")
end
-- Without the rail the free slot count shares the pager's row, also when Blizzard's currencies lift the money row.
do
    local W = H.New(root, { client = arg[2] or "Mainline", catalogPresentation = true,
        config = { inventoryView = 5, showFreeSlots = true, showGoldHistory = true } })
    Fill(W)
    assert(W.config.windowPresentation == W.NS.BagsPresentation.PANEL)
    local money, view = W.CF.MoneyFrame, W.P.InventoryView
    for _, y in ipairs({ 8, 28 }) do
        money:ClearAllPoints()
        money:SetPoint("BOTTOMLEFT", W.CF, "BOTTOMLEFT", 8, y)
        money:SetPoint("BOTTOMRIGHT", W.CF, "BOTTOMRIGHT", -8, y)
        money:SetWidth(W.CF:GetWidth() - 16) -- the harness takes no width from two anchors
        W.Native(function() W.CF:UpdateFrameSize() end)
        W.Settle()
        local _, freeY, _, freeHeight = W.Rect(view.free)
        local _, pagerY, _, pagerHeight = W.Rect(view.previous)
        assert(view.free:IsVisible() and Near(freeY, pagerY) and Near(freeHeight, pagerHeight),
            "the free slot count left the pager's row with the money row at " .. y)
        Inside(W, view.free, W.CF)
    end
end
print("Side panel footprint/scale/native transitions/combat/warm reuse passed: " .. (arg[2] or "Mainline"))
