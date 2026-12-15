local _, NS = ...

-- Short render transforms follow the native offset; no scroll write, wheel
-- replacement, recurring timer or persistent update script is installed.
local Legacy = { states = setmetatable({}, { __mode = "k" }), active = {} }
NS.LegacyScrollMotion = Legacy
local Safety = NS.Safety

local function Stop(state)
    if state.current then state.current.group:Stop() end
    Legacy.active[state] = nil
end

local function SmoothScrolling()
    local db = NS.DB
    return db and db.enabled and db.theme.smoothScrolling ~= false and db.theme.reduceMotion ~= true
end

local function Enabled()
    return SmoothScrolling()
end

local function Hidden(frame)
    local state = Legacy.states[frame]
    if state then state.dragging = false Stop(state) end
end

local function RangeChanged(frame)
    local state = Legacy.states[frame]
    if state then Stop(state) state.offset = Safety.Read(frame, "GetVerticalScroll") end
end

local function Finished(group)
    if group.owner.current and group.owner.current.group == group then Legacy.active[group.owner] = nil end
end

local function Changed(frame, offset)
    local state = Legacy.states[frame]
    if not state or not next(state.owners) or not Safety.Public(offset) or type(offset) ~= "number" then return end
    local previous = state.offset
    state.offset = offset
    if state.nativeMail and Safety.Read(state.bar, "CanInterpolateScroll") == true then Stop(state) return end
    -- Quest/mail page resets must reveal the new content immediately.
    if state.snapToTop and offset == 0 then Stop(state) return end
    if previous == nil or previous == offset then return end
    local child = Safety.Read(frame, "GetScrollChild")
    if not Enabled() or state.dragging or not Safety.CanCreateRegions(frame)
        or not Safety.CanCreateRegions(child) or Safety.GetProtection(child)
        or Safety.Read(frame, "IsVisible") ~= true then Stop(state) return end
    local record = state.records[child]
    if not record then
        local group = child:CreateAnimationGroup()
        group.owner = state
        group:SetScript("OnFinished", Finished)
        local move = group:CreateAnimation("Translation")
        move:SetDuration(0.11)
        move:SetSmoothing("OUT")
        record = { group = group, move = move, target = child }
        state.records[child] = record
    end
    local carry = 0
    if record.group:IsPlaying() then
        local progress = Safety.Read(record.move, "GetSmoothProgress")
        if type(progress) == "number" then carry = record.offset * progress end
    end
    Stop(state)
    record.offset = previous - offset + carry
    record.move:SetOffset(0, record.offset)
    state.current = record
    Legacy.active[state] = true
    record.group:Play(true)
end

-- A frame followed through its setter hears no OnScrollRangeChanged; a setter
-- call after the range moved resyncs as that event would.
local function SetterChanged(frame, offset)
    local state = Legacy.states[frame]
    if not state then return end
    local range = Safety.Read(frame, "GetVerticalScrollRange")
    if range == state.range then return Changed(frame, offset) end
    state.range = range
    RangeChanged(frame)
end

-- A legacy Slider bar gets no OnMouseDown/OnMouseUp: Forever's SmartNavigation reads
-- both with GetScript on every non-Button of a panel it scans (Blizzard_Gamepad-
-- SmartNavigation/Utility.lua:196-206), and a skin hook there is a tainted value in
-- that secure scan. A drag starts on a global press over a shown bar and ends on the
-- global release. Presses are watched only while a tracked safe bar shows
-- with smooth scrolling on; the release only while a drag is held.
local events = CreateFrame("Frame")
local bars = setmetatable({}, { __mode = "k" })
local shownBars = setmetatable({}, { __mode = "k" })

local function Watch()
    local available = false
    if SmoothScrolling() then
        for bar in pairs(shownBars) do
            if Safety.CanCreateRegions(bar) then available = true break end
        end
    end
    if available then
        events:RegisterEvent("GLOBAL_MOUSE_DOWN")
    else
        events:UnregisterEvent("GLOBAL_MOUSE_DOWN")
    end
end

local function Owned(bar)
    for _, state in pairs(Legacy.states) do
        if state.bar == bar and next(state.owners) then return true end
    end
    return false
end

local function BarShown(bar)
    if Owned(bar) then shownBars[bar] = true Watch() end
end

local function BarHidden(bar)
    for _, state in pairs(Legacy.states) do
        if state.bar == bar then state.dragging = false end
    end
    shownBars[bar] = nil
    Watch()
end

local function DragDown(button)
    if not Safety.Public(button) or button ~= "LeftButton" or not Enabled() then return end
    for bar in pairs(shownBars) do
        if Safety.CanCreateRegions(bar) and Safety.Read(bar, "IsMouseOver") == true then
            for _, state in pairs(Legacy.states) do
                if state.bar == bar and next(state.owners) then state.dragging = true Stop(state) end
            end
            events:RegisterEvent("GLOBAL_MOUSE_UP")
        end
    end
