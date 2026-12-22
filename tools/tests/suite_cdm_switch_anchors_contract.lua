-- Layouts that attach the cooldown bars in another order. A specialization
-- switch, a profile, an Undo or a pasted setup changes several "Attach to"
-- values at once, and a bar that was off comes back with the anchor it had.
-- The client refuses an anchor to a frame that hangs from the anchored one, so
-- both layouts being free of loops is not enough: every bar must find its place
-- while the others still hang where the old layout put them. Runs the real
-- runtime on Retail and WoW Forever with that rule added to the frame stubs.
local root = assert(arg[1], "repository root required")
local file = assert(io.open(root .. "/tools/tests/suite_cooldown_manager_contract.lua", "rb"))
local source = file:read("*a"):gsub("\r\n", "\n")
file:close()
source = source:sub(1, assert(source:find("------------------------------------------------------------------ enable: capture", 1, true)) - 1)
local RETAIL = 'Family="Mainline",Flavor="Mainline",IsRetail=true'
local checks = [=[
------------------------------------------------------------------ the client's anchors
-- points[frame][point] is what it is anchored to at this moment.
local points = setmetatable({}, { __mode = "k" })
local cleared, placed, refuse = {}, {}, nil
local function HangsFrom(region, goal, seen)
    if region == goal then return true end
    if seen[region] then return false end
    seen[region] = true
    for _, relative in pairs(points[region] or {}) do
        if HangsFrom(relative, goal, seen) then return true end
    end
    return false
end
local function Anchor(frame, point, relative)
    if type(relative) ~= "table" then relative = frame.parent end
    if refuse == frame or HangsFrom(relative, frame, {}) then
        refuse = nil
        error("Action[SetPoint] failed because[Cannot anchor to a region dependent on it]", 3)
    end
    points[frame] = points[frame] or {}
    points[frame][point] = relative
end
local SetPoint, SetAllPoints, ClearAllPoints = Widget.SetPoint, Widget.SetAllPoints, Widget.ClearAllPoints
function Widget:SetPoint(point, relative, ...)
    Anchor(self, point, relative)
    placed[self] = (placed[self] or 0) + 1
    return SetPoint(self, point, relative, ...)
end
function Widget:SetAllPoints(relative)
    points[self] = nil
    Anchor(self, "ALL", relative)
    return SetAllPoints(self, relative)
end
function Widget:ClearAllPoints()
    points[self], cleared[self] = nil, (cleared[self] or 0) + 1
    return ClearAllPoints(self)
end

------------------------------------------------------------------ the module as the controller starts it
assert(Suite.Client.isForever == (CLIENT == "Forever"), "the harness runs the wrong client")
-- Forever reads the learned rank of a spell through it.
C_SpellBook.IsSpellKnown = function(spell) return known[spell] == true end
local config = S.Config(ID)
module.config, module.context = config, S.NewContext(ID)
C_AddOns = { DoesAddOnExist = function() return true end, GetAddOnEnableState = function() return 2 end,
    IsAddOnLoaded = function(name) return name == "MSUF_Suite" or name == "MSUF_Suite_Modules" or name == ADDON end }
UnitGUID = function() return "Player-1-1" end
dispatch.expect = true
S.started = true
assert(S.Set(ID, "enabled", true))
S.Apply(ID)
local function Settle() Run() Run() Run() end
local INDEX, FREE = Suite.CDM.SLOT_INDEX, Suite.CDM.ANCHOR.FREE
local BARS = { "ess", "uti", "buf", "bar" }
local function Value(target) return target and INDEX[target] + FREE or FREE end
local function Attach(layout)
    local values = {}
    for i = 1, #BARS do values[BARS[i] .. "_anchor"] = Value(layout[BARS[i]]) end
    return values
end
-- Every bar that is on has one point, on the bar the layout names (`layout`:
-- bar to parent, none for a free one), and the chain ends at the screen.
local function Check(label, layout)
    label = CLIENT .. ", " .. label .. ": "
    assert(#dispatch.errors == 0, label .. tostring(dispatch.errors[1]))
    for i = 1, #BARS do
        local slot = BARS[i]
        if C.views[slot].on then
            local frame, parent, count, relative = C.bars[slot].frame, layout[slot], 0, nil
            for _, target in pairs(points[frame] or {}) do count, relative = count + 1, target end
            assert(count == 1, label .. slot .. " has " .. count .. " points")
            assert(relative == (parent and C.bars[parent].attachSurface or UIParent), label .. slot .. " hangs from the wrong frame")
            assert(HangsFrom(frame, UIParent, {}), label .. slot .. " is not on the screen")
        end
    end
end
local SHIPPED = { uti = "ess", buf = "uti", bar = "buf" }
Settle()
Check("shipped layout", SHIPPED)

------------------------------------------------------------------ specialization switch
local function Spec(index)
    specIndex = index
    assert(Fire("ACTIVE_PLAYER_SPECIALIZATION_CHANGED"))
    Settle()
end
local BETWEEN = { buf = "ess", uti = "buf", bar = "buf" }
assert(config.specPositions == true, "bar layouts are saved per specialization by default")
Spec(1)
assert(S.Set(ID, "buf_anchor", Value("ess")))
Settle()
assert(S.Set(ID, "uti_anchor", Value("buf")))
Settle()
Check("buffs put between the cooldown bars", BETWEEN)
for round = 1, 2 do
    Spec(2)
    Check("switch " .. round .. " to the shipped layout", SHIPPED)
    Spec(1)
    Check("switch " .. round .. " to the buffs between the cooldown bars", BETWEEN)
end
Spec(2)

------------------------------------------------------------------ all attachments in one write
local function Write(label, layout)
    assert(S.SetMany(ID, Attach(layout)))
    Settle()
    Check(label, layout)
end
for _, case in ipairs({
    { "buffs first, on their own", { uti = "ess", ess = "buf", bar = "buf" } },
    { "buff bars above the buffs", { uti = "ess", bar = "uti", buf = "bar" } },
    { "utility last", { buf = "ess", bar = "buf", uti = "bar" } },
    { "the whole chain turned around", { buf = "bar", uti = "buf", ess = "uti" } },
    { "every bar on its own", {} },
}) do
    Write("shipped layout again", SHIPPED)
    Write(case[1], case[2])
end
Write("shipped layout at the end", SHIPPED)

------------------------------------------------------------------ a bar that was off
assert(S.Set(ID, "buf_on", false))
Settle()
Check("buffs off", { uti = "ess", bar = "uti" })
assert(S.SetMany(ID, Attach(BETWEEN)))
Settle()
Check("attached anew while the buffs are off", { uti = "ess", bar = "ess" })
assert(S.Set(ID, "buf_on", true))
Settle()
Check("buffs on again", BETWEEN)

------------------------------------------------------------------ an Edit Mode drag before the layout pass
assert(S.SetMany(ID, Attach(SHIPPED)))
Settle()
assert(S.SetMany(ID, Attach(BETWEEN)))
assert(C.Layout.DragPlace("uti", 5, -5))
Settle()
Check("a drag right after the switch", BETWEEN)

------------------------------------------------------------------ only what changes is written
local function Writes(list)
    local total = 0
    for i = 1, #BARS do total = total + (list[C.bars[BARS[i]].frame] or 0) end
    return total
end
wipe(cleared) wipe(placed)
C.Layout.ApplyAll()
assert(Writes(cleared) == 0 and Writes(placed) == 0, "an unchanged layout rewrites anchors")
wipe(cleared) wipe(placed)
Write("shipped layout, counted", SHIPPED)
assert(not cleared[C.bars.ess.frame] and not cleared[C.bars.bar.frame], "a bar that stays attached lost its place in between")
assert(Writes(cleared) == 2 and cleared[C.bars.uti.frame] == 1 and cleared[C.bars.buf.frame] == 1, "a turned link is not written once")

------------------------------------------------------------------ an anchor the client refuses
-- Without a gap Utility keeps its offsets, only the frame it hangs from changes.
assert(S.Set(ID, "uti_gap", 0))
Settle()
refuse = C.bars.uti.frame
assert(S.Set(ID, "uti_anchor", Value(nil)))
Settle()
assert(#dispatch.errors == 1 and not refuse, "the refused anchor is reported")
dispatch.errors[1] = nil
C.Layout.Apply("uti")
Check("the next pass writes a refused anchor again", { buf = "uti", bar = "buf" })
Write("shipped layout after a refused anchor", SHIPPED)

------------------------------------------------------------------ every arrangement of the four bars
-- Each bar free or on another one, without loops: 125 layouts. The strides
-- reach each from three others, some with a bar off before, after Edit Mode
-- dropped the anchor memo, or starting with the layout pass of a single bar.
local layouts = {}
for code = 0, 4 ^ #BARS - 1 do
    local layout, rest = {}, code
    for i = 1, #BARS do
        local pick = rest % 4
        rest = (rest - pick) / 4
        if pick > 0 then layout[BARS[i]] = BARS[pick < i and pick or pick + 1] end
    end
    local looped = false
    for i = 1, #BARS do
        local cursor = layout[BARS[i]]
        for _ = 1, #BARS do cursor = cursor and layout[cursor] end
        looped = looped or cursor ~= nil
    end
    if not looped then layouts[#layouts + 1] = layout end
end
assert(#layouts == 125)
local function Place(layout, off, first)
    for i = 1, #BARS do
        local view = C.views[BARS[i]]
        view.anchor, view.on, view.layoutGen = Value(layout[BARS[i]]), BARS[i] ~= off, view.layoutGen + 1
    end
    if first then C.Layout.Apply(first) end
    C.Layout.ApplyAll()
end
local at, passes = 0, 0
for _, stride in ipairs({ 1, 48, 77 }) do
    for step = 1, #layouts do
        at = (at + stride) % #layouts
        local off = BARS[step % 7]
        if off then Place(layouts[(at * 3 + step) % #layouts + 1], off) end
        if step % 5 == 0 then C.Layout.ForgetAnchors() end
        Place(layouts[at + 1], nil, BARS[step % 6])
        Check("arrangement " .. at + 1 .. " after stride " .. stride, layouts[at + 1])
        passes = passes + 1
    end
end
module.active = false
module:Disable()
module.context:Release()
Run(5)
print("suite_cdm_switch_anchors_contract: ok " .. CLIENT .. ", " .. passes .. " switches between " .. #layouts .. " layouts")
]=]
for _, client in ipairs({ "Mainline", "Forever" }) do
    CLIENT = client
    local world = source
    if client == "Forever" then
        local from, to = assert(source:find(RETAIL, 1, true))
        world = source:sub(1, from - 1) .. 'Flavor="Forever",IsForever=true' .. source:sub(to + 1)
    end
    assert(loadstring(world .. "\n" .. checks, "@cdm-switch-anchors"))()
end
