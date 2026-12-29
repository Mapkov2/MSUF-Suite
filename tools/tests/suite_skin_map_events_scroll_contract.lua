-- Blizzard's lists read their scroll state before they fill the rows, and a click on
-- a row hands its data on: Join Battle, the Warband currency transfer, or the map,
-- which calls SetPassThroughButtons on every pin (refused to addon code in combat).
-- A scroll field the skin writes would carry its taint through that whole chain.
-- Runs the real ScrollMotion on both clients.
local root = assert(arg[1], "Suite root required")
local SKIN = "MSUF_Suite_Skin"
local checks = 0
local function Noop() end

-- Who the running code belongs to: nil is Blizzard's own. A field written by
-- tainted code taints whoever reads it; a call hands its caller's owner back.
local taint
local function As(owner, callback, ...)
    local caller = taint
    taint = owner
    local result = callback(...)
    taint = caller
    return result
end
-- The contract reads tainted fields too and must not pass their owner on.
local function Check(value, message)
    checks, taint = checks + 1, nil
    assert(value, message)
end

issecretvalue = function() return false end
InCombatLockdown = function() return false end
securecallfunction = function(callback, ...) return As(taint, callback, ...) end
hooksecurefunc = function(target, method, callback)
    local original, owner = target[method], taint
    As(nil, function()
        target[method] = function(...)
            original(...)
            As(owner, callback, ...)
        end
    end)
end
ScrollBoxListMixin = { Event = { OnLayout = "layout", OnScroll = "scroll", OnInitializedFrame = "initialized" } }

local function Frame(name, parent)
    local values, writers, callbacks = {}, {}, {}
    local frame = setmetatable({}, {
        __index = function(_, key)
            taint = taint or writers[key]
            return values[key]
        end,
        __newindex = function(_, key, value) values[key], writers[key] = value, taint end,
    })
    function frame:GetName() return name end
    function frame:GetParent() return parent end
    function frame:IsForbidden() return false end
    function frame:IsProtected() return false, false end
    function frame:IsVisible() return true end
    function frame:GetHeight() return 200 end
    frame.HookScript, frame.SetScript, frame.RegisterEvent = Noop, Noop, Noop
    -- CallbackRegistry runs every callback through securecallfunction.
    function frame:RegisterCallback(event, callback, owner)
        callbacks[event] = callbacks[event] or {}
        callbacks[event][owner] = { callback, taint }
    end
    function frame:UnregisterCallback(event, owner) callbacks[event][owner] = nil end
    function frame:TriggerEvent(event, ...)
        for owner, entry in pairs(callbacks[event] or {}) do As(entry[2] or taint, entry[1], owner, ...) end
    end
    function frame:CreateAnimationGroup()
        local group, move = { playing = false }, {}
        group.SetScript, move.SetDuration, move.SetSmoothing, move.SetOffset = Noop, Noop, Noop, Noop
        function group:Stop() self.playing = false end
        function group:Play() self.playing = true end
        function group:CreateAnimation() return move end
        frame.motion = group
        return group
    end
    return frame
end
CreateFrame = function() return Frame() end

-- ScrollController.lua, with the position write ScrollBox.lua and ScrollBar.lua share.
local function Controller(parent)
    local frame = Frame(nil, parent)
    frame.canInterpolateScroll, frame.scrollPercentage = false, 0
    function frame:CanInterpolateScroll() return self.canInterpolateScroll end
    function frame:SetInterpolateScroll(value) self.canInterpolateScroll = value end
    function frame:GetScrollPercentage() return self.scrollPercentage end
    function frame:GetScrollInterpolator() return {} end
    function frame:SetScrollPercentageInternal(value)
        self.scrollPercentage = value
        self:TriggerEvent("scroll", value, 0.25)
    end
    -- The interpolator runs its first step within the wheel event.
    function frame:Interpolate(value) self:SetScrollPercentageInternal(value) end
    function frame:SetScrollPercentage(value, immediate)
        if self:GetScrollPercentage() == value then return end
        if not immediate and self:CanInterpolateScroll() then self:Interpolate(value)
        else self:SetScrollPercentageInternal(value) end
    end
    function frame:OnMouseWheel(delta)
        self:SetScrollPercentage(self:GetScrollPercentage() - delta * 0.1)
    end
    return frame
end

-- An unnamed page with a WowScrollBoxList and its bar, as EventSchedulerFrameTemplate.
local function ListPage(parent)
    local page = Frame(nil, parent)
    local box, bar, row = Controller(page), Controller(page), Frame()
    local content = Frame(nil, box)
    function box:GetScrollTarget() return content end
    function box:ForEachFrame(callback) callback(row) end
    function bar:IsThumbMouseDown() return false end
    box.registeredScrollBar, bar.registeredScrollBox = bar, box
    box:RegisterCallback("scroll", function(_, value) bar:SetScrollPercentage(value, true) end, bar)
    bar:RegisterCallback("scroll", function(_, value) box:SetScrollPercentage(value, true) end, box)
    page.box, page.bar, page.content = box, bar, content
    -- ScrollBox:FullUpdateInternal keeps the offset, then the row Init stores its event.
    function page:Refresh()
        box:SetScrollPercentageInternal(box:GetScrollPercentage())
        row.info = { areaPoiID = 8001 }
    end
    -- EventSchedulerBaseEntryMixin:OnMouseUp up to MapCanvasPinMixin:CheckMouseButtonPassthrough.
    function page:ClickOwner()
        local owner
        As(nil, function()
            local poi = row.info.areaPoiID
            owner = poi and taint
        end)
        return owner
    end
    return page
