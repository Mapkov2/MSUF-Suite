local root = assert(arg[1], "repository root required"):gsub("\\", "/")
-- Nameplate names in restricted combat (MSUF_Suite_Nameplates/NameText.lua).
-- 2026-11-11 raid trace (300 s, 24 players): the CompactUnitFrame_UpdateName
-- post-hook ran 54,237 times; 24,911 of them reached a mapped plate whose
-- name was secret, so nothing could be painted and the state was dropped to
-- its unit mapping (ForgetPlain) every time, a pairs() walk that removes
-- nothing new after the first one. This contract holds:
--   * budget: a secret native update of a plate that holds no captured name
--     stays under the VM instruction budgets in NameText.lua and the shared safety wrappers, walks no table
--     (no pairs()/next()) and skips the shown query after a settled secret name;
--   * frames: that update runs the hook alone, no other Lua function of
--     NameText.lua (2026-11-15 raid trace: 10,213 of 24,848 hook runs each
--     entered ReadLabel, 10,169 Protected; 10,153 then read a secret name);
--   * premise: a state without the captured mark (a Capture that succeeded
--     since the last Clear; raw alone is not it, a shown label without text
--     captures nil) holds no field but unit, scope, look and nativeDirty,
--     after every step of a random walk through native updates (secret, nil
--     and plain names), skin passes, releases and settings;
--   * equivalence: the same walk on a copy of NameText.lua whose ForgetPlain
--     always clears (the code before the trace) ends every step with the
--     same label text, colors, writes and state.
local SOURCE = root .. "/MSUF_Suite_Nameplates/NameText.lua"
local SECRET = setmetatable({}, { __tostring = function() return "<secret>" end })
local IDLE_BUDGET, COMBAT_BUDGET = 63, 79
local idleSpent, combatSpent
local checks = 0
local function Check(value, message)
    checks = checks + 1
    if not value then error(message, 2) end
end

local function ReadSource()
    local file = assert(io.open(SOURCE, "rb"))
    local text = file:read("*a"):gsub("\r\n", "\n")
    file:close()
    return text
end

