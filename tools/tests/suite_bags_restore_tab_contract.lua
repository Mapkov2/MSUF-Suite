-- The minimized bag's restore tab (MSUF_Suite_Bags/BagCaption.lua) while the
-- interface is hidden and comes back (Alt+Z, a movie, a cinematic), against the
-- client model of suite_bags_harness.lua with the FULL Bags TOC loaded: the tab
-- still opens the bag, still leaves with the bag's own opening, waits out a
-- fight, and one that went for good stays gone. Free and docked by the taskbar.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")

-- The client's side of a hidden interface: UIParent hides and shows, every
-- descendant that was visible gets OnHide, every one that is visible again gets
-- OnShow, and no frame's own shown flag changes. In between, Show and Hide of a
-- descendant set that flag alone. The client does not promise an order among
-- the children of UIParent: first names the frame that goes ahead.
local function Interface(W)
    local Widget, dark = getmetatable(W.UIParent).__index, nil
    for name, flag in pairs({ Show = true, Hide = false }) do
        local native = Widget[name]
        Widget[name] = function(frame)
            if dark and dark[frame] ~= false then frame.shown = flag else native(frame) end
        end
    end
    local function Each(run, first)
        if first then run(first) end
        for index = 1, #W.frames do
            local frame = W.frames[index]
            if frame ~= first and frame ~= W.UIParent then run(frame) end
        end
    end
    local function Hide()
        local seen = {}
        Each(function(frame) if frame:IsVisible() then seen[#seen + 1] = frame end end)
        dark, W.UIParent.shown = {}, false
        for _, frame in ipairs(seen) do
            if not frame:IsVisible() then W.RunScript(frame, "OnHide") end
        end
    end
    local function Show(first)
        W.UIParent.shown = true
        Each(function(frame)
            dark[frame] = false
            if frame:IsVisible() then W.RunScript(frame, "OnShow") end
        end, first)
        dark = nil
        W.Settle()
    end
    return Hide, Show
end

local function Contract(client, docked)
    local where = client .. (docked and ", docked: " or ", free: ")
    local W = H.New(root, { client = client, catalogPresentation = true, config = {} })
    W.sizes[0], W.sizes[1] = 20, 16
    for id = 1, 6 do
        W.Define(id, { name = "Item " .. id })
        W.Put(0, id, id, 1)
    end
    local read = W.S.Config
    function W.S.Config(id)
        if id == "dataTexts" then return { showMinimizedWindows = docked } end
        return read(id)
    end
    assert(loadfile(root .. "/MSUF_Suite/Core/MinimizedWindows.lua"))("MSUF_Suite", W.NS)
    W.Apply()
    W.OpenBags()
    W.Settle()
    local HideUI, ShowUI = Interface(W)
    local bag, X = W.CF, W.CF.CloseButton
    local minimize = W.P.BagCaption.states[bag].minimize

    local function Under(frame, x, y)
        local left, bottom, width, height = W.Rect(frame)
        return left and x >= left and x <= left + width and y >= bottom and y <= bottom + height
    end
    -- The secure button that takes a click in the middle of owner, or nil.
    local function Secure(owner)
        local left, bottom, width, height = W.Rect(owner)
        W.mouseX, W.mouseY = left + width / 2, bottom + height / 2
        for _, frame in ipairs(W.frames) do
            if frame.protected and #frame.points > 0 and frame:IsVisible() and Under(frame, W.mouseX, W.mouseY) then return frame end
        end
    end
    local function Click(owner, mouseButton)
        local secure = Secure(owner)
        if secure then
            W.RunScript(secure, "OnMouseDown", mouseButton)
            W.RunScript(secure, "OnMouseUp", mouseButton)
            W.SecureClick(secure, mouseButton)
        else
            W.RunScript(owner, "OnClick", mouseButton)
        end
        W.Settle()
    end
    local function Armed(owner, target)
        local secure = Secure(owner)
        return secure ~= nil and secure:GetAttribute("type1") == "click" and secure:GetAttribute("clickbutton1") == target
    end
    local tab
    local function Minimize()
        if not bag:IsShown() then W.OpenBags() W.Settle() end
        Click(minimize, "LeftButton")
        for _, frame in ipairs(W.frames) do
            if frame.label and frame.parent == W.UIParent and frame.label:GetText() == "Backpack  +" then tab = frame end
        end
        assert(tab and tab:IsVisible() and not bag:IsShown(), where .. "minimize left no restore tab")
        assert(W.NS.MinimizedWindows.IsDocked(tab) == docked, where .. "the tab is not where the taskbar setting puts it")
        assert(Armed(tab, W.Backpack), where .. "the new restore tab takes no click")
    end

    -- The tab comes back with the interface and still opens the bag.
    Minimize()
    HideUI() ShowUI()
    assert(tab:IsVisible() and not bag:IsShown(), where .. "the hidden interface took the restore tab along")
    assert(W.NS.MinimizedWindows.IsDocked(tab) == docked, where .. "the tab changed its place with the interface")
    Click(tab, "LeftButton")
    assert(bag:IsShown() and not tab:IsShown(), where .. "a click on the returned tab did not open the bag")
    assert(Armed(minimize, X), where .. "the bag opened from the returned tab cannot be minimized again")

    -- The bag's own key takes the tab away, after the interface returned or while it is hidden.
    Minimize()
    HideUI() ShowUI()
    W.OpenBags() W.Settle()
    assert(not tab:IsShown() and Armed(minimize, X), where .. "the returned tab outlived the bag's own opening")
    for _, first in ipairs({ tab, bag }) do
        Minimize()
        HideUI()
        W.OpenBags()
        ShowUI(first)
        assert(bag:IsVisible() and not tab:IsShown(), where .. "a bag opened under the hidden interface left its tab standing")
        assert(Armed(minimize, X), where .. "a bag opened under the hidden interface cannot be minimized")
    end

    -- A fight: no protected write in lockdown, and its end arms the tab again.
    Minimize()
    Secure(tab).guarded = true
    HideUI() ShowUI()
    W.EnterCombat()
    assert(not Armed(tab, W.Backpack), where .. "the returned tab kept its secure click in combat")
    HideUI() ShowUI()
    assert(not Armed(tab, W.Backpack), where .. "the interface returned in combat and armed the tab")
    W.LeaveCombat() W.Settle()
    assert(Armed(tab, W.Backpack), where .. "the end of combat did not arm the returned tab")
    HideUI()
    W.EnterCombat() W.LeaveCombat()
    ShowUI()
    Click(tab, "LeftButton")
    assert(bag:IsShown() and not tab:IsShown(), where .. "a fight under the hidden interface left a dead tab")

    -- A tab that went for good does not return with the interface.
    Minimize()
    HideUI() ShowUI()
    Click(tab, "RightButton")
    assert(not tab:IsShown() and not bag:IsShown(), where .. "the right button did not dismiss the returned tab")
    HideUI() ShowUI()
    assert(not tab:IsShown() and not Armed(tab, W.Backpack), where .. "a dismissed tab came back with the interface")
    Minimize()
    HideUI()
    W.S.Set("bags", "enabled", false)
    ShowUI()
    assert(not W.M.active and not tab:IsShown() and not Armed(tab, W.Backpack), where .. "the tab outlived the stopped module")
    assert(#W.taint == 0 and #W.combatLayout == 0, where .. "the restore tab tainted the bag or wrote in lockdown")
end

for _, client in ipairs({ "Mainline", "Forever" }) do
    for _, docked in ipairs({ false, true }) do Contract(client, docked) end
end
print("Bags restore tab: click, key, combat, dismissal and stop across a hidden interface passed")
