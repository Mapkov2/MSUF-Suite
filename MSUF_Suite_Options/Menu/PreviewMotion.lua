local _, P = ...
-- The shared preview animation driver (pattern v2 items 9 and 14). A preview
-- owns ONE driver. It runs only while the preview is visible, out of combat,
-- not paused by the page and something animates; it stops on hide, in combat
-- and when the page pauses it (compact strip, Compare). Nothing runs while
-- idle: the driver frame has no OnUpdate then.
--
--   local motion = P.PreviewMotion.New(parent, opts)
--     parent        the preview frame; the driver frame is its child, so it
--                   hides (and stops) with it
--     opts.fps      Lua ticks per second (default 30): an accumulator, so a
--                   fast client does not run the movers more often
--     opts.combat() refusal test (default P.Combat)
--     opts.paused() true while the page shows no live sample or is busy (a
--                   resize gesture): the movers wait (optional)
--     opts.rest(motion) on Stop (hide, combat): the page puts its samples back
--                   to their resting state (optional)
--   motion:Track(key, tick)   a Lua mover: tick(dt, motion) runs at most fps
--                             times a second and returns true to keep running.
--                             Movers touch only the regions that move.
--   motion:Untrack(key)
--   motion:Group(key, group)  an engine AnimationGroup (flash, pulse, shake):
--                             played while the driver may run, stopped else.
--                             Group(key, nil) forgets it (and stops it).
--   motion:Cooldown(key, cooldown, duration, offset)  an engine swipe that
--                             loops (OnCooldownDone restarts it), started offset
--                             seconds in; nil cooldown forgets.
--   motion:Refresh()          arms or disarms after the page painted
--   motion:Stop()             disarms, stops every engine animation and calls
--                             opts.rest
--   motion.armed              whether the OnUpdate is installed
--   P.PreviewMotion.Pulse(region, from, to, duration)  a bouncing alpha group
--   P.PreviewMotion.Shake(region, strength)            a one-shot side shake
-- Engine AnimationGroups and Cooldown frames animate without Lua; the Lua
-- mover is only for what the engine cannot draw (a cast's fill and timer
-- text, an aura's countdown digits).
local Motion = {}
Motion.__index = Motion
local Driver = {}
P.PreviewMotion = Driver
local SHAKE_TIMES, SHAKE_OFFSETS = { .05, .10, .05 }, { .5, -1, .5 }

local function Now() return GetTime and GetTime() or 0 end

function Motion:Allowed()
    local frame = self.frame
    if not frame:IsVisible() or self.combat() then return false end
    return not (self.opts.paused and self.opts.paused())
end

local function Tick(frame, elapsed)
    local self = frame.motion
    self.acc = self.acc + (elapsed or 0)
    if self.acc < self.step then return end
    local dt = self.acc
    self.acc = 0
    -- Paused (a gesture in progress): the movers wait; the next Refresh or tick goes on.
    local paused = self.opts.paused
    if paused and paused() then return end
    local running = false
    for key, tick in pairs(self.movers) do
        if tick(dt, self) then running = true else self.movers[key] = nil end
    end
    if not running then self:Disarm() end
end

function Motion:Disarm()
    if not self.armed then return end
    self.armed = false
    self.frame:SetScript("OnUpdate", nil)
end

local function Arm(self)
    if self.armed then return end
    self.armed, self.acc = true, 0
    self.frame:SetScript("OnUpdate", Tick)
end

local function StartCooldown(entry, first)
    entry.cooldown:SetCooldown(Now() - (first and entry.offset or 0), entry.duration)
end

-- Engine animations follow the same gate as the Lua movers.
local function Engine(self, allowed)
    for _, group in pairs(self.groups) do
        local playing = group:IsPlaying()
        if allowed and not playing then group:Play() elseif not allowed and playing then group:Stop() end
    end
    for _, entry in pairs(self.cooldowns) do
        if allowed and not entry.running then
            entry.running = true
            StartCooldown(entry, true)
        elseif not allowed and entry.running then
            entry.running = false
            entry.cooldown:Clear()
        end
    end
end

function Motion:Refresh()
    local allowed = self:Allowed()
    Engine(self, allowed)
    if allowed and next(self.movers) then Arm(self) else self:Disarm() end
    return self.armed
end

function Motion:Stop()
    self:Disarm()
    Engine(self, false)
    local rest = self.opts.rest
    if rest then rest(self) end
end

function Motion:Track(key, tick)
    self.movers[key] = tick
end

function Motion:Untrack(key)
    self.movers[key] = nil
    if not next(self.movers) then self:Disarm() end
end

function Motion:Group(key, group)
    local old = self.groups[key]
    if old == group then return group end
    if old and old:IsPlaying() then old:Stop() end
    self.groups[key] = group
    return group
end

function Motion:Cooldown(key, cooldown, duration, offset)
    local old = self.cooldowns[key]
    if old and old.cooldown ~= cooldown then
        if old.running then
            old.running = false
            old.cooldown:Clear()
        end
        self.cooldowns[key] = nil
    end
    if not cooldown then return end
    local entry = cooldown.previewMotionLoop
    if not entry then
        entry = { cooldown = cooldown, running = false }
        cooldown.previewMotionLoop = entry
        cooldown:SetScript("OnCooldownDone", function()
            if entry.running and entry.owner:Allowed() then StartCooldown(entry) end
        end)
    end
    entry.owner, entry.duration, entry.offset = self, duration or 12, offset or 0
    self.cooldowns[key] = entry
end

-- The driver frame registers combat only while it shows: a closed preview
-- holds no event and no timer.
local function Watch(self)
    local frame = self.frame
    frame:SetScript("OnShow", function()
        frame:RegisterEvent("PLAYER_REGEN_DISABLED")
        frame:RegisterEvent("PLAYER_REGEN_ENABLED")
        self:Refresh()
    end)
    frame:SetScript("OnHide", function()
        frame:UnregisterEvent("PLAYER_REGEN_DISABLED")
        frame:UnregisterEvent("PLAYER_REGEN_ENABLED")
        self:Stop()
    end)
    frame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then self:Stop() else self:Refresh() end
    end)
    if frame:IsVisible() then
        frame:RegisterEvent("PLAYER_REGEN_DISABLED")
        frame:RegisterEvent("PLAYER_REGEN_ENABLED")
    end