-- One NameText instance with its own frames, counters and settings.
local function Instance(text, name, config)
    local world = { combat = false, natives = 0, writes = 0, gen = 0 }
    local isSecret = function(v)
        world.secretChecks = (world.secretChecks or 0) + 1
        return rawequal(v, SECRET)
    end
    local function Public(value) return not isSecret(value) end
    local function IsForbidden(frame)
        return frame and type(frame.IsForbidden) == "function" and frame:IsForbidden() == true
    end
    -- Count the Lua wrappers that the old path called. The client mock
    -- methods and its secret predicate stand in for C functions.
    local wrappers = { [Public] = true, [IsForbidden] = true }
    local S = {
        Public = Public,
        Finite = function(v) return not rawequal(v, SECRET) and type(v) == "number" and v == v end,
    }
    -- Compiled looks carry an id so two instances compare by meaning; the
    -- formatter and the color painter write their own fields into the state,
    -- as the host's do (MSUF_Suite/Core/NameplateText.lua PaintColor).
    local colors = { Finite = S.Finite, HasSecretValues = hasanysecretvalues }
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateText.lua"))("Suite", colors)
    local Text = colors.NameplateText
    function Text.Compile(config, prefix)
        world.gen = world.gen + 1
        return { id = prefix .. world.gen, enabled = config.format == true or config.limit ~= nil,
            max = config.limit, displayName = config.format == true,
            customColor = config.color == true or config[prefix .. "Color"] == true,
            colorPainter = config.painter,
            shared = config.shared and { id = "shared" .. world.gen, text = config.sharedText } or nil }
    end
    local custom = { r = .1, g = .2, b = .3 }
    function Text.CustomNameColor(look) return look and look.customColor and custom or nil end
    function Text.FontStyle() return { size = 12 } end
    function Text.ResolveSize() return 12 end
    -- A label without text formats to nil, as the host's (Portable.Format).
    function Text.Format(state, value, look)
        state.formatMemo = look.id
        if not look.enabled then return value end
        if type(value) ~= "string" then return nil end
        return "<" .. value .. ">"
    end
    function Text.PaintColor(label, state, look, unit)
        state.MSUFSpec, state.MSUFUnitKey = look.shared, unit
        if world.refuseColor then return false end
        label:SetTextColor(.1, .2, .3, 1)
        return true
    end
    local NS = {
        Suite = S, NameplateText = Text, Finite = S.Finite, HasSecretValues = colors.HasSecretValues,
        IsSecret = function(v) return rawequal(v, SECRET) end, IsSecret = isSecret,
        Safety = { IsForbidden = IsForbidden },
        IsCombatLocked = function()
            world.lockReads = (world.lockReads or 0) + 1
            world.natives = world.natives + 1
            return world.combat
        end,
    }
    local label = { value = "Ravenous Shadowcaster", r = .9, g = .7, b = .5, a = 1, shown = true }
    function label:GetText()
        world.natives = world.natives + 1
        world.textReads = (world.textReads or 0) + 1
        return self.value
    end
    local callback
    function label:SetText(v) world.writes = world.writes + 1 self.value = v end
    function label:GetTextColor() world.natives = world.natives + 1 return self.r, self.g, self.b, self.a end
    function label:SetTextColor(r, g, b, a) world.writes = world.writes + 1 self.r, self.g, self.b, self.a = r, g, b, a or 1 end
    function label:IsShown() world.natives = world.natives + 1 return self.shown end
    function label:IsForbidden() world.natives = world.natives + 1 return self.forbidden or false end
    function label:IsProtected() world.natives = world.natives + 1 return self.protected or false end
    local uf = { name = label }
    uf.IsForbidden = label.IsForbidden
    function uf:IsProtected() world.natives = world.natives + 1 return self.protected or false end
    hooksecurefunc = function(hooked, fn)
        assert(hooked == "CompactUnitFrame_UpdateName", "unexpected name setter hook")
        callback = fn
    end
    NS.AnchorPoints, NS.AnchorLabels = {}, {}
    for _, source in ipairs({ "NameplateExtensions", "Catalog/NameplateKindData", "NameplateKinds" }) do
        assert(loadfile(root .. "/MSUF_Suite/Core/" .. source .. ".lua"))("Suite", NS)
    end
    local private = { NS = NS, Suite = S, Layout = { NameLimits = function() end },
        FriendlyNames = { OwnsColor = function() return false end }, Mode = { LOOK_BLIZZARD = 2 },
        PlateScope = function(frame) return frame.scope end }

    local chunk = assert(loadstring(text, "@" .. name))
    chunk("MSUF_Suite_Nameplates", private)
    local Names = private.NameText
    config = config or { enemy = true, friendly = true, format = true, color = true }
    local module = { active = true, config = config, pendingPlates = {}, activeUnits = { nameplate1 = uf } }
    Names.Bind(module)
    function world.Configure(views)
        NS.NameplateKinds.Resolve(views)
        Names.Configure()
    end
    function world.Apply(frame, side, unit, scope)
        frame.scope = scope or side
        return Names.Apply(frame, side, unit)
    end
    world.Configure(config)
    world.wrappers = wrappers
    world.Names, world.config, world.module, world.label, world.uf, world.source = Names, config, module, label, uf, "@" .. name
    function world.Native() if callback then callback(uf) end end
    function world.Hooked() return callback ~= nil end
    return world
end

local function Plain(state)
    for key in pairs(state) do
        if key ~= "unit" and key ~= "scope" and key ~= "look" and key ~= "nativeDirty" then return false, key end
    end
    return true
end

