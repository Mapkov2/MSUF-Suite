local _, NS = ...

-- One bounded spring clock for owned artwork. Nothing runs between gestures;
-- channels, callbacks and the active list are reused when a gesture retargets.
local Motion = { active = {}, engaged = {}, deferred = {}, count = 0, combat = false }
NS.Motion = Motion
local Safety = NS.Safety
local exp, abs = math.exp, math.abs
local clock = CreateFrame("Frame")
clock:Hide()
local driving = false

function Motion.WindowEnabled()
    local db = NS.DB
    local theme = db and db.theme
    return theme ~= nil and db.enabled ~= false and theme.reduceMotion ~= true
        and NS.Theme.GetWindowAnimationMode() ~= "off"
end

function Motion.Enabled(spec)
    local db = NS.DB
    local theme = db and db.theme
    if not theme or db.enabled == false or theme.reduceMotion == true then return false end
    if spec and spec.windowAnimation then return NS.Theme.GetWindowAnimationMode() == "extended" end
    return theme.menuAnimations ~= false
        and (not spec or spec.motion ~= false and (not spec.ownedArt or spec.motion == true))
end

-- Palette snapshots exist before their first transition. Promote that same
-- per-surface record only when it animates; later gestures reuse its channels.
function Motion.New(state, paint, safe, reset, record)
    record = record or {}
    if record.channels then return record end
    record.state, record.paint, record.safe, record.reset = state, paint, safe, reset
    -- Palette transitions interpolate every color from a single progress value.
    local channels = { moving = {} }
    for index = 1, record.palette and 1 or 7 do
        channels[index] = { value = 0, target = 0, velocity = 0 }
    end
    if not record.palette then channels[7].value, channels[7].target = 1, 1 end
    record.channels = channels
    return record
end

function Motion.Restore(record)
    local protected = Safety.GetAccessibleProtection(record.state.target)
    if protected == nil then return end
    if protected and (Motion.combat or NS.IsCombatLocked()) then
        Motion.deferred[record] = true
    else
        Motion.deferred[record] = nil
        record.paint(record)
    end
end

local function Remove(record)
    local index = record.index
    if not index then return end
    local last = Motion.active[Motion.count]
    if last ~= record then
        Motion.active[index] = last
        last.index = index
    end
    Motion.active[Motion.count] = nil
    record.index = nil
    Motion.count = Motion.count - 1
    if Motion.count == 0 then
        driving = false
        clock:SetScript("OnUpdate", nil)
        clock:Hide()
    end
end

local function FinishStop(record, first)
    Remove(record)
    local channels = record.channels
    for index = first, #channels do
        local channel = channels[index]
        channel.value, channel.velocity = channel.target, 0
    end
    if not record.palette and channels[5].target == 0 and channels[6].target == 0 then Motion.engaged[record] = nil end
    record.reset(record)
end

function Motion.Stop(record)
    FinishStop(record, 1)
end

function Motion.Clear(record)
    local channels = record.channels
    for index = 1, record.palette and 1 or 7 do
        local channel, target = channels[index], index == 7 and 1 or 0
        channel.target, channel.value, channel.velocity = target, target, 0
    end
    record.focused, record.state.hovered = false, false
    -- Only extension channels still need to settle.
    FinishStop(record, 8)
end

local function Step(_, elapsed)
    local decay = exp(-65 * elapsed)
    for index = Motion.count, 1, -1 do
        local record = Motion.active[index]
        if not Motion.Enabled(record.policy or record.state.spec) or not record.safe(record) then
            Motion.Clear(record)
        else
            record.age = record.age + elapsed
            local moving = false
            local channels = record.channels.moving
            for channelIndex = 1, #channels do
                local channel = channels[channelIndex]
                local delta = channel.value - channel.target
                local carry = channel.velocity + 65 * delta
                channel.value = channel.target + (delta + carry * elapsed) * decay
                channel.velocity = (channel.velocity - 65 * carry * elapsed) * decay
                moving = moving or abs(channel.value - channel.target) > 0.001
                    or abs(channel.velocity) > 0.01
            end
            if not moving or record.age >= record.duration then Motion.Stop(record)
            else record.paint(record) end
        end
    end
end

function Motion.Set(record, index, target, seed)
    local channel = record.channels[index]
    channel.target = target
    if seed ~= nil then channel.value, channel.velocity = seed, 0 end
    -- A live retarget also accepts Set without a following Play. Keep the
    -- same channel order; resting entries may stay until the next gesture.
    if record.index and not channel.scheduled and (channel.value ~= channel.target or channel.velocity ~= 0) then
        local list, position = record.channels.moving, 1
        for earlier = 1, index - 1 do
            if record.channels[earlier].scheduled then position = position + 1 end
        end
        for cursor = #list, position, -1 do
            list[cursor + 1] = list[cursor]
        end
        list[position], channel.scheduled = channel, true
    end
end

-- Small residuals keep evolving; only exact rest is omitted. The list is
-- prepared per gesture and reused without allocations during its frames.
local function PrepareChannels(record)
    local channels = record.channels
    local list, count, moving = channels.moving, 0, false
    for index = 1, #channels do
        local channel = channels[index]
        channel.scheduled = channel.value ~= channel.target or channel.velocity ~= 0
        if channel.scheduled then
            count = count + 1
            list[count] = channel
            moving = moving or abs(channel.value - channel.target) > 0.001 or abs(channel.velocity) > 0.01
        end
    end
    for index = count + 1, #list do list[index] = nil end
    return moving
end

function Motion.Play(record, duration)
    if not Motion.Enabled(record.policy or record.state.spec) or not record.safe(record) then
        Motion.Clear(record)
        return
    end
    if not PrepareChannels(record) then
        Motion.Stop(record)
        return
    end
    record.age, record.duration = 0, duration or 0.14
    if not record.palette and (record.channels[5].target ~= 0 or record.channels[6].target ~= 0) then Motion.engaged[record] = true end
    if not record.index then
        Motion.count = Motion.count + 1
        record.index = Motion.count
        Motion.active[Motion.count] = record
    end
    record.paint(record)
    -- A retarget joins the running driver. The flag is set only after the
    -- driver is attached, so a paint that raised leaves the next Play to start it.
    if not driving and Motion.count > 0 then
        clock:SetScript("OnUpdate", Step)
        clock:Show()
        driving = true
    end
end

function Motion.StopAll(preservePalette)
    for index = Motion.count, 1, -1 do
        local record = Motion.active[index]
        if not (preservePalette and record.palette) then Motion.Clear(record) end
    end
    for record in pairs(Motion.engaged) do Motion.Clear(record) end
end

local function StopUnsafe(record)
    if not record.safe(record) then Motion.Clear(record) end
end

clock:SetScript("OnEvent", function(_, event)
    Motion.combat = event == "PLAYER_REGEN_DISABLED"
    for index = Motion.count, 1, -1 do StopUnsafe(Motion.active[index]) end
    for record in pairs(Motion.engaged) do StopUnsafe(record) end
    if not Motion.combat then
        for record in pairs(Motion.deferred) do record.reset(record) end
    end
end)
clock:RegisterEvent("PLAYER_REGEN_DISABLED")
clock:RegisterEvent("PLAYER_REGEN_ENABLED")
NS.Registry.AddListener(Motion, function(_, domain, key)
    if domain == "readability" then return end
    local palette = domain == "profile" or domain == "theme"
        and (key == "preset" or key == "look" or key == "colors")
    Motion.StopAll(palette)
end)