end

function Driver.New(parent, opts)
    opts = opts or {}
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(1, 1)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT")
    local self = setmetatable({ frame = frame, opts = opts, movers = {}, groups = {}, cooldowns = {},
        step = 1 / (opts.fps or 30), acc = 0, armed = false,
        combat = opts.combat or P.Combat or function() return false end }, Motion)
    frame.motion = self
    Watch(self)
    return self
end

-- A bouncing alpha pulse (flash, flare, execute pulse): built once per region.
function Driver.Pulse(region, from, to, duration)
    local group = region:CreateAnimationGroup()
    local fade = group:CreateAnimation("Alpha")
    fade:SetFromAlpha(from or .3)
    fade:SetToAlpha(to or 1)
    fade:SetDuration(duration or .5)
    group:SetLooping("BOUNCE")
    return group
end

-- The interrupt shake of the castbar (MSUF_Suite_Nameplates/CastAppearance.lua):
-- three side steps that end where they began. With a pause the group repeats
-- after it (a still step), so a sample shows the shake again without Lua.
function Driver.Shake(region, strength, pause)
    local group = region:CreateAnimationGroup()
    local steps = {}
    for index = 1, #SHAKE_TIMES do
        local move = group:CreateAnimation("Translation")
        move:SetOrder(index)
        move:SetDuration(SHAKE_TIMES[index])
        steps[index] = move
    end
    group.previewShakeSteps = steps
    Driver.SetShake(group, strength)
    if pause then
        local hold = group:CreateAnimation("Translation")
        hold:SetOrder(#SHAKE_TIMES + 1)
        hold:SetDuration(pause)
        hold:SetOffset(0, 0)
        group:SetLooping("REPEAT")
    end
    return group
end

-- A new strength for a shake group (the castbar setting changed).
function Driver.SetShake(group, strength)
    if group.previewShakeStrength == strength then return end
    group.previewShakeStrength = strength
    for index, move in ipairs(group.previewShakeSteps) do move:SetOffset((strength or 8) * SHAKE_OFFSETS[index], 0) end
end