------------------------------------------------------------------ budget
local function Measure(w, budget, nativeBudget)
    local instructions, walks, frames, source = 0, 0, 0, w.source
    local natives, writes = w.natives, w.writes
    debug.sethook(function(event)
        if event == "call" then
            local info = debug.getinfo(2, "Sf")
            local fn = info.func
            if fn == pairs or fn == next then walks = walks + 1 end
            if info.source == source then frames = frames + 1 end
        else
            local info = debug.getinfo(2, "Sf")
            if info.source == source or w.wrappers[info.func] then instructions = instructions + 1 end
        end
    end, "c", 1)
    w.Native()
    debug.sethook()
    Check(walks == 0, "repeated secret updates must not walk the state table")
    Check(frames == 1, "secret update entered " .. frames .. " Lua functions of NameText.lua (the hook alone is 1)")
    Check(w.natives - natives == nativeBudget, "repeated secret update made an unexpected number of native calls")
    Check(instructions > 0 and instructions <= budget, "secret update ran " .. instructions
        .. " VM instructions (budget " .. budget .. ")")
    Check(rawequal(w.label.value, SECRET) and w.writes == writes, "a secret name was written over")
    return instructions
end

local text = ReadSource()
do
    local options = { enemy = true, limit = 12 }
    local w = Instance(text, "NameText.lua", options)
    local limit = w.Names.limits.enemy
    Check(limit and math.abs(limit.pixels - 86.4) < .0001, "shortening did not compile the configured width")
    Check(not w.Names.inUse and not w.Hooked(), "shortening activated the name painter")
    local natives, checks = w.natives, w.secretChecks
    w.Apply(w.uf, "enemy", "nameplate1")
    for _ = 1, 100 do
        w.label.value = "Public name"
        w.Native()
        w.label.value = SECRET
        w.Native()
    end
    Check(w.natives == natives and w.secretChecks == checks and w.writes == 0 and not w.Names.states[w.uf],
        "width-only names ran native text handling")
end

do
    local w = Instance(text, "NameText.lua", { enemy = true, friendly = true, friendlyColor = true, limit = 12 })
    Check(w.Hooked(), "the friendly color still needs the native paint hook")
    w.Apply(w.uf, "enemy", "nameplate1")
    local natives = w.natives
    for _ = 1, 100 do w.Native() end
    Check(w.natives == natives and w.writes == 0, "the other side's paint hook probed shortening-only names")
end

do
    local w = Instance(text, "NameText.lua")
    w.Apply(w.uf, "enemy", "nameplate1")
    local state, writes = w.Names.states[w.uf], w.writes
    w.config.format, w.config.color, w.config.limit = false, false, 12
    w.combat, w.label.protected = true, true
    w.Configure(w.config)
    w.Apply(w.uf, "enemy", "nameplate1")
    w.Native()
    Check(state.formatted and state.tinted and w.writes == writes and w.module.pendingPlates[w.uf],
        "switching to shortening lost a pending protected format or tint restore")
    w.combat, w.label.protected = false, false
    w.Apply(w.uf, "enemy", "nameplate1")
    Check(w.label.value == "Ravenous Shadowcaster" and w.label.r == .9 and not state.formatted and not state.tinted,
        "leaving combat did not give the native name and tint back")
end

do
    local w = Instance(text, "NameText.lua", { enemy = true, format = true })
    w.Apply(w.uf, "enemy", "nameplate1")
    Check(w.label.value == "<Ravenous Shadowcaster>", "the public name was not formatted")
    Check(w.textReads == 1, "initial application reread a public native name")
    w.label.value = SECRET
    w.Native()
    local state = w.Names.states[w.uf]
    Check(state.raw == nil and state.unit == "nameplate1" and state.look ~= nil and Plain(state),
        "a secret name did not drop the state to its unit mapping")
    idleSpent = Measure(w, IDLE_BUDGET, 4)
    -- Neither widget is protected in this case, so both checks run.
    w.combat = true
    combatSpent = Measure(w, COMBAT_BUDGET, 6)
