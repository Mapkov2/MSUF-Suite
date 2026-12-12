local _, private = ...
local NS, A = private.NS, private.NS.NameplateAuraColors
local Style, Kinds, PlateScope = NS.NameplateStyle, NS.NameplateKinds, private.PlateScope
local Colors = {}
private.AuraColors = Colors
local states = setmetatable({}, { __mode = "k" })
local module, refresh, config = nil, nil, nil
local waiting, editMode = false, false
-- The DoT colors of the plate types that have them (the hostile ones): enabled, all, none, warn, individual, data (the
-- type's settings), rows (the DoTs its spec selects), plan (what the last read looked like) and revision.
local sets = {}
for _, kind in ipairs({ Kinds.ENEMY, Kinds.NEUTRAL }) do sets[kind] = { rows = {}, revision = 0 } end
-- A public fixed span exceeds every supported nameplate height. Hidden
-- native slots collapse to zero; no secret size or visibility is read.
local SPAN = 4096
local EMPTY_FILTER = { includeSpellIDs = { [1] = true } }

local function Paint(texture, hex, path, hadTexture)
    if path then
        texture:SetTexture(path)
        texture:SetVertexColor(NS.RGB(hex))
    else
        if hadTexture then texture:SetVertexColor(1, 1, 1, 1) end
        texture:SetColorTexture(NS.RGB(hex))
    end
end

-- Blizzard seals each native slot once its initializeFrame returns: the
-- provider runs initializeFrame, then ApplyAccessRestrictions with
-- DenyTaintedAccessWhenAurasAreSecret (AuraContainerFrameProviders.lua:78-86,
-- AuraContainerShared.lua:108; live, ptr2 and forever). While auras are
-- secret, addon code may then not even name the slot as an anchor target.
-- A marker tied to a sealed slot is already a forbidden anchor argument.
-- Prepare all masks against the chain's head first. Each new slot extends
-- its still-public tail marker, inside initializeFrame. Earlier sealed
-- slots depend on that marker; it does not depend on them.
-- No operation then names an already restricted marker. Later
-- configuration only updates native filters and ordinary fill textures. The
-- container calls it makes (AddAuraSlot, SetAuraSlotCandidateFilters,
-- SetEnabled, SetUnit; Blizzard_CustomAuraContainer.lua,
-- Blizzard_AuraContainer.lua:28-48) carry no combat or secret restriction:
-- access restrictions are applied to the slots only.
local function Marker(state)
    local marker = CreateFrame("Frame", nil, state.wrapper, "DisableUntrustedLayoutScriptsTemplate")
    marker:SetIgnoringChildrenForBounds(true)
    marker:SetSize(1, 1)
    marker:SetPoint("BOTTOM", state.container, "TOP", 0, 0)
    return marker
end

-- Only Forever's gamepad navigation still holds builds back: while a panel is
-- open it would walk each new slot from our execution and throw
-- (MSUF_Suite/Core/Platform.lua AuraBuildBlocked). The panel's closing
-- resumes them (Colors.Resume); the plate waits uncolored meanwhile.
local function Blocked()
    if not NS.Client.AuraBuildBlocked() then return false end
    NS.Client.AfterAuraBuild(Colors, Colors.Resume)
    waiting = true
    return true
end

-- Each active colour predicate has its own (layer, sublevel): the hidden
-- count variants share a rank but never draw together. Rank 0 is lowest; New gives
-- rows LIMIT..1 ranks 0..LIMIT-1, then "all" (it beats every row) and "none"
-- (its mask excludes the others). The band lies above the native fill
-- (StatusBar ARTWORK 0), absorb art (ARTWORK 1-2) and the role tint
-- (Skin.lua, ARTWORK 3), below the selection border and dim overlay
-- (OVERLAY 0), the health text (OVERLAY 1) and the aggro flash (OVERLAY 2):
-- healthBar layers in Blizzard_NamePlates.xml, the same on live, ptr2 and
-- forever. ARTWORK 4-7 and OVERLAY -8..-1 hold up to twelve ranks.
local function DrawLevel(rank)
    if rank < 4 then return "ARTWORK", 4 + rank end
    return "OVERLAY", rank - 12
end

local function Layer(state, health, rank)
    local layer, sublevel = DrawLevel(rank)
    local texture = health:CreateTexture(nil, layer, nil, sublevel)
    local mask = state.wrapper:CreateMaskTexture()
    mask:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE", "NEAREST")
    mask:SetHeight(SPAN)
    texture:AddMaskTexture(mask)
    if state.slantMask then texture:AddMaskTexture(state.slantMask) end
    texture:Hide()
    return { texture = texture, mask = mask }
end

-- The top of the plate's own frame tree (WorldFrame for Blizzard's
-- nameplates, read here rather than assumed): the masks then share the
-- plates' visibility. Under UIParent they hid with the interface (Alt+Z
-- hides UIParent only) while the plate and its colour textures stayed,
-- unmasked over the whole bar.
local function Root(frame)
    local parent = frame:GetParent()
    while parent do frame, parent = parent, parent:GetParent() end
    return frame