end

-- ScrollFrameTemplate pages: only the bar is a scroll controller.
local function ScrollPage(name, parent)
    local scroll = Frame(name, Frame(nil, parent))
    scroll.ScrollBar = Controller(scroll)
    return scroll
end

for _, client in ipairs({ "Retail", "Forever" }) do
    local forever = client == "Forever"
    local track, release
    local NS = { DB = { enabled = true, theme = {} }, Client = { isForever = forever }, IsCombatLocked = InCombatLockdown,
        Registry = { AddListener = Noop }, ScrollBarSkin = { SetScrollMotionProvider = Noop },
        GenericWindows = { SetScrollMotionProvider = function(...) track, release = ... end } }
    for _, path in ipairs({ "../tools/fixtures/appearance_safety.lua", "Adapters/ForeverGroupFinder.lua",
        "Adapters/AdapterKit.lua", "Rendering/ScrollMotion.lua" }) do
        As(SKIN, assert(loadfile(root .. "/MSUF_Suite_Skin/" .. path)), SKIN, NS)
    end
    local function Track(target) return As(SKIN, track, target, "world-map") end
    -- The skin adopts both controllers, in either order. Then the player turns the
    -- wheel, the list gets a refresh and the player clicks a row.
    local function Play(page, first, second)
        Check(Track(first) and Track(second), client .. ": the list was refused")
        for _ = 1, 2 do As(nil, page.box.OnMouseWheel, page.box, -1) end
        As(nil, page.Refresh, page)
        return page:ClickOwner()
    end

    QuestMapFrame = Frame("QuestMapFrame", Frame("WorldMapFrame"))
    local events
    for _, order in ipairs({ { "box", "bar" }, { "bar", "box" } }) do
        events = ListPage(QuestMapFrame)
        local owner = Play(events, events[order[1]], events[order[2]])
        Check(owner == nil, client .. ": the click on a map event opens the map under " .. tostring(owner))
        Check(events.box.scrollPercentage == 0.2 and events.bar.scrollPercentage == 0.2,
            client .. ": the wheel lost its native step")
        Check(not events.box.canInterpolateScroll and not events.bar.canInterpolateScroll,
            client .. ": the skin switched on the native interpolation of the Events list")
        Check(events.content.motion and events.content.motion.playing, client .. ": the Events list lost its easing")
    end

    -- The other pages of the pane are plain scroll frames. Retail's keep the
    -- native easing of their bar; Forever's bars stay untouched.
    QuestScrollFrame = ScrollPage("QuestScrollFrame", QuestMapFrame)
    local legend = ScrollPage("MapLegendScrollFrame", QuestMapFrame)
    for _, scroll in ipairs({ QuestScrollFrame, legend }) do
        local bar = scroll.ScrollBar
        Check((Track(bar) == true) == not forever and bar.canInterpolateScroll == not forever,
            client .. ": the easing of " .. scroll:GetName() .. " changed")
    end

    -- No list needs to be known by name: the specific battlegrounds, the currency
    -- tab and any other window keep their scroll state and their secure rows.
    for _, window in ipairs({ "HonorFrame", "TokenFrame", "OtherWindow" }) do
        for _, order in ipairs({ { "box", "bar" }, { "bar", "box" } }) do
            local page = ListPage(Frame(window))
            Check(Play(page, page[order[1]], page[order[2]]) == nil and not page.box.canInterpolateScroll
                and not page.bar.canInterpolateScroll, client .. ": scrolling tainted the rows of " .. window)
            Check(page.content.motion and page.content.motion.playing, client .. ": " .. window .. " lost its easing")
        end
    end

    -- The AddOn list opted in to the native interpolator. It also proves the taint
    -- model: its rows do carry the skin's name after the same steps.
    local addons = ListPage(Frame("AddonList"))
    AddonList = { ScrollBox = addons.box }
    Check(Play(addons, addons.bar, addons.box) == SKIN and addons.box.canInterpolateScroll and addons.bar.canInterpolateScroll,
        client .. ": the AddOn list lost native smooth scrolling")

    As(SKIN, release, "world-map")
    Check(not events.content.motion.playing, client .. ": a released Events list kept its animation")
    events.content.motion = nil
    As(nil, events.box.OnMouseWheel, events.box, -1)
    As(nil, events.Refresh, events)
    Check(events:ClickOwner() == nil and not events.content.motion,
        client .. ": releasing the map left the skin on the Events list")
    Check(not addons.box.canInterpolateScroll and not legend.ScrollBar.canInterpolateScroll,
        client .. ": release kept native interpolation switched on")
    QuestMapFrame, QuestScrollFrame, AddonList = nil, nil, nil
end
print("Suite list scroll ownership: " .. checks .. " checks passed (Retail and Forever)")