end

do
    local w = Instance(text, "NameText.lua")
    w.Apply(w.uf, "enemy", "nameplate1")
    w.combat, w.label.protected = true, true
    -- Blizzard writes the same raw name but a new color during lockdown.
    -- The public name comparison alone cannot detect that native change.
    w.label.value, w.label.r, w.label.g, w.label.b, w.label.a = "Ravenous Shadowcaster", .5, .5, .5, .8
    local writes = w.writes
    w.Native()
    Check(w.module.pendingPlates[w.uf] and w.writes == writes, "protected native update was not deferred")
    w.combat, w.label.protected = false, false
    w.Apply(w.uf, "enemy", "nameplate1")
    w.config.format, w.config.color = false, false
    w.Configure(w.config)
    Check(w.label.value == "Ravenous Shadowcaster" and w.label.r == .5 and w.label.g == .5
        and w.label.b == .5 and w.label.a == .8, "protected replay lost the new native color for the same name")
end

do
    local w = Instance(text, "NameText.lua")
    w.Apply(w.uf, "enemy", "nameplate1")
    w.combat, w.uf.protected, w.label.value = true, true, SECRET
    local writes, reads = w.writes, w.textReads
    w.Native()
    Check(w.module.pendingPlates[w.uf] and w.writes == writes and w.textReads == reads,
        "protected secret update was not deferred without reading or writing the label")
    w.combat, w.uf.protected = false, false
    -- The client exposes the name before a new native update is observed.
    w.label.value, w.label.r = "Ravenous Shadowcaster", .6
    w.Apply(w.uf, "enemy", "nameplate1")
    Check(w.label.value == "<Ravenous Shadowcaster>", "combat replay skipped a newly readable name")
    w.config.format, w.config.color = false, false
    w.Configure(w.config)
    Check(w.label.r == .6, "combat replay retained the previous native color")
end

do
    local w = Instance(text, "NameText.lua")
    w.Apply(w.uf, "enemy", "nameplate1")
    local writes, reads = w.writes, w.textReads
    for _, object in ipairs({ w.uf, w.label }) do
        object.forbidden = true
        w.Native()
        object.forbidden = SECRET
        w.Native()
        w.Apply(w.uf, "enemy", "nameplate1")
        object.forbidden = nil
    end
    w.label.shown = SECRET
    w.Names.Invalidate(w.uf)
    w.Native()
    w.Apply(w.uf, "enemy", "nameplate1")
    w.label.shown, w.combat = true, true
    for _, object in ipairs({ w.uf, w.label }) do
        object.protected = SECRET
        w.Native()
        Check(w.module.pendingPlates[w.uf], "secret protection did not defer the update")
        w.module.pendingPlates[w.uf], object.protected = nil, nil
    end
    Check(w.writes == writes and w.textReads == reads, "an inaccessible label's text was read or written")
end

do
    local w = Instance(text, "NameText.lua")
    w.label.shown = false
    w.Apply(w.uf, "friendly", "nameplate1")
    w.label.shown = true
    w.Native()
    Check(w.label.r == .1, "the first visible native refresh missed a name bound while hidden")
end

------------------------------------------------------------------ mixed sides
-- A withheld name still permits color work. A separate withheld color forbids it.
for _, bulk in ipairs({ false, true }) do
    local saved = hasanysecretvalues
    hasanysecretvalues = bulk and function(...)
        for i = 1, select("#", ...) do
            if rawequal(select(i, ...), SECRET) then return true end
        end
        return false
    end or nil
    local w = Instance(text, "NameText.lua")
    hasanysecretvalues = saved
    local label = w.label
    label.value, label.r = SECRET, SECRET
    w.Apply(w.uf, "enemy", "nameplate1")
    Check(w.writes == 0, "a withheld name color was overwritten")
    label.r = .9
    w.Native()
    Check(label.r == .1 and rawequal(label.value, SECRET), "a public color on a withheld name was skipped")
    local writes = w.writes
    w.Native()
    Check(w.writes == writes, "an unchanged withheld-name color was written twice")
    label.a = SECRET
    w.Native()
    Check(w.writes == writes and rawequal(label.a, SECRET), "a withheld alpha was overwritten")
    label.r, label.a = .6, 1
    local reads = w.natives
    w.Native()
    Check(label.r == .1 and w.writes == writes + 1, "Blizzard's color refresh displaced the selected tint")
    Check(w.natives - reads == 6, "a known custom tint was queried again after repaint")
    w.Names.Release(w.uf)
    Check(label.r == .6 and rawequal(label.value, SECRET), "release lost the last readable native color")