end

local function Anchor(layer, health, marker, offset)
    layer.mask:SetPoint("LEFT", health, "LEFT", 0, 0)
    layer.mask:SetPoint("RIGHT", health, "RIGHT", 0, 0)
    layer.mask:SetPoint("BOTTOM", marker, "BOTTOM", 0, offset)
end

-- All dependencies are still public when this callback runs. Binding the
-- marker is last; Blizzard seals the slot after initializeFrame returns.
local function Slot(state, key, marker, anchor, relative, offset, filter)
    state.container:AddAuraSlot(key, "HARMFUL|PLAYER", {
        candidateFilters = filter,
        initializeFrame = function(button)
            -- The native slot manager only hides a slot after clearing an assigned aura.
            -- A new empty slot must already be collapsed before its first assignment.
            button:Hide()
            button:SetMouseClickEnabled(false)
            button:SetMouseMotionEnabled(false)
            button:SetSize(1, SPAN)
            button:SetCollapsesLayout(true)
            button:SetPoint("BOTTOM", anchor, relative, 0, offset)
            marker:SetPoint("BOTTOM", button, "TOP", 0, 0)
        end,
    })
end

local function CountLayers(state, health)
    -- All count variants follow the same head. Unbound tail markers sit at
    -- the container's top until a selected DoT needs its native slot.
    for i = 1, A.LIMIT do state.slots[i] = Marker(state) end
    for i = 1, A.LIMIT do
        state.allCounts[i], state.noneCounts[i] = Layer(state, health, A.LIMIT), Layer(state, health, A.LIMIT + 1)
        Anchor(state.allCounts[i], health, state.slots[1], -SPAN * i - SPAN / 2)
        Anchor(state.noneCounts[i], health, state.slots[1], -SPAN / 2)
    end
end

local function New(health)
    local state = { slots = {}, countSlots = {}, singles = {}, layers = {}, allCounts = {}, noneCounts = {} }
    local slanted = private.SlantedHealth
    if slanted then state.slantMask = slanted.FillMask(health) end
    -- Keep the large predicate slots out of Blizzard's pooled nameplate
    -- hierarchy, beside the plates. Only the small fill textures belong to
    -- the health bar.
    state.wrapper = CreateFrame("Frame", nil, Root(health), "DisableUntrustedLayoutScriptsTemplate")
    state.wrapper:SetIgnoringChildrenForBounds(true)
    state.wrapper:SetAllPoints(health)
    state.container = CreateFrame("AuraContainer", nil, state.wrapper, "CustomAuraContainerTemplate")
    -- No Edit Mode samples in the DoT predicate (12.1.5, Forever; Platform.lua).
    state.realAuras = NS.Client.RealAurasOnly(state.container)
    state.container:SetEnabled(false)
    state.container:SetSize(1, 1)
    state.container:SetPoint("TOP", health, "BOTTOM", 0, 0)
    -- Priority by draw level (DrawLevel): row 1 above row 2 and so on.
    for i = 1, A.LIMIT do state.layers[i] = Layer(state, health, A.LIMIT - i) end
    CountLayers(state, health)
    return state
end

local function Individual(state, health, index, filter)
    if not state.singles[index] then
        local marker = Marker(state)
        -- Prepare this independent mask before its slot can seal the marker.
        Anchor(state.layers[index], health, marker, -SPAN / 2)
        Slot(state, "single" .. index, marker, health, "BOTTOM", -SPAN, filter)
        state.singles[index] = marker
    else
        state.container:SetAuraSlotCandidateFilters("single" .. index, filter)
    end
end

local function PaintLayer(layer, fill, color, path)
    layer.texture:SetAllPoints(fill)
    Paint(layer.texture, color, path, layer.path)
    layer.path = path
