local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- The two optional sensors of a stack-filled buff bar's buttons: the
-- threshold colour ("Change bar color from stacks") and the stack glow
-- with the icon swap ("Glow at stacks", "Change icon at stacks"). Each is a
-- child aura container inside the primary button with one slot on the
-- entry's IDs; Blizzard fills their application bars, so no Lua reads a
-- stack count. Built and restyled by AuraButtons'
-- ApplyEntry through the same sealed-button rules.
local StackColors = {}
C.StackColors = StackColors
local K = C.Const
local SameSet, CopySet = K.SameSet, K.CopySet
-- Frames inside aura buttons: parented at creation (K.Child).
local ChildFrame = K.Child
local Glows = C.AuraGlows
local options = {}

-- Higher thresholds draw above lower thresholds, even if entered out of order.
local function Choice(rec, rank)
    local a, x = rec.colorAt, rec.colorHex
    local v = rec.view
    local b = v.barStackColorAt2 or 0
    if b == 0 then return a, x end
    local c, y, z = v.barStackColorAt3 or 0, v.barStackColor2, v.barStackColor3
    if b < a then a, b, x, y = b, a, y, x end
    if c > 0 and c < b then b, c, y, z = c, b, z, y end
    if b < a then a, b, x, y = b, a, y, x end
    if rank == 3 then return c, z end
    if rank == 2 then return b, y end
    return a, x
end
local function Shape(color, part, rec)
    local lk = rec.lk
    local n, hex = Choice(rec, color.rank)
    local width = lk.w - (lk.icon and not lk.tall and lk.h or lk.bw) - lk.bw
    local height = lk.h - (lk.icon and lk.tall and lk.w or lk.bw) - lk.bw
    local travel = width + 2 * lk.px
    color.sensor:SetSize(travel * n, lk.px)
    color.sensor:ClearAllPoints()
    color.sensor:SetPoint("LEFT", part.bar, "LEFT", -travel * n, 0)
    color.host:SetSize(width, height)
    color.texture:SetTexture(lk.tex)
    local r, g, b = K.HexRGB(hex)
    color.texture:SetVertexColor(r, g, b, 1)
    color.n, color.hex, color.w, color.h, color.px = n, hex, lk.w, lk.h, lk.px
    color.icon, color.bw, color.tex = lk.icon, lk.bw, lk.tex
    options.maxApplications = n
    color.button:SetApplicationBar(color.sensor, options)
end

local function Initialize(color, part, rec, button)
    color.button = button
    Glows.Overlay(button, part.button)
    -- Over the fill, under the markers, glows and text (K.AURA_LEVEL); the
    -- clip and the colour share that one level.
    local level = part.button:GetFrameLevel() + K.AURA_LEVEL.color + color.rank - 1
    button:SetFrameLevel(level)
    -- The outer clip follows the primary fill texture entirely on the
    -- native side. Nothing reads its restricted size or the stack count.
    local gate = ChildFrame("Frame", button)
    gate:SetFrameLevel(level)
    gate:SetAllPoints(part.bar:GetStatusBarTexture())
    gate:SetClipsChildren(true)
    local sensor = ChildFrame("StatusBar", button)
    sensor:SetStatusBarTexture(K.WHITE)
    sensor:SetMinMaxValues(0, 1)
    sensor:SetValue(0)
    sensor:SetAlpha(0)
    local host = ChildFrame("Frame", gate)
    host:SetFrameLevel(level)
    host:SetPoint("LEFT", sensor:GetStatusBarTexture(), "RIGHT", 0, 0)
    local texture = host:CreateTexture(nil, "ARTWORK")
    texture:SetAllPoints(host)
    local mask = NS.ShapeArt.BarFillMask(part.bar)
    if mask then texture:AddMaskTexture(mask) end
    color.gate, color.sensor, color.host, color.texture = gate, sensor, host, texture
    Shape(color, part, rec)
end

-- A child container of one primary button: one slot on the entry's IDs and
-- no anchors (never to another container). Blizzard's containers start
-- disabled (IsEnabled is enabled == true, set only by SetEnabled; UNIT_AURA
-- registers and ParseAllAuras reads only while enabled), so it is enabled
-- once its slot exists.
local function Child(button, unit, key, filter, ids, init)
    local frame = ChildFrame("AuraContainer", button, "CustomAuraContainerTemplate")
    -- Real auras in Edit Mode, like the bar's own container (AuraContainers.lua).
    NS.Client.RealAurasOnly(frame)
    frame:SetUnit(unit)
    frame:AddAuraSlot(key, filter, { candidateFilters = { includeSpellIDs = ids }, initializeFrame = init })
    frame:SetEnabled(true)
    return frame
end

-- A primary aura button has only one application-bar binding. The optional
-- second slot owns the threshold sensor; its container is a CHILD of the
-- primary button and has no anchors to another container. Blizzard's native
-- OnHide/OnShow unregister/register its events from inherited visibility.
-- Pooled inactive primary buttons therefore do no secondary aura processing.
local function Create(part, rec, ids, filter, key, rank)
    local color = { ids = CopySet({}, ids), rank = rank }
    part[key] = color
    color.unit, color.filter = rec.unit, filter
    color.frame = Child(part.button, rec.unit, "color", filter, color.ids,
        function(button) Initialize(color, part, rec, button) end)
    return color
end