end

local function DragReleased(button)
    if not Safety.Public(button) or button ~= "LeftButton" then return end
    events:UnregisterEvent("GLOBAL_MOUSE_UP")
    for _, state in pairs(Legacy.states) do state.dragging = false end
end

-- Frames whose modern bar ScrollMotion eases. The cache does not own the bar.
local delegated = setmetatable({}, { __mode = "kv" })

function Legacy.Track(frame, owner, bar)
    if not Safety.Public(frame) or not Safety.Public(bar) or not Safety.CanCreateRegions(frame)
        or not Safety.ReadableMethod(frame, "GetScrollChild") then return false end
    local nativeQuest, nativeOnly = NS.ScrollMotion.IsQuestScroll(frame)
    if nativeOnly then return false end
    local nativeMail = NS.ScrollMotion.IsMailScroll(frame)
    local renderOnly = nativeQuest or nativeMail
    if not bar then
        bar = Safety.Field(frame, "ScrollBar")
        if not Safety.Public(bar) then return false end
        bar = bar or Safety.Field(frame, "scrollBar")
        if not Safety.Public(bar) then return false end
    end
    bar = bar or nil
    local state = Legacy.states[frame]
    -- Reparenting can change the native scroll policy with the same bar.
    -- Compare the bound bar so a newly readable slider gets its first hooks.
    if not renderOnly and bar and delegated[frame] == bar and NS.ScrollMotion.IsTracked(bar, owner) then return true end
    if state and state.owners[owner] and state.bar == bar
        and state.snapToTop == renderOnly and state.nativeMail == nativeMail then return true end
    if not renderOnly and Safety.HasMethod(bar, "CanInterpolateScroll") then
        if state then wipe(state.owners) Stop(state) end
        delegated[frame] = bar
        return NS.ScrollMotion.Track(bar, owner)
    end
    delegated[frame] = nil
    if not state then
        state = { owners = {}, records = {}, target = frame, offset = Safety.Read(frame, "GetVerticalScroll") }
        Legacy.states[frame] = state
        -- Without a native handler HookScript would install ours; Lua scrolls go
        -- through SetVerticalScroll, range changes come from the client. Blizzard never
        -- replaces that setter; an addon that does may call the original, so hook its frame.
        if Safety.Read(frame, "GetScript", "OnVerticalScroll") or rawget(frame, "SetVerticalScroll") ~= nil then
            frame:HookScript("OnVerticalScroll", Changed)
        else
            state.range = Safety.Read(frame, "GetVerticalScrollRange")
            hooksecurefunc(frame, "SetVerticalScroll", SetterChanged)
        end
        if Safety.Read(frame, "GetScript", "OnScrollRangeChanged") then frame:HookScript("OnScrollRangeChanged", RangeChanged) end
        Safety.HookScript(frame, "OnHide", Hidden)
    end
    state.snapToTop, state.nativeMail = renderOnly, nativeMail
    state.owners[owner] = true
    if Safety.CanCreateRegions(bar) and Safety.HasMethod(bar, "HookScript") then
        state.bar = bar
        if not bars[bar] then
            bars[bar] = true
            Safety.HookScript(bar, "OnShow", BarShown)
            Safety.HookScript(bar, "OnHide", BarHidden)
        end
        if Safety.Read(bar, "IsVisible") == true then shownBars[bar] = true end
        Watch()
    end
    return true
end

function Legacy.ReleaseOwner(owner)
    NS.ScrollMotion.ReleaseOwner(owner)
    for _, state in pairs(Legacy.states) do
        state.owners[owner] = nil
        if not next(state.owners) then Stop(state) end
    end
    for bar in pairs(shownBars) do
        if not Owned(bar) then shownBars[bar] = nil end
    end
    Watch()
end
local function StopAll(combat)
    for state in pairs(Legacy.active) do
        if not combat or not Safety.CanCreateRegions(state.target)
            or not Safety.CanCreateRegions(state.current.target) then Stop(state) end
    end
end
-- PLAYER_REGEN_DISABLED arrives before lockdown is on, so combat is passed in.
local function OnEvent(_, event, button)
    if event == "GLOBAL_MOUSE_DOWN" then DragDown(button)
    elseif event == "GLOBAL_MOUSE_UP" then DragReleased(button)
    elseif event == "PLAYER_REGEN_DISABLED" then StopAll(true) Watch()
    else Watch() end
end
local function SettingsChanged()
    StopAll()
    Watch()
end
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", OnEvent)
NS.Registry.AddListener(Legacy, SettingsChanged)