end

local function RepaintTextures(state, set, path)
    local rows = set.rows
    for i = 1, #rows do
        local layer = state.layers[i]
        if layer and set.individual then
            Paint(layer.texture, rows[i].color, path, layer.path)
            layer.path = path
        end
    end
    Paint(state.all.texture, set.all, path, state.all.path)
    Paint(state.none.texture, set.none, path, state.none.path)
    state.all.path, state.none.path, state.path = path, path, path
end

local function PaintOpacity(state, alpha)
    if state.all then state.all.texture:SetAlpha(alpha) end
    if state.none then state.none.texture:SetAlpha(alpha) end
    for _, layer in ipairs(state.layers) do layer.texture:SetAlpha(alpha) end
end

function Colors.SetSlantMask(uf, mask)
    local state = states[uf]
    if not state or state.slantMask == mask then return end
    local previous = state.slantMask
    for _, layers in ipairs({ state.layers, state.allCounts, state.noneCounts }) do
        for _, layer in ipairs(layers) do
            Style.ReplaceSlantedMask(layer.texture, previous, mask)
        end
    end
    state.slantMask = mask
end

local function ConfigureState(state, set, health, path)
    local rows = set.rows
    state.active = false
    state.container:SetEnabled(false)
    local fill = health:GetStatusBarTexture()
    for i, row in ipairs(rows) do
        local filter = row.filter
        if not state.countSlots[i] then
            local anchor = state.slots[i + 1] or state.container
            Slot(state, "all" .. i, state.slots[i], anchor, i < A.LIMIT and "BOTTOM" or "TOP", 0, filter)
            state.countSlots[i] = true
        else
            state.container:SetAuraSlotCandidateFilters("all" .. i, filter)
        end
        if set.individual then
            Individual(state, health, i, filter)
            PaintLayer(state.layers[i], fill, row.color, path)
        end
    end
    for i = #rows + 1, #state.countSlots do
        state.container:SetAuraSlotCandidateFilters("all" .. i, EMPTY_FILTER)
    end
    for i = 1, #state.singles do
        if not set.individual or i > #rows then
            state.container:SetAuraSlotCandidateFilters("single" .. i, EMPTY_FILTER)
        end
    end
    -- Keep visible health well inside the opaque mask, away from sampled
    -- edges. Missing/present slots shift it by a full span in native layout.
    if state.all then
        state.all.texture:Hide()
        state.none.texture:Hide()
    end
    state.all, state.none = state.allCounts[#rows], state.noneCounts[#rows]
    PaintLayer(state.all, fill, set.all, path)
    PaintLayer(state.none, fill, set.none, path)
    if state.opacity then PaintOpacity(state, state.opacity) end
    state.set, state.revision, state.fill, state.path = set, set.revision, fill, path
end

local function Hide(state)
    if not state.active and not state.unit then return end
    state.container:SetEnabled(false)
    state.wrapper:Hide()
    state.all.texture:Hide()
    state.none.texture:Hide()
    for _, layer in ipairs(state.layers) do layer.texture:Hide() end
    state.unit = nil
    state.active = false
end

local function NeedsSlots(state, set)
    local count = #set.rows
    return not state or not state.countSlots[count] or set.individual and not state.singles[count]
end

function Colors.SetOpacity(uf, alpha)
    local state = states[uf]
    if not state or state.opacity == alpha then return end
    state.opacity = alpha
    PaintOpacity(state, alpha)
end

function Colors.Restore(uf)
    local state = states[uf]
    if state then Hide(state) end
end

-- The resolved rows of two reads: the same DoTs (IDs and aliases) with the
-- same colors in the same order.
local function SameRows(a, b)
    if #a ~= #b then return false end
    for i = 1, #a do
        local x, y = a[i], b[i]
        if x.id ~= y.id or x.color ~= y.color or #x.ids ~= #y.ids then return false end
        for k = 1, #x.ids do
            if x.ids[k] ~= y.ids[k] then return false end
        end
    end
    return true
end

-- Reads one plate type's DoT colors. force: catalog, talent and spec events read the selection again. Only a
-- change of the resolved rows or the colors and switches makes the type's plates reconfigure (a new revision); an
-- equal read leaves them as they are.
local function ConfigureSet(set, c, kind, force)
    local Key = Kinds.Key
    local data, all, none = c[Key(kind, "auraColorsData")], c[Key(kind, "auraColorsAll")], c[Key(kind, "auraColorsNone")]
    local warn, individual = c[Key(kind, "auraColorsNoneEnabled")], c[Key(kind, "auraColorsIndividual")]
    set.enabled, set.data, set.all, set.none, set.warn, set.individual =
        Kinds.Skinned[kind] and c[Key(kind, "auraColorsEnabled")], data, all, none, warn, individual
    if not set.enabled then
        set.rows, set.plan = {}, nil
        return
    end
    local spec, plan = A.Spec(), set.plan
    local textures = private.Textures
    local texture = textures and textures.healthFill
    if not force and plan and plan.spec == spec and plan.data == data and plan.all == all and plan.none == none
        and plan.warn == warn and plan.individual == individual and plan.texture == texture then return end
    local selected = A.Selected(A.Decode(data)[spec])
    local rulesChanged = not SameRows(set.rows, selected)
    local changed = not plan or plan.all ~= all or plan.none ~= none or plan.warn ~= warn
        or plan.individual ~= individual or plan.texture ~= texture or rulesChanged
    if rulesChanged then
        -- Native AuraContainer stores candidate tables and only reads their IDs.
        for _, row in ipairs(selected) do
            local ids = {}
            for _, id in ipairs(row.ids) do ids[id] = true end
            row.filter = { includeSpellIDs = ids }
        end
        set.rows = selected
    end
    plan = plan or {}
    plan.spec, plan.data, plan.all, plan.none = spec, data, all, none
    plan.warn, plan.individual, plan.texture = warn, individual, texture
    set.plan = plan
    if changed then set.revision = set.revision + 1 end
end

function Colors.Configure(c, force)
    config = c
    local any = false
    for kind, set in pairs(sets) do
        ConfigureSet(set, c, kind, force)
        if set.enabled and #set.rows > 0 then any = true end
    end
    Colors.inUse = any or next(states) ~= nil
end

function Colors.Apply(uf, unit, enemy, scope)
    local state = states[uf]
    local set = enemy and sets[scope or PlateScope(uf) or Kinds.ENEMY]
    if not config or not set or not set.enabled or #set.rows == 0
        or not config.enemy or not unit
        or private.IsSkinSuppressed and private.IsSkinSuppressed(uf) then
        if state then Hide(state) end
        return
    end
    local health = uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar
    if not health or NS.Safety.IsForbidden(health) then return end
    local fill = health:GetStatusBarTexture()
    local stale = not state or state.revision ~= set.revision or state.set ~= set
    -- An open Forever gamepad panel blocks new native slots, but existing
    -- filters, warning switches and fill textures can still be updated.
    if stale and NeedsSlots(state, set) and Blocked() then
        if state then Hide(state) end
        return
    end
    if not state then
        state = New(health)
        states[uf] = state
    end
    -- 12.1.0 feeds the container Edit Mode's samples, which match no DoT:
    -- its colors hide until Edit Mode closes (SetEditMode).
    if editMode and not state.realAuras then
        Hide(state)
        return
    end
    local textures = private.Textures
    local path = textures and textures.focusFill and textures.HealthFill(uf) or set.plan.texture
    if state.revision ~= set.revision or state.set ~= set or state.fill ~= fill then
        ConfigureState(state, set, health, path)
    else
        if state.path ~= path then RepaintTextures(state, set, path) end
        if state.active and state.unit == unit then return end
    end
    if state.unit ~= unit then
        state.container:SetUnit(unit)
        state.unit = unit
    end
    state.wrapper:Show()
    state.container:SetEnabled(true)
    -- A lone DoT takes the all color as well (A.Preview).
    state.all.texture:Show()
    state.none.texture:SetShown(set.warn)
    for i, layer in ipairs(state.layers) do layer.texture:SetShown(set.individual and i <= #set.rows) end
    state.active = true
end

-- The gamepad panel that held builds back closed (Platform.lua calls back):
-- the shown plates are painted.
function Colors.Resume()
    if not waiting or Blocked() then return end
    waiting = false
    refresh(module)
end

-- Blizzard's Edit Mode opened or closed (Skin.lua): the shown plates repaint
-- unless the caller repaints them itself (repaint == false).
function Colors.SetEditMode(active, repaint)
    editMode = active == true
    if repaint ~= false then refresh(module) end
end

-- owner: the nameplate module; repaint(owner) applies the colors of the shown plates.
function Colors.Bind(owner, repaint) module, refresh = owner, repaint end