end
-- A restricted native update in combat cannot seed the out-of-combat
-- player cache. Keep resolving live colors even for identical native RGB.
do
    local oldSecrets, player, controlled, class = C_Secrets, UnitIsPlayer, UnitPlayerControlled, UnitClass
    C_Secrets = { ShouldUnitIdentityBeSecret = function() return true end }
    UnitIsPlayer, UnitPlayerControlled, UnitClass = function() return false end, function() end, function() end
    local w = Instance(text, "NameText.lua", { enemy = true, shared = true, sharedText = { nameClassColor = true },
        painter = { NameColorRevision = function() return 1 end } })
    w.combat, w.label.value = true, SECRET
    w.Apply(w.uf, "enemy", "nameplate1")
    w.label.r, w.lockReads = .9, 0
    w.Native()
    Check(w.lockReads == 1 and w.label.r == .1, "restricted tint repeated the combat query")
    w.label.r, w.refuseColor = .9, true
    w.Native()
    Check(w.label.r == .9, "a changed resolver reused a stale NPC color")
    C_Secrets, UnitIsPlayer, UnitPlayerControlled, UnitClass = oldSecrets, player, controlled, class
end
-- Only one side colors its names: the other side stays native and must not
-- touch the plate at all, from the skin pass or from the native hook.
do
    local w = Instance(text, "NameText.lua")
    local cfg, l, uf = w.config, w.label, w.uf
    cfg.format, cfg.color, cfg.enemyColor = false, false, true
    w.Configure(cfg)
    local natives, writes = w.natives, w.writes
    for _ = 1, 100 do
        w.Apply(uf, "friendly", "nameplate1")
        w.Native()
    end
    Check(w.natives == natives and w.writes == writes and w.Names.states[uf] == nil,
        "a native-only side read, wrote or mapped the plate")
    w.Apply(uf, "enemy", "nameplate1")
    Check(l.r == .1 and l.value == "Ravenous Shadowcaster", "the owning side did not color the name")
    l.r, l.g, l.b = .9, .7, .5
    natives = w.natives
    w.Native()
    Check(w.natives > natives and l.r == .1, "the owning side's native update was not repainted")
    -- Ownership moves to the other side: exact restore, mapping gone.
    cfg.enemyColor, cfg.friendlyColor = false, true
    w.Configure(cfg)
    local state = w.Names.states[uf]
    Check(l.r == .9 and l.g == .7 and l.b == .5 and state.unit == nil and not state.tinted,
        "a side that stopped owning was not restored and unmapped")
    natives, writes = w.natives, w.writes
    for _ = 1, 100 do
        w.Apply(uf, "enemy", "nameplate1")
        w.Native()
    end
    Check(w.natives == natives and w.writes == writes, "the released side still touched the plate")
    w.Apply(uf, "friendly", "nameplate1")
    Check(l.r == .1, "the newly owning side did not color the name")
    -- Protection blocks the restore: owned values wait for the replay.
    w.combat, l.protected = true, true
    cfg.enemyColor, cfg.friendlyColor = true, false
    writes = w.writes
    w.Configure(cfg)
    Check(state.tinted and l.r == .1 and w.writes == writes and w.module.pendingPlates[uf],
        "a blocked release dropped its owned values or wrote a protected label")
    natives = w.natives
    w.Native()
    Check(w.natives == natives and state.tinted, "the native hook touched a side waiting for its restore")
    w.combat, l.protected = false, false
    w.Apply(uf, "friendly", "nameplate1")
    Check(l.r == .9 and not state.tinted and state.unit == nil, "the replay did not restore and unmap the released side")