-- A sensor's child container adds a slot, a build SmartNavigation would walk
-- from our execution while a Forever gamepad panel is open (MSUF_Suite/Core/
-- Platform.lua AuraBuildBlocked). Only then a button Blizzard made on its
-- own (AuraButtons.lua Init) gets its sensors later: the bar is synced again
-- once the panel closed (AuraButtons.Blocked -> Auras.FlushPending), and that
-- restyle adds them while auras are plain (its dry pass finds them missing).
local function Held(rec)
    if not C.AuraButtons.Blocked() then return false end
    C.Auras.pending[rec.slot] = true
    return true
end

-- A stack-filled primary keeps its application sink. The optional glow
-- and icon swap own another child slot, so its threshold/operator cannot replace that
-- sink or the independently configured color threshold.
local function ApplyStack(rec, part, entry, dry)
    if not rec.stackExtra then return false end
    local sensor = part.stackSensor
    local ov = entry.ov or C.EMPTY
    local enabled = type(ov.stackGlow) == "number" and ov.stackGlow > 0 or Glows.Swaps(ov)
    if not enabled then
        if not sensor or not sensor.enabled then return false end
        if dry then return true end
        sensor.frame:SetEnabled(false)
        sensor.frame:Hide()
        sensor.enabled = false
        -- An idle sensor's glow holds no combat state driver.
        Glows.ApplyCombatGate(sensor.part.gate, false, false)
        return false
    end
    local ids, filter = rec.ids[part.pos], rec.filter[part.pos]
    if not ids then return false end
    local draw = Glows
    if not sensor then
        if dry then return true end
        if Held(rec) then return false end
        sensor = { ids = CopySet({}, ids), unit = rec.unit, filter = filter, enabled = true }
        part.stackSensor = sensor
        sensor.frame = Child(part.button, rec.unit, "stack", filter, sensor.ids, function(button)
            draw.Overlay(button, part.button)
            local p = { button = button }
            sensor.part = p
            -- At the primary button's glow level (K.AURA_LEVEL).
            draw.BridgeStack(rec, p, ov, part.button:GetFrameLevel() + K.AURA_LEVEL.glow, rec.swap and part.icon)
        end)
        return false
    end
    local routing = sensor.unit ~= rec.unit or sensor.filter ~= filter or not SameSet(sensor.ids, ids)
    if routing then
        if dry then return true end
        CopySet(sensor.ids, ids)
        sensor.frame:SetAuraSlotCandidateFilters("stack", { includeSpellIDs = sensor.ids })
        sensor.frame:SetAuraSlotFilterString("stack", filter)
        sensor.frame:SetUnit(rec.unit)
        sensor.unit, sensor.filter = rec.unit, filter
    end
    if draw.ApplyStack(rec, sensor.part, ov, dry) then return true end
    if draw.ApplyCombatGate(sensor.part.gate, sensor.part.stack.on, dry) then return true end
    if not sensor.enabled then
        if dry then return true end
        sensor.frame:SetEnabled(true)
        sensor.frame:Show()
        sensor.enabled = true
    end
    return false
end

local KEYS = { "color", "color2", "color3" }
local function ApplyColor(rec, part, dry, rank)
    local color, lk = part[KEYS[rank]], rec.lk
    local n, hex = Choice(rec, rank)
    local ids, filter = rec.ids[part.pos], rec.filter[part.pos]
    if not ids then return false end
    local shape = not color or color.n ~= n or color.hex ~= hex
        or color.w ~= lk.w or color.h ~= lk.h or color.px ~= lk.px or color.icon ~= lk.icon
        or color.bw ~= lk.bw or color.tex ~= lk.tex
    local routing = not color or color.unit ~= rec.unit or color.filter ~= filter or not SameSet(color.ids, ids)
    if not shape and not routing then return false end
    if dry then return true end
    if not color then
        if not Held(rec) then Create(part, rec, ids, filter, KEYS[rank], rank) end
        return false
    end
    if routing then
        CopySet(color.ids, ids)
        color.frame:SetAuraSlotCandidateFilters("color", { includeSpellIDs = color.ids })
        color.frame:SetAuraSlotFilterString("color", filter)
        color.frame:SetUnit(rec.unit)
        color.unit, color.filter = rec.unit, filter
    end
    if shape then Shape(color, part, rec) end
    return false
end

-- A retarget of a fixed target bar: the child containers inside its slot
-- buttons parse the new target. Container-level calls, legal in combat.
function StackColors.Apply(rec, part, entry, dry)
    if ApplyStack(rec, part, entry, dry) then return true end
    if rec.color then
        for rank = 1, rec.colorCount or 1 do
            if ApplyColor(rec, part, dry, rank) then return true end
        end
    end
    return false
end

local function RetargetChild(child, unit)
    if child.unit == unit then
        child.frame:UpdateAllAuras()
    else
        child.frame:SetUnit(unit)
        child.unit = unit
    end
end

function StackColors.Retarget(rec)
    local parts = rec.parts
    for i = 1, #parts do
        local part = parts[i]
        local color, sensor = part.color, part.stackSensor
        if color then
            for rank = 1, rec.colorCount or 1 do RetargetChild(part[KEYS[rank]], rec.unit) end
        end
        if sensor and sensor.enabled then RetargetChild(sensor, rec.unit) end
    end
end

function StackColors.Open(part)
    for i = 1, 3 do
        local color = part[KEYS[i]]
        if not color then break end
        local open = color.button:CanBeAccessedInContext()
        if not S.Public(open) or open ~= true then return false end
    end
    if part.stackSensor then
        local open = part.stackSensor.part.button:CanBeAccessedInContext()
        if not S.Public(open) or open ~= true then return false end
    end
    return true
end