end

------------------------------------------------------------------ premise and equivalence
-- The reference is this file with ForgetPlain's early return taken out.
local head = "local function ForgetPlain(state)\n"
local first = text:find(head .. "    if ", 1, true)
local last = first and select(2, text:find("\n        return\n    end\n", first, true))
Check(first and last and not text:find(head, first + 1, true), "ForgetPlain's plain-state return was not found once")
local reference = text:sub(1, first + #head - 1) .. text:sub(last + 1)

local function Describe(value)
    if rawequal(value, SECRET) then return "<secret>" end
    if type(value) == "table" then return value.id and ("look:" .. value.id) or "table" end
    return tostring(value)
end
local function Snapshot(w)
    local parts, keys = {}, {}
    local state = w.Names.states[w.uf]
    if state then
        for key in pairs(state) do keys[#keys + 1] = key end
        table.sort(keys)
        for i = 1, #keys do parts[#parts + 1] = keys[i] .. "=" .. Describe(state[keys[i]]) end
    else
        parts[1] = "no state"
    end
    local l = w.label
    parts[#parts + 1] = "| text=" .. Describe(l.value) .. " rgba=" .. Describe(l.r) .. "," .. Describe(l.g) .. ","
        .. Describe(l.b) .. "," .. Describe(l.a) .. " writes=" .. w.writes .. " natives=" .. w.natives
        .. " pending=" .. tostring(w.module.pendingPlates[w.uf] == true) .. " restore=" .. tostring(w.Names.pendingRestore)
    return table.concat(parts, " ")
end

local NAMES = { "Ancient Twilight Archmage", "Old Native Name" }
local function Step(w, op, a, b)
    local l, uf, cfg = w.label, w.uf, w.config
    if op == 1 then
        if a <= 2 then l.value = SECRET elseif a == 3 then l.value = nil else l.value = NAMES[a - 3] end
        if b == 1 then l.r = SECRET elseif b == 2 then l.r, l.g, l.b, l.a = .9, .7, .5, 1 end
        w.Native()
    elseif op == 2 then
        w.combat = a == 1
    elseif op == 3 then
        uf.protected = a == 1
        l.protected = b == 1
    elseif op == 4 then
        l.shown = a ~= 1
    elseif op == 5 then
        w.Apply(uf, b == 1 and "friendly" or "enemy", a == 1 and "nameplate2" or "nameplate1")
    elseif op == 6 then
        w.Names.Release(uf)
    elseif op == 7 then
        w.Names.Begin(uf)
    elseif op == 8 then
        w.Names.Invalidate(uf)
    elseif op == 9 then
        cfg.format, cfg.color, cfg.shared = a ~= 1, b ~= 1, a == 3
        w.Configure(cfg)
    elseif op == 10 then
        cfg.enemy = a ~= 1
        w.module.activeUnits.nameplate1 = b == 1 and {} or uf
    elseif op == 11 then
        uf.UpdateNameOverride = a == 1 or nil
        w.refuseColor = b == 1
    elseif op == 12 then
        w.Names.FlushRestores()
        for key in pairs(w.module.pendingPlates) do w.module.pendingPlates[key] = nil end
    end
end

-- A protected update in combat marks nativeDirty; the scripted run reaches
-- a secret update of a plain state that still carries that mark (rare in
-- the random walk): map the plate, read a secret name, mark it protected,
-- then read a secret name again unprotected.
local SCRIPT = { { 10, 2, 2 }, { 11, 2, 2 }, { 4, 2, 1 }, { 5, 2, 2 }, { 2, 2, 1 }, { 3, 2, 3 }, { 1, 1, 3 },
    { 2, 1, 1 }, { 3, 1, 3 }, { 1, 1, 3 }, { 3, 2, 3 }, { 1, 1, 3 }, { 9, 2, 2 }, { 1, 3, 2 }, { 1, 1, 3 } }
do
    local new, old = Instance(text, "NameText.lua"), Instance(reference, "NameText-reference.lua")
    math.randomseed(20261111)
    -- Secret updates of a state without a captured name, and of those the
    -- ones that also drop a protected update's nativeDirty mark.
    -- Secret updates after a name-less capture must clear in full (nilSecret,
    -- tintedSecret with a colour painted on it).
    local plainSecret, dirtySecret, nilSecret, tintedSecret, steps = 0, 0, 0, 0, 0
    local function Run(op, a, b)
        steps = steps + 1
        local state = new.Names.states[new.uf]
        if op == 1 and a <= 2 and state and state.captured and state.raw == nil then
            nilSecret = nilSecret + 1
            if state.tinted then tintedSecret = tintedSecret + 1 end
        end
        if op == 1 and a <= 2 and state and not state.captured and state.unit then
            plainSecret = plainSecret + 1
            local blocked = new.combat and (new.uf.protected or new.label.protected)
            if state.nativeDirty and not blocked then dirtySecret = dirtySecret + 1 end
        end
        Step(new, op, a, b)
        Step(old, op, a, b)
        state = new.Names.states[new.uf]
        if state and not state.captured then
            local plain, key = Plain(state)
            Check(plain, "step " .. steps .. ": a state without a captured name holds " .. tostring(key))
        end
        local got, want = Snapshot(new), Snapshot(old)
        Check(got == want, "step " .. steps .. " (op " .. op .. "," .. a .. "," .. b .. ") differs from the full clear:\n  new "
            .. got .. "\n  old " .. want)
    end
    for step = 1, 40000 do
        local op, a, b = math.random(1, 12), math.random(1, 5), math.random(1, 3)
        if op ~= 1 and math.random() < .6 then op = 1 end
        Run(op, a, b)
        if step % 250 == 0 then
            for i = 1, #SCRIPT do Run(SCRIPT[i][1], SCRIPT[i][2], SCRIPT[i][3]) end
        end
    end
    Check(plainSecret > 1000 and dirtySecret > 50 and nilSecret > 100 and tintedSecret > 50,
        "the walk reached the secret plain-state path only " .. plainSecret .. " times (" .. dirtySecret
        .. " with a nativeDirty mark), a name-less capture " .. nilSecret .. " (" .. tintedSecret .. " tinted)")
end
for _, sample in ipairs({ { "enemy", "enemy" }, { "neutral", "enemy" },
        { "friendly", "friendly" }, { "friendlyNpc", "friendly" } }) do
    local scope, side = sample[1], sample[2]
    local w = Instance(text, "NameText.lua", { enemy = true, friendly = true, format = true })
    w.Apply(w.uf, side, "nameplate1", scope)
    Check(w.Names.states[w.uf].scope == scope, "missing " .. scope .. " mapping")
    w.label.value = SECRET
    w.Native()
    local idle = Measure(w, IDLE_BUDGET, 4)
    w.combat = true
    local combat = Measure(w, COMBAT_BUDGET, 6)
    Check(idle == idleSpent and combat == combatSpent, "unexpected type-dependent work for " .. scope)
    print(("Nameplate %s secret hook: %d VM idle, %d in combat"):format(scope, idle, combat))
end
print("Nameplates secret names: " .. checks .. " checks passed (secret update " .. idleSpent .. "/" .. IDLE_BUDGET
    .. " VM instructions idle, " .. combatSpent .. "/" .. COMBAT_BUDGET .. " in combat)")
