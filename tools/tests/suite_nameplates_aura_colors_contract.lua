local root = assert(arg[1])
local combat, spec, creations, writes, markersMade = false, 101, 0, 0, 0
-- Auras secret (C_Secrets.ShouldAurasBeSecret, SecretPredicateAPIDocumentation
-- .lua on live, ptr2 and forever): sealed native slots then refuse tainted
-- access, also as another region's anchor target. The runtime never asks.
local secretAuras = arg[2] == "secret"
C_Secrets = { ShouldAurasBeSecret = function() return secretAuras end }
local secret = setmetatable({}, { __lt = function() error("secret comparison") end })
local info = { [11] = { spellID = 589, hasAura = true, selfAura = false, isKnown = true, linkedSpellIDs = {} },
    [12] = { spellID = 34914, hasAura = true, selfAura = false, isKnown = true, linkedSpellIDs = {} } }
C_CooldownViewer = {
    GetCooldownViewerCooldownInfo = function(id) return info[id] end,
    GetCooldownViewerCategorySet = function(category) return category == 0 and { 11, 12 } or {} end,
}
C_SpecializationInfo = {
    GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return spec, "Spec" end,
}
UnitClass = function() return "Priest", "PRIEST" end
local NS = {
    Public = function(value) return value ~= secret end,
    InCombat = function() return combat end,
    Safety = { IsForbidden = function() return false end },
    RGB = function(hex)
        return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
    end,
    HostBridge = {},
    Client = { isForever = false },
}
-- Forever with a gamepad panel open: SmartNavigation's CreateFrame hook walks
-- each new aura slot's private parent from addon code and throws (see the
-- fake AddAuraSlot). MSUF_Suite/Core/Platform.lua reports it and calls back
-- once the panel closed (its own contract: suite_cooldown_manager_auras).
local panelOpen, buildWaits = false, {}
-- previewSwitch: 12.1.5 and Forever containers have SetEditModePreviewEnabled
-- (Blizzard_ManagedAuraContainer.lua:49), 12.1.0 ones do not. RealAurasOnly
-- follows MSUF_Suite/Core/Platform.lua (checked for real in
-- suite_cooldown_manager_auras_contract).
local previewSwitch = true
NS.Client = {
    AuraBuildBlocked = function() return panelOpen end,
    AfterAuraBuild = function(owner, callback) buildWaits[owner] = callback end,
    RealAurasOnly = function(frame)
        if not frame.SetEditModePreviewEnabled then return false end
        frame:SetEditModePreviewEnabled(false)
        return true
    end,
}
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateAuraColors.lua"))("MSUF_Suite", NS)
local A = NS.NameplateAuraColors
MSUF_NS = { MSUF_Auras3 = { TargetDotData = { PRIEST = { { 589 }, { 34914 }, { 335467 }, { secret }, { "bad" } } } } }
local suggestions = A.Suggestions()
assert(#suggestions == 3 and suggestions[1].id == 589 and suggestions[1].cooldown == 11)
assert(suggestions[1].curated and suggestions[3].id == 335467 and suggestions[3].curated
    and suggestions[3].cooldown == nil, "curated host IDs absent from Blizzard's catalog were lost")
suggestions[1].id = 1
assert(MSUF_NS.MSUF_Auras3.TargetDotData.PRIEST[1][1] == 589, "host DoT catalog was shared mutably")
MSUF_NS = nil
assert(#A.Suggestions() == 2, "older hosts lost native suggestions")
assert(A.ID(secret) == nil and A.ID(0 / 0) == nil and A.ID(1.5) == nil and A.ID(2147483648) == nil)
local saved = { [101] = { { id = 589, ids = { 589 }, enabled = true, color = "112233", cooldown = 11 },
    { id = 34914, ids = { 34914 }, enabled = true, color = "445566", cooldown = 12 },
    { id = 999, ids = { 999 }, enabled = false, color = "aabbcc" } },
    [102] = { { id = 777, ids = { 777 }, enabled = true, color = "ccddee" } } }
local encoded = A.Encode(saved)
local decoded = A.Decode(encoded)
assert(A.Encode(decoded) == encoded and decoded[101][3].enabled == false and decoded[102][1].id == 777)
assert(next(A.Decode("broken")) == nil and next(A.Decode(string.rep("x", 60001))) == nil)
do
    -- Imported text can contain repeated spec keys. The live reader must select the same last entry as the editor.
    local replacement = "139,1,0000ff,0,,M"
    local duplicate = encoded .. "|101=" .. replacement
    assert(A.DecodeSpec(duplicate, 101)[1].id == A.Decode(duplicate)[101][1].id, "live DoTs used an older spec entry")
    assert(A.DecodeSpec(encoded .. "|0101=" .. replacement, 101)[1].id == 139, "numeric spec keys lost leading-zero parity")
    local capped = encoded .. string.rep("|bad", 38) .. "|101=" .. replacement
    assert(A.DecodeSpec(capped, 101)[1].id == 589, "live DoTs read a spec beyond the 40-entry limit")
end
info[12].isKnown = false
assert(A.Paused(decoded[101][2]) and #A.Selected(decoded[101]) == 1)
info[12].spellID = 123
assert(not A.Paused(decoded[101][2]), "reused cooldown handle paused a different aura")
info[12].spellID, info[12].isKnown = 34914, true
assert(not A.Paused({ id = 999 }), "manual aura IDs were treated as unlearned cast spells")
local cfg = { auraColorsEnabled = true, auraColorsAll = "48af97", auraColorsNone = "d9ab4b",
    auraColorsNoneEnabled = false, auraColorsIndividual = false, auraColorsData = encoded, look = 4, enemy = true }
assert(A.Preview({}, {}, cfg) == nil, "empty selection activated the all color")
assert(A.Preview(decoded[101], {}, cfg) == nil)
-- A lone DoT active is every selected DoT active: the all color, with
-- individual colors as well (owner report 2026-10-10: the set all color
-- never showed, the DoT's untouched default color did).
cfg.auraColorsIndividual = true
assert(A.Preview(decoded[102], { [777] = true }, cfg) == cfg.auraColorsAll,
    "a lone DoT with individual colors lost the all color")
cfg.auraColorsIndividual = false
assert(A.Preview(decoded[102], { [777] = true }, cfg) == cfg.auraColorsAll,
    "a singleton without individual colors lost its all color")

local containers, textures = {}, {}
local function SlotCount(owner)
    local count = 0
    for _ in pairs(owner.slots) do count = count + 1 end
    return count
end
-- Model the observed mask -> marker -> native-slot restriction. The engine
-- propagates layout dependencies (ForbiddenAspectConstantsDocumentation);
-- a marker does not make a previously anchored mask safe to rewrite.
local function RestrictedLayout(region, seen)
    if not region or not secretAuras then return false end
    if region.sealed then return true end
    seen = seen or {}
    if seen[region] then return false end
    seen[region] = true
    if RestrictedLayout(region.parent, seen) then return true end
    for _, point in pairs(region.points) do
        if RestrictedLayout(point.target, seen) then return true end
    end
    return false
end
local function Region(parent)
    local r = { parent = parent, points = {}, shown = true }
    -- SetPoint checks its anchor argument too, including a marker already
    -- tied to a sealed slot (669x MaskTexture:SetPoint, 2026-10-11).
    local function Named(target)
        assert(not (type(target) == "table" and RestrictedLayout(target)),
            "a restricted native slot or marker was named as an anchor target while auras were secret")
    end
    function r:SetPoint(point, target, relative, x, y)
        assert(not self.native, "aura colors reanchored a native nameplate frame")
        assert(not RestrictedLayout(self), "aura colors rewrote a restricted mask or marker")
        Named(target)
        self.points[point] = { target = target, relative = relative, y = y or 0 }
        writes = writes + 1
    end
    function r:ClearAllPoints()
        assert(not self.sealed and not RestrictedLayout(self), "aura colors cleared a restricted mask or marker")
        self.points = {}
        writes = writes + 1
    end
    function r:SetSize(w, h) assert(not self.sealed and not self.native); self.width, self.height = w, h end
    function r:SetHeight(h) assert(not self.sealed and not self.native); self.height = h end
    function r:SetAllPoints(target) assert(not self.native); Named(target); self.allPoints = target; writes = writes + 1 end
    function r:SetIgnoringChildrenForBounds(value) self.ignoreChildrenForBounds = value end
    function r:SetCollapsesLayout(value) assert(not self.sealed); self.collapse = value end
    function r:SetMouseClickEnabled(value) assert(not self.sealed and value == false); self.clicks = value end
    function r:SetMouseMotionEnabled(value) assert(not self.sealed and value == false); self.motion = value end
    function r:SetTexture(path) self.path = path end
    function r:SetVertexColor(...) self.tint = { ... } end
    function r:SetColorTexture(...) self.color = { ... }; writes = writes + 1 end
    function r:AddMaskTexture(mask)
        if not self.mask then self.mask = mask
        else assert(not self.slantMask) self.slantMask = mask end
    end
    function r:RemoveMaskTexture(mask)
        assert(self.slantMask == mask, "slanted mask removal must preserve the aura predicate mask")
        self.slantMask = nil
    end
    function r:Show() assert(not self.native); self.shown = true; writes = writes + 1 end
    function r:Hide() assert(not self.native); self.shown = false; writes = writes + 1 end
    function r:SetShown(value) assert(not self.native); self.shown = value == true; writes = writes + 1 end
    function r:IsShown() error("addon queried native secret visibility") end
    function r:GetParent() return self.parent end
    function r:GetHeight() error("addon queried native secret height") end
    function r:CreateMaskTexture() return Region(self) end
    function r:CreateTexture(_, layer, _, sublevel)
        local t = Region(self)
        t.layer, t.sublevel, t.order = layer, sublevel, #textures + 1
        textures[#textures + 1] = t
        return t
    end
    return r
end
-- Blizzard's nameplates live under WorldFrame: they stay when Alt+Z hides
-- UIParent, the interface.
UIParent = Region()
WorldFrame = Region()
-- Blizzard seals a slot once its initializeFrame returns
-- (AuraContainerFrameProviders.lua:78-86): from then on every method of it
-- refuses addon code, and its descendants are restricted too.
local function Seal(slot)
    for key, value in pairs(slot) do
        if type(value) == "function" then
            slot[key] = function() error("addon code touched a sealed native slot: " .. key) end
        end
    end
    slot.sealed = true
end
CreateFrame = function(kind, _, parent, template)
    assert(not (parent and parent.sealed), "a frame was made inside a sealed native slot")
    local r = Region(parent)
    if kind ~= "Frame" or parent == WorldFrame then creations = creations + 1 end
    if kind == "AuraContainer" then
        assert(template == "CustomAuraContainerTemplate")
        r.slots = {}
        if previewSwitch then
            function r:SetEditModePreviewEnabled(value)
                assert(next(self.slots) == nil, "the Edit Mode switch came after the slots")
                self.editPreview = value
            end
        end
        function r:AddAuraSlot(key, filter, options)
            assert(filter == "HARMFUL|PLAYER", "other players' or friendly auras included")
            assert(not panelOpen, "SmartNavigation.lua:929: attempted to index a table that cannot be accessed while tainted")
            local slot = Region(self)
            options.initializeFrame(slot)
            Seal(slot)
            slot.filter = options.candidateFilters
            self.slots[key] = slot
            return slot
        end
        function r:SetAuraSlotCandidateFilters(key, filter) self.slots[key].filter = filter end
        function r:SetEnabled(value) self.enabled = value end
        function r:SetUnit(unit) self.unit = unit end
        containers[#containers + 1] = r
    else
        assert(template == "DisableUntrustedLayoutScriptsTemplate")
        if parent == WorldFrame then
            r.isWrapper = true
        else
            -- A slot's marker: the wrapper's child, never the slot's.
            assert(parent.isWrapper, "aura helpers left the plates' root or joined the native nameplate hierarchy")
            markersMade = markersMade + 1
        end
    end
    return r
end
local plate = Region(WorldFrame)
local health = Region(plate)
plate.native, health.native, health.isHealth = true, true, true
health.height = 32
local fill = Region(health)
function health:GetStatusBarTexture() return fill end
local uf = { HealthBarsContainer = { healthBar = health } }
NS.NameplateStyle = NS.NameplateStyle or {}
assert(loadfile(root .. "/MSUF_Suite/Core/ShapeArt.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Core/NameplateShape.lua"))("MSUF_Suite", NS)
local plateSupport = dofile(root .. "/tools/tests/suite_test_support.lua")
plateSupport.NameplateKinds(root, NS)
local private = { NS = NS, PlateScope = function(frame) return frame.scope or "enemy" end, Mode = { LOOK_BLIZZARD = 2 },
    CanAccessContext = function(f)
        if not NS.Public(f) or not f or NS.Safety.IsForbidden(f) then return false end
        local check = f.CanBeAccessedInContext
        if not NS.Public(check) then return false end
        if not check then return true end
        local ok = check(f)
        return NS.Public(ok) and ok == true
    end }
assert(loadfile(arg[3] or root .. "/MSUF_Suite_Nameplates/AuraColors.lua"))("MSUF_Suite_Nameplates", private)
local C = private.AuraColors
local module = {}
-- The shown plates the module repaints at a safe moment (Skin.lua
-- RepaintAuraColors).
local shownPlates = {}
C.Bind(module, function(owner)
    assert(owner == module, "the repaint lost its module")
    for frame, unit in pairs(shownPlates) do C.Apply(frame, unit, true) end
end)
C.Configure(plateSupport.NameplateConfig(NS, { auraColorsEnabled = false }))
C.Apply(uf, "nameplate1", true)
assert(creations == 0 and #textures == 0, "disabled feature allocated frames")
C.Configure(plateSupport.NameplateConfig(NS, cfg))
local movingMask = Region(health)
local shapeReads = 0
private.SlantedHealth = { FillMask = function(bar)
    assert(bar == health)
    shapeReads = shapeReads + 1
    return movingMask
end }
C.Apply(uf, "nameplate1", true)
assert(creations == 2 and #textures == A.LIMIT + 1 and #containers == 1)
assert(shapeReads == 1, "new DoT layers did not resolve their slanted mask once")
for _, texture in ipairs(textures) do assert(texture.mask and texture.slantMask == movingMask) end
C.SetSlantMask(uf, nil)
for _, texture in ipairs(textures) do assert(texture.mask and not texture.slantMask) end
C.SetSlantMask(uf, movingMask)
for _, texture in ipairs(textures) do assert(texture.mask and texture.slantMask == movingMask) end
C.SetSlantMask(uf, nil)
private.SlantedHealth = setmetatable({}, { __index = function(_, key)
    error("warm aura paint looked up SlantedHealth." .. key)
end })
for _ = 1, 100 do C.Apply(uf, "nameplate1", true) end
private.SlantedHealth = nil
local container = containers[1]
assert(not container.slots.all1.shown and not container.slots.all2.shown,
    "a slot without an aura starts visible and shifts the warning mask")
do
    local before = writes
    private.Textures = { focusFill = "focus", HealthFill = function(frame) if frame == uf then return "focus" end end }
    C.Apply(uf, "nameplate1", true)
    local found
    for _, texture in ipairs(textures) do if texture.path == "focus" then found = true end end
    assert(found and writes == before, "focus texture repainted aura geometry or visibility")
    private.Textures.focusFill = nil
    C.Apply(uf, "nameplate1", true)
    -- W22-1: real Configure -> Apply changing only ScopeHealthFill updates
    -- aura layer textures with zero extra geometry or visibility writes.
    local scopeFill = "custom_fill_a"
    private.Textures = {
        focusFill = nil,
        ScopeHealthFill = function() return scopeFill end,
        HealthFill = function(frame) if frame == uf then return scopeFill end end,
    }
    assert(C.Configure(plateSupport.NameplateConfig(NS, cfg), false), "ScopeHealthFill change was ignored by Configure")
    local beforeCustom = writes
    C.Apply(uf, "nameplate1", true)
    local foundCustom
    for _, texture in ipairs(textures) do if texture.path == "custom_fill_a" then foundCustom = true end end
    assert(foundCustom and writes == beforeCustom,
        "non-focus custom health fill did not reach aura layers or repainted geometry")
    scopeFill = "custom_fill_b"
    assert(C.Configure(plateSupport.NameplateConfig(NS, cfg), false), "second ScopeHealthFill change was ignored")
    beforeCustom = writes
    C.Apply(uf, "nameplate1", true)
    foundCustom = nil
    for _, texture in ipairs(textures) do if texture.path == "custom_fill_b" then foundCustom = true end end
    assert(foundCustom and writes == beforeCustom,
        "Configure -> Apply ScopeHealthFill change repainted aura geometry or visibility")
    private.Textures = nil
end
-- Cold trade: prepare all mask variants/public tail markers so growth never
-- names a sealed marker. Native count and individual predicates remain
-- demand-built, preserving filtering budgets (maximum16) and warm no-ops.
assert(SlotCount(container) == 2 and markersMade == 3,
    "the prepared chain exceeded its cold native predicate/marker budget")
assert(container.editPreview == false, "12.1.5/Forever: the DoT container kept Edit Mode's sample auras")
-- Explicit priority: individual colors and none have their own level, above
-- the native fill, absorbs and the role tint (ARTWORK 0-3) and below the
-- native selection art and text (OVERLAY 0 and up).
local levels = {}
local allKey = A.LIMIT < 4 and "ARTWORK" .. (4 + A.LIMIT) or "OVERLAY" .. (A.LIMIT - 12)
local noneRank = A.LIMIT + 1
local noneKey = noneRank < 4 and "ARTWORK" .. (4 + noneRank) or "OVERLAY" .. (noneRank - 12)
for _, texture in ipairs(textures) do
    local key = texture.layer .. texture.sublevel
    assert(not levels[key] or key == allKey or key == noneKey, "unrelated DoT colors share a draw sublevel")
    levels[key] = (levels[key] or 0) + 1
    assert(texture.layer == "ARTWORK" and texture.sublevel > 3 and texture.sublevel <= 7
        or texture.layer == "OVERLAY" and texture.sublevel < 0 and texture.sublevel >= -8,
        "a DoT colour left the band between the role tint and the native text")
end
assert(levels[allKey] == A.LIMIT and levels[noneKey] == 1, "mask variants exceeded the fixed count chain")
local wrapper = container.parent
assert(wrapper.parent == WorldFrame and wrapper.ignoreChildrenForBounds,
    "oversized aura slots entered native nameplate bounds")
assert(wrapper.allPoints == health and health.parent == plate and health.height == 32,
    "helper setup changed the native plate hierarchy or dimensions")
local function NativePass(present, owner)
    owner = owner or container
    for _, slot in pairs(owner.slots) do
        local matched = false
        if owner.enabled then
            for id in pairs(present) do if slot.filter.includeSpellIDs[id] then matched = true break end end
        end
        -- Blizzard only clears an empty slot if it had an assigned aura.
        if matched or slot.assigned then
            slot.shown, slot.assigned = matched, matched
        end
    end
end
local Top
local function Bottom(region)
    if region.isHealth then return 0 end
    local p = region.points.BOTTOM
    if p then return (p.relative == "TOP" and Top(p.target) or Bottom(p.target)) + p.y end
    local top = region.points.TOP
    if top then return (top.relative == "TOP" and Top(top.target) or Bottom(top.target)) + top.y - (region.height or 0) end
    error("missing native anchor")
end
Top = function(region)
    return Bottom(region) + (region.collapse and not region.shown and 0 or region.height or 0)
end
-- The client draws by layer, then sublevel; within one sublevel the order is
-- undefined, so two covering colour textures there have no defined winner.
local LAYER_RANK = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
local function Above(a, b)
    if LAYER_RANK[a.layer] ~= LAYER_RANK[b.layer] then return LAYER_RANK[a.layer] > LAYER_RANK[b.layer] end
    assert(a.sublevel ~= b.sublevel, "two covering DoT colours share a draw sublevel: their order is undefined")
    return a.sublevel > b.sublevel
end
local function VisibleColor(bar)
    bar = bar or health
    local chosen
    for _, texture in ipairs(textures) do
        local visible, parent = texture.shown and texture.parent == bar, texture.parent
        while parent do visible, parent = visible and parent.shown, parent.parent end
        if visible then
            -- A mask whose frame is hidden clips nothing: its texture then
            -- covers the whole bar.
            local masked, owner = true, texture.mask.parent
            while owner do masked, owner = masked and owner.shown, owner.parent end
            local maskBottom = masked and Bottom(texture.mask)
            if (not masked or maskBottom < bar.height and maskBottom + texture.mask.height > 0)
                and (not chosen or Above(texture, chosen)) then chosen = texture end
        end
    end
    if not chosen then return nil end
    return string.format("%02x%02x%02x", math.floor(chosen.color[1] * 255 + .5),
        math.floor(chosen.color[2] * 255 + .5), math.floor(chosen.color[3] * 255 + .5))
end
for _, individual in ipairs({ false, true }) do
    for _, none in ipairs({ false, true }) do
        cfg.auraColorsIndividual, cfg.auraColorsNoneEnabled = individual, none
        C.Configure(plateSupport.NameplateConfig(NS, cfg))
        C.Apply(uf, "nameplate1", true)
        for mask = 0, 3 do
            local present = { [9999] = true }
            if mask % 2 == 1 then present[589] = true end
            if mask >= 2 then present[34914] = true end
            NativePass(present)
            local expected = mask == 3 and cfg.auraColorsAll or mask == 0 and none and cfg.auraColorsNone
                or individual and mask == 1 and "112233" or individual and mask == 2 and "445566" or nil
            assert(VisibleColor() == expected, "native collapsed mask predicate / layer priority differed from preview")
            -- The interface hidden (Alt+Z): the plates stay, and so do the
            -- masks beside them; the colors keep following the DoTs.
            UIParent.shown = false
            assert(VisibleColor() == expected, "with the interface hidden the colors covered the bar unmasked")
            UIParent.shown = true
        end
    end
end
assert(SlotCount(container) == 4, "two individual DoTs exceeded four native predicates")
local beforeFrames, beforeTextures, beforeWrites, beforeMarkers = creations, #textures, writes, markersMade
for _, slot in pairs(container.slots) do assert(slot.clicks == false and slot.motion == false) end
for i = 1, 100 do C.Apply(uf, "nameplate1", true) end
assert(creations == beforeFrames and #textures == beforeTextures and writes == beforeWrites
    and markersMade == beforeMarkers, "warm role/health repaint allocated or rewrote aura visuals")
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate1", true)
assert(writes == beforeWrites, "unrelated settings refresh rebuilt the native aura layout")
-- Catalog, talent and spec events force a fresh read (Skin.lua
-- OnAuraSpellsChanged): an equal selection leaves every plate as it is, a
-- changed one (a DoT no longer known) reconfigures it.
for i = 1, 5 do C.Configure(plateSupport.NameplateConfig(NS, cfg), true) end
C.Apply(uf, "nameplate1", true)
assert(writes == beforeWrites, "a forced read of unchanged DoTs re-anchored the plate")
info[12].isKnown = false
C.Configure(plateSupport.NameplateConfig(NS, cfg), true)
C.Apply(uf, "nameplate1", true)
assert(writes > beforeWrites, "a forced read missed a changed DoT selection")
info[12].isKnown = true
C.Configure(plateSupport.NameplateConfig(NS, cfg), true)
C.Apply(uf, "nameplate1", true)
NativePass({ [34914] = true })
assert(VisibleColor() == "445566", "the relearned DoT did not return to the selection")
-- In combat while auras are secret (a keystone pull) a changed selection
-- applies at once without rewriting the masks' restricted geometry.
-- 34914 alone tells the selections apart: no selected DoT without it, its
-- own color with it.
combat, secretAuras = true, true
info[12].isKnown = false
C.Configure(plateSupport.NameplateConfig(NS, cfg), true)
C.Apply(uf, "nameplate1", true)
NativePass({ [34914] = true })
assert(VisibleColor() == cfg.auraColorsNone, "a selection change in combat while auras were secret did not apply")
info[12].isKnown = true
C.Configure(plateSupport.NameplateConfig(NS, cfg), true)
C.Apply(uf, "nameplate1", true)
NativePass({ [34914] = true })
assert(VisibleColor() == "445566", "the restored selection did not apply in combat")
-- Changes during secret auras must update the public color textures and
-- native filters while preserving every existing mask's point identities.
local oldData, oldAll, oldNone = cfg.auraColorsData, cfg.auraColorsAll, cfg.auraColorsNone
local geometry = {}
for _, texture in ipairs(textures) do
    if texture.parent == health then
        local points = texture.mask.points
        geometry[texture.mask] = { points, points.LEFT, points.RIGHT, points.BOTTOM }
    end
end
fill = Region(health)
C.Apply(uf, "nameplate1", true)
NativePass({ [34914] = true })
assert(VisibleColor() == "445566", "a new fill lost the individual color while auras were secret")
for _, texture in ipairs(textures) do
    if texture.shown then assert(texture.allPoints == fill, "an active color kept the previous fill") end
end
cfg.auraColorsAll, cfg.auraColorsNone = "abcdef", "fedcba"
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate1", true)
NativePass({ [589] = true, [34914] = true })
assert(VisibleColor() == "abcdef", "the all color did not update while auras were secret")
NativePass({})
assert(VisibleColor() == "fedcba", "the warning color did not update while auras were secret")
local reordered = A.Decode(oldData)
reordered[101][1], reordered[101][2] = reordered[101][2], reordered[101][1]
cfg.auraColorsData = A.Encode(reordered)
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate1", true)
NativePass({ [34914] = true })
assert(VisibleColor() == "445566", "reordering DoTs changed their individual colors")
reordered[101] = { reordered[101][1] }
cfg.auraColorsData = A.Encode(reordered)
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate1", true)
NativePass({ [34914] = true })
assert(VisibleColor() == "abcdef", "shrinking to one DoT kept the previous all mask")
cfg.auraColorsIndividual, cfg.auraColorsNoneEnabled = false, false
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate1", true)
NativePass({})
assert(VisibleColor() == nil, "disabling the warning retained its previous mask")
cfg.auraColorsData, cfg.auraColorsAll, cfg.auraColorsNone = oldData, oldAll, oldNone
cfg.auraColorsIndividual, cfg.auraColorsNoneEnabled = true, true
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate1", true)
for mask, old in pairs(geometry) do
    local points = mask.points
    assert(points == old[1] and points.LEFT == old[2] and points.RIGHT == old[3] and points.BOTTOM == old[4],
        "configuration changed an existing mask's geometry")
end
assert(SlotCount(container) == 4, "reconfiguring two DoTs allocated more native predicates")
C.Restore(uf)
assert(not container.enabled and not wrapper.shown and VisibleColor() == nil,
    "removed plate retained its detached aura helpers")
plate = Region(WorldFrame)
plate.native = true
health.parent = plate
C.Apply(uf, "nameplate2", true)
assert(container.unit == "nameplate2" and wrapper.shown and wrapper.parent == WorldFrame
    and creations == beforeFrames, "recycled plate retained its previous unit or reparented/recreated helpers")
NativePass({ [589] = true })
assert(VisibleColor() == "112233")
health.shown = false
C.Apply(uf, "nameplate2", true)
assert(not health.shown and VisibleColor() == nil, "colors changed native plate visibility")
health.shown = true
assert(VisibleColor() == "112233", "detached helpers lost inherited native texture visibility")
-- A pooled plate frame first met in combat while auras are secret (a
-- keystone after a /reload): it is built at once and its colors follow the
-- DoTs, every slot sealed right after its initializeFrame.
local plate2 = Region(WorldFrame)
local health2 = Region(plate2)
plate2.native, health2.native, health2.isHealth, health2.height = true, true, true, 32
local fill2 = Region(health2)
function health2:GetStatusBarTexture() return fill2 end
local uf2 = { HealthBarsContainer = { healthBar = health2 } }
local made = creations
C.Apply(uf2, "nameplate7", true)
local waited = containers[#containers]
assert(rawequal(container.slots.all1.filter, waited.slots.all1.filter)
    and rawequal(waited.slots.single1.filter, waited.slots.all1.filter), "an unchanged spell filter was rebuilt per plate")
assert(creations == made + 2 and waited.unit == "nameplate7" and waited.enabled and waited.parent.shown,
    "a new plate met in combat while auras were secret was not built")
for present, expected in pairs({ [589] = "112233", [34914] = "445566", none = cfg.auraColorsNone,
    all = cfg.auraColorsAll }) do
    local ids = present == "none" and {} or present == "all" and { [589] = true, [34914] = true } or { [present] = true }
    NativePass(ids, waited)
    assert(VisibleColor(health2) == expected, "a plate built in combat while auras were secret showed the wrong color")
end
C.Restore(uf2)
combat, secretAuras = false, false
-- Forever with a gamepad panel open: a new plate waits for the panel instead
-- of handing Blizzard a slot build SmartNavigation would walk.
local plate3 = Region(WorldFrame)
local health3 = Region(plate3)
plate3.native, health3.native = true, true
health3.isHealth, health3.height = true, 32
local fill3 = Region(health3)
function health3:GetStatusBarTexture() return fill3 end
local uf3 = { HealthBarsContainer = { healthBar = health3 } }
panelOpen, made = true, creations
C.Apply(uf3, "nameplate8", true)
assert(creations == made and buildWaits[C] == C.Resume, "a nameplate built aura slots under an open gamepad panel")
shownPlates[uf3], panelOpen = "nameplate8", false
buildWaits[C](C)
waited = containers[#containers]
assert(creations == made + 2 and waited.unit == "nameplate8" and waited.enabled,
    "the plate that waited for the gamepad panel was not built after it closed")
local warningColor, configuredDoTs = cfg.auraColorsNone, cfg.auraColorsData
panelOpen, cfg.auraColorsNoneEnabled = true, false
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf3, "nameplate8", true)
NativePass({}, waited)
assert(VisibleColor(health3) == nil, "an open gamepad panel kept the disabled warning visible")
cfg.auraColorsNoneEnabled, cfg.auraColorsNone = true, "a053d1"
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf3, "nameplate8", true)
NativePass({}, waited)
assert(VisibleColor(health3) == "a053d1" and SlotCount(waited) == 4, "the warning change waited on a panel without a new slot build")
local expanded = A.Decode(configuredDoTs)
expanded[101][#expanded[101] + 1] = { id = 778, ids = { 778 }, color = "ab1234" }
cfg.auraColorsData = A.Encode(expanded)
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf3, "nameplate8", true)
assert(not waited.enabled and VisibleColor(health3) == nil and SlotCount(waited) == 4,
    "the previous warning remained visible while a new predicate was waiting")
panelOpen, cfg.auraColorsData, cfg.auraColorsNone = false, configuredDoTs, warningColor
C.Configure(plateSupport.NameplateConfig(NS, cfg))
buildWaits[C](C)
-- Blizzard's Edit Mode feeds containers sample auras. 12.1.5 and Forever
-- keep the real ones (the switch above), so their colors stay; 12.1.0 has no
-- switch: there the colors hide until Edit Mode closes.
C.SetEditMode(true)
assert(waited.editPreview == false and waited.enabled and waited.parent.shown,
    "Edit Mode hid the colors of a container that keeps its real auras")
C.SetEditMode(false)
previewSwitch = false
local plate4 = Region(WorldFrame)
local health4 = Region(plate4)
plate4.native, health4.native = true, true
local fill4 = Region(health4)
function health4:GetStatusBarTexture() return fill4 end
local uf4 = { HealthBarsContainer = { healthBar = health4 } }
shownPlates[uf4] = "nameplate9"
C.Apply(uf4, "nameplate9", true)
local sampled = containers[#containers]
assert(sampled.editPreview == nil and sampled.enabled and sampled.parent.shown)
C.SetEditMode(true)
assert(not sampled.enabled and not sampled.parent.shown and waited.enabled,
    "12.1.0: Edit Mode's sample auras drove the DoT colors")
C.Apply(uf4, "nameplate9", true)
assert(not sampled.enabled, "12.1.0: a repaint in Edit Mode showed the sampled colors")
C.SetEditMode(false)
assert(sampled.enabled and sampled.parent.shown and sampled.unit == "nameplate9",
    "the DoT colors did not come back after Edit Mode")
previewSwitch, shownPlates[uf4] = true, nil
C.Restore(uf4)
shownPlates[uf3] = nil
C.Restore(uf3)
combat = false
spec = 102
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate2", true)
NativePass({ [589] = true })
assert(VisibleColor() == cfg.auraColorsNone, "new spec read the old spec's list")
NativePass({ [777] = true })
assert(VisibleColor() == cfg.auraColorsAll, "runtime showed a lone DoT's individual color over the all color")
C.Apply(uf, "nameplate2", false)
assert(VisibleColor() == nil and not container.enabled and not wrapper.shown,
    "friendly plate retained detached harmful aura helpers")
cfg.look = 2
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate2", true)
assert(VisibleColor() == nil and not wrapper.shown)
cfg.look, cfg.auraColorsData = 4, ""
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate2", true)
assert(VisibleColor() == nil and not wrapper.shown, "zero selected DoTs retained aura helpers")

-- WoW Forever: the saved list ends at A.LIMIT IDs (NPC spells of the same name among them), the native filter tracks
-- every rank the host knows. 29228 is the level 60 Flame Shock, 13th of the host's group.
do
    local group = { 8050, 8052, 8053, 10447, 10448, 13729, 15039, 15096, 15616, 16804, 22423, 23038, 29228 }
    MSUF_NS = { MSUF_Auras3 = { AuraSpellIDAliases = { [8050] = group }, CompileCustomAuraAliases = function() end } }
    NS.Client.isForever = true
    cfg.auraColorsData = "1|102=8050,1,659ad2,0,8050.8052.8053.10447.10448.13729.15039.15096,M;777,1,ccddee,0,777,M"
    C.Configure(plateSupport.NameplateConfig(NS, cfg))
    C.Apply(uf, "nameplate2", true)
    NativePass({ [29228] = true, [777] = true })
    assert(VisibleColor() == cfg.auraColorsAll, "the level 60 rank of a tracked DoT did not count")
    NativePass({ [777] = true })
    assert(VisibleColor() == "ccddee", "the ranks of one DoT entered another DoT's filter")
    MSUF_NS, NS.Client.isForever, cfg.auraColorsData = nil, false, ""
    C.Configure(plateSupport.NameplateConfig(NS, cfg))
    C.Apply(uf, "nameplate2", true)
end

-- Maximal selections remain isolated for every public synthetic aura subset.
local many = {}
for i = 1, A.LIMIT do
    many[i] = { id = 1000 + i, ids = { 1000 + i }, enabled = true, color = string.format("%06x", i * 1000) }
end
spec = 101
cfg.auraColorsIndividual, cfg.auraColorsNoneEnabled = true, true
cfg.auraColorsData = A.Encode({ [101] = many })
combat, secretAuras = true, true
local grownTextures, grownMarkers = #textures, markersMade
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate3", true)
assert(SlotCount(container) == 2 * A.LIMIT, "the maximal selection exceeded the native predicate bound")
assert(#textures == grownTextures + A.LIMIT - 2 and markersMade == grownMarkers + 2 * A.LIMIT - 5,
    "growing the selected count rebuilt masks or exceeded the demand-built individual/tail marker budget")
for subset = 0, 2 ^ A.LIMIT - 1 do
    local present, first, count = {}, nil, 0
    for i, row in ipairs(many) do
        if math.floor(subset / 2 ^ (i - 1)) % 2 == 1 then
            present[row.id], first, count = true, first or row.color, count + 1
        end
    end
    NativePass(present)
    local expected = count == A.LIMIT and cfg.auraColorsAll or first or cfg.auraColorsNone
    assert(VisibleColor() == expected, "maximal selection mask priority changed")
    for _, slot in pairs(container.slots) do
        local owner = slot
        while owner do assert(owner ~= health and owner ~= plate); owner = owner.parent end
    end
end
assert(plate.shown and health.shown, "aura colors hid a native plate")
combat, secretAuras = false, false
cfg.auraColorsEnabled = false
C.Configure(plateSupport.NameplateConfig(NS, cfg))
C.Apply(uf, "nameplate3", true)
assert(not wrapper.shown and not container.enabled and VisibleColor() == nil)
local disabledWrites = writes
for i = 1, 100 do C.Apply(uf, "nameplate3", true) end
assert(writes == disabledWrites, "disabled detached helpers kept repainting")

local listener, watcher, changes = nil, nil, 0
NS.DB = {}
local config = { enemyAuraColorsEnabled = false, enemyAuraColorsAll = "ffffff", enemyAuraColorsNone = "dddddd",
    enemyAuraColorsIndividual = false, enemyAuraColorsNoneEnabled = false, enemyAuraColorsData = encoded }
local P = { catalog = { nameplates = { rules = { enemyAuraColorsEnabled = {}, neutralAuraColorsEnabled = {} } } }, Suite = NS, Combat = function() return combat end, Refresh = function() end,
    S = { Config = function() return config end, MenuChanged = function() end }, Get = function(_, key) return config[key] end,
    listeners = {} }
function P.Set(_, key, value) changes = changes + 1; config[key] = value; return true end
function P.SetMany(_, values)
    changes = changes + 1
    for key, value in pairs(values) do config[key] = value end
    return true
end
CreateFrame = function()
    local r = {}
    function r:SetScript(_, fn) self.callback = fn end
    function r:RegisterEvent(event) self.event = event end
    function r:UnregisterEvent() self.event = nil end
    watcher = r
    return r
end
NS.IsCombatLocked = NS.InCombat
assert(loadfile(root .. "/MSUF_Suite/Appearance/Bootstrap.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite/Appearance/CombatGate.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesAuraDraft.lua"))("MSUF_Suite_Options", P)
local D = P.NameplatesAuraDraft
-- The page's profile listener (Register.lua fans profile notifications out to P.listeners while the menu is open).
listener = P.listeners[D]
spec = 101
combat = true
D.Set("enemyAuraColorsEnabled", true)
D.Set("enemyAuraColorsEnabled", false)
D.Set("enemyAuraColorsAll", "abcdef")
assert(D.Get("enemyAuraColorsEnabled") == false and config.enemyAuraColorsAll == "ffffff" and changes == 0 and D.Pending())
watcher.callback()
assert(changes == 0 and watcher.event == "PLAYER_REGEN_ENABLED", "early combat-exit event lost the pending draft or wrote during lockdown")
combat = false
watcher.callback()
assert(changes == 1 and config.enemyAuraColorsAll == "abcdef" and not D.Pending(), "latest draft was not applied atomically")
combat = true
D.Set("enemyAuraColorsAll", "123456")
listener(D, "profile", "other")
listener(D, "profile", "original")
combat = false
watcher.callback()
assert(config.enemyAuraColorsAll == "abcdef", "draft survived A/B/A profile switch")
combat = true
D.Set("enemyAuraColorsAll", "123456")
config.enemyAuraColorsAll = "654321"
combat = false
watcher.callback()
assert(config.enemyAuraColorsAll == "654321", "draft overwrote a later profile/import setting")
local selection = A.Decode(config.enemyAuraColorsData)
local beforeChanges = changes
D.ResetColors()
local after = A.Decode(config.enemyAuraColorsData)
assert(changes == beforeChanges + 1 and #after[101] == #selection[101] and after[101][3].enabled == false)
assert(after[102][1].color == selection[102][1].color, "color reset changed another spec")
local originalRows = D.Rows()
local getColor, setColor = D.BindColor("enemyAuraColorsData", originalRows[1])
D.Edit(function(rows) rows[1], rows[2] = rows[2], rows[1] end)
D.selected = 102
setColor("111111")
local changed = A.Decode(config.enemyAuraColorsData)
assert(changed[101][2].id == 589 and changed[101][2].color == "111111"
    and changed[101][1].color == A.DEFAULT_COLOR and changed[102][1].color == "ccddee",
    "open picker redirected its write after reorder or spec selection")
assert(getColor() == "111111")
setColor(A.DEFAULT_COLOR)
local staleGet, staleSet = D.BindColor("enemyAuraColorsAll")
listener(D, "profile", "B")
listener(D, "profile", "A")
assert(staleSet("121212") == false and staleGet() == "48af97")
combat = true
D.Set("enemyAuraColorsAll", "123456")
D.Discard()
assert(not watcher.event and not D.Pending(), "discard left an active combat draft")
combat = false
watcher.callback()
assert(config.enemyAuraColorsAll == "48af97", "discarded draft applied")
print("Native DoT masks, curated host IDs, spec/profile/combat lifecycle and warm/disabled budgets passed")

-- Use each real host's bindings, whose normal callbacks refuse combat.
-- Feature-owned callbacks must reach the draft without touching the DB.
local hosts, currentHost = plateSupport.CompatibilityHosts(root)
for _, host in ipairs(hosts) do
    GetNumSpecializations = function() return 2 end
    C_Spell = { GetSpellName = function(id) return "Spell " .. id end, GetSpellTexture = function() return 1 end }
    local controls, metas, fonts = {}, {}, {}
    local function Widget()
        local w = { scripts = {} }
        function w:SetScript(event, callback) self.scripts[event] = callback end
        function w:SetOnValueChanged(callback) self.change = callback end
        function w:SetOnValueCommitted(callback) self.commit = callback end
        function w:SetValue(value) self.value = value end
        function w:SetChecked(value) self.checked = value end
        function w:SetText(value) self.text = value end
        function w:GetStringHeight() return 14 end
        function w:GetFrameLevel() return 1 end
        function w:GetParent() return nil end
        function w:CreateTexture() return Widget() end
        function w:CreateFontString()
            local font = Widget()
            fonts[#fonts + 1] = font
            return font
        end
        function w:SetTextColor(r, g, b, a)
            assert(type(r) == "number" and type(g) == "number" and type(b) == "number"
                and (a == nil or type(a) == "number"), host .. ": invalid native SetTextColor arguments")
            self.textColor = { r, g, b, a }
        end
        return setmetatable(w, { __index = function(_, key)
            if key:sub(1, 6) == "_msuf2" or key == "title" then return nil end
            return function() end
        end })
    end
    local M = { ApplyService = {}, IsConfigCombatLocked = function() return combat end,
        MarkMenuDataDirty = function() end, KeySet = function(...) return { ... } end,
        DeclareExactSearchPreparation = function() end, RegisterRuntimeControl = function() end,
        FindPageEntry = function() end,
        Theme = { colors = { text = { 1, 1, 1, 1 }, muted = { 0.5, 0.6, 0.7, 1 } } } }
    function M.AssignNamedValues(target, names, ...)
        local i = 0
        for name in names:gmatch("%S+") do i = i + 1; target[name] = select(i, ...) end
    end
    function M.Assign(target, values)
        for key, value in pairs(values) do target[key] = value end
    end
    function M.WordList(names)
        local values = {}
        for name in names:gmatch("%S+") do values[#values + 1] = name end
        return values
    end
    function M.KeySetFromWords(names)
        local values = {}
        for name in names:gmatch("%S+") do values[name] = true end
        return values
    end
    CreateFrame = Widget
    assert(loadfile(host .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_Theme.lua"))(
        "MSUF_Options", { MSUF2 = M, Translate = function(text) return text end, GetEffectiveLocale = function() return "enUS" end,
            UI = { fontSizes = { control = 13 }, FontSize = function(_, fallback) return fallback or 13 end,
                spacing = { optical = 2, xs = 4, sm = 8 }, Space = function(_, fallback) return fallback or 0 end, NormalizeFontSize = tonumber } })
    if host == currentHost then
        local exports = { PreparePixelLayoutLeaf = function(region) return region end,
            MSUF_SetFontChecked = function(region, ...) return region:SetFont(...) end,
            MSUF_ResolveSafeFontPath = function(path) return path end, MSUF_FontPathEquals = function(a,b) return a == b end,
            MSUF_ResolveFontKeyPath = function() end }
        assert(loadfile(host .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_Theme_Fonts.lua"))(
            "MSUF_Options", { MSUF2 = M, Require = function(name) return assert(exports[name]) end,
                MenuSkin = { TrackText = function() end }, UI = { NormalizeFontSize = tonumber } })
    end
    local bindings = assert(loadfile(host .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/MSUF_Menu2_Bindings.lua"))
    bindings("MSUF_Options", { MSUF2 = M, Require = function(name)
        assert(name == "MSUF_RunNextFrame", name)
        return function() error("unexpected slider scheduling in aura color controls") end
    end, History = { ProfileSystemNeedsInit = function() return false end, EnsureDB = function() return {} end } })
    function M.RegisterControlMetadata(control, meta) metas[meta.key], controls[meta.key] = meta, control end
    function M.AddTooltip() end
    function M.TrackRefresh(ctx, callback) M.AddRefresher(ctx, callback) end
    local W = { _Shared = {} }
    M.Widgets = W
    M.Theme.Button = Widget
    local widgetsFile = host ~= currentHost and "MSUF_Menu2_Widgets.lua" or "MSUF_Menu2_Widgets_ContextColors.lua"
    assert(loadfile(host .. "/MidnightSimpleUnitFrames_Options/Shell/Menu2/" .. widgetsFile))(
        "MSUF_Options", { MSUF2 = M, Require = function(name)
            assert(name == "MSUF_PixelLayoutRegion")
            return function(region) return region end
        end })
    function W.SettingsRows(ctx, _, spec)
        local grid = { controls = {}, bottomY = spec.y - #spec.rows * 40 }
        for _, row in ipairs(spec.rows) do
            local w = Widget()
            w.values = type(row.values) == "function" and row.values() or row.values
            controls[row.key], metas[row.key] = w, row
            grid.controls[row.id] = w
            if row.kind == "toggle" then M.BindToggle(ctx, w, row.get, row.set, row)
            else M.BindDropdown(ctx, w, row.get, row.set, row) end
        end
        return grid
    end
    function M.BindTextInputAt(ctx, _, _, _, _, _, get, set, blur, meta)
        local w = Widget()
        M.BindTextInput(ctx, w, get, set, blur, meta)
        controls[meta.key] = w
        return w
    end
    P.M, P.W = M, W
    P.T = { Button = Widget }
    P.HM = { GetSectionWidth = function() return 720 end }
    P.Tr = function(text) return text end
    P.Help = function(text) return text end
    P.Description = Widget
    -- Use the real Suite text bridge and host theme, including numeric C sinks.
    MSUF2 = M
    MSUFSuite = { Suite = P.S, FontRendering = {}, Database = {}, Registry = {AddListener=function() end},
        HostBridge = { Menu2 = function() return P.HM end } }
    local textBridge = {}
    assert(loadfile(root .. "/MSUF_Suite_Options/Menu/Bridge.lua"))("MSUF_Suite_Options", textBridge)
    P.Text, P.ArrowIcon = textBridge.Text, textBridge.ArrowIcon
    P.SetTranslatedText = function(widget, text) widget:SetText(text) end
    P.FinishBody = function() end
    P.RGB = NS.RGB
    CreateFrame = Widget
    P.Meta = function(_, _, key, classification, section)
        return { key = key, classification = classification, sectionId = section,
            historyMode = classification == "action" and "none" or nil,
            settingKey = classification == "setting" and "msufsuite.nameplates." .. key or nil }
    end
    combat, spec, D.selected = false, 101, 101
    config.enemyAuraColorsEnabled = false
    config.enemyAuraColorsData = A.Encode({ [101] = { saved[101][1] }, [102] = saved[102] })
    local baseline, before = config.enemyAuraColorsData, changes
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesAuraColors.lua"))("MSUF_Suite_Options", P)
    P.NameplatesAuraUI.Build({ key = "suite_nameplates", refreshers = {} }, Widget(), 688, function() end)
    assert(#fonts > 1, host .. ": nameplate labels bypassed the real theme")
    for _, font in ipairs(fonts) do
        local color, text = font.textColor, M.Theme.colors.text
        assert(color and color[1] == text[1] and color[2] == text[2] and color[3] == text[3],
            host .. ": supporting text lost the readable card text color")
    end
    local specMeta = metas["action.auraSpec"]
    assert(specMeta and specMeta.classification == "action" and specMeta.historyMode == "none"
        and specMeta.settingKey == nil, "spec selector advertises a false data setting")
    combat = true
    local toggle = controls.enemyAuraColorsEnabled
    toggle.scripts.OnClick(toggle)
    assert(D.Pending() and D.Get("enemyAuraColorsEnabled") == true and config.enemyAuraColorsEnabled == false,
        host .. ": real host binder blocked the feature draft toggle")
    controls["action.auraSpec"].change(101)
    controls["action.auraSample"].change("none")
    assert(D.sample == "none", host .. ": real host binder blocked preview selection")
    controls["action.auraSuggestion"].change(2)
    controls["action.auraCustom"].commit("335467")
    local rows = D.Rows()
    assert(#rows == 3 and rows[2].id == 34914 and rows[3].id == 335467,
        host .. ": real host binder blocked suggestion/custom-ID additions")
    local entry = controls["action.auraEntry1"]
    entry.scripts.OnClick(entry)
    assert(D.Rows()[1].enabled == false and config.enemyAuraColorsData == baseline and changes == before,
        host .. ": list edits bypassed the combat draft or the checkbox was blocked")
    combat = false
    watcher.callback()
    assert(changes == before + 1 and config.enemyAuraColorsEnabled == true and #A.Decode(config.enemyAuraColorsData)[101] == 3,
        host .. ": real UI draft did not flush in one transaction")
    -- The line about a mistyped aura ID belongs to that entry: any other action and the other plate type show
    -- the real status (closing the panel: suite_nameplates_shell_contract.lua).
    do
        local BAD, READY = "Enter a valid numeric aura ID", "Preview uses simulated DoTs"
        local known = { [BAD] = true, [READY] = true, ["Changes will apply after combat"] = true }
        local function Open(scope)
            local ctx, first, status = { key = "suite_nameplates", refreshers = {} }, #fonts, nil
            P.NameplatesAuraUI.Build(ctx, Widget(), 688, function() end, scope)
            for index = first + 1, #fonts do if known[fonts[index].text] then status = fonts[index] end end
            return function()
                for _, refresh in ipairs(ctx.refreshers) do (type(refresh) == "table" and (refresh.callback or refresh[1]) or refresh)() end
                return status.text
            end
        end
        local function Click(key) controls[key].scripts.OnClick(controls[key]) end
        config.enemyAuraColorsData = A.Encode({ [101] = { saved[101][1] }, [102] = saved[102] })
        config.neutralAuraColorsData = config.enemyAuraColorsData
        local neutral, enemy = Open("neutral"), Open("enemy")
        for _, case in ipairs({ { "picking a DoT", function() controls["action.auraSuggestion"].change(2) end },
            { "switching a DoT", function() Click("action.auraEntry1") end },
            { "moving a DoT", function() Click("action.auraDown1") end },
            { "another sample", function() controls["action.auraSample"].change("all") end } }) do
            controls["action.auraCustom"].commit("Corruption")
            assert(enemy() == BAD, host .. ": a mistyped aura ID got no answer")
            case[2]()
            assert(enemy() == READY, host .. ": " .. case[1] .. " kept the line about a mistyped aura ID")
        end
        controls["action.auraCustom"].commit("Corruption")
        combat = true
        Click("action.auraEntry1")
        assert(enemy() == "Changes will apply after combat", host .. ": a mistyped aura ID hides the pending change")
        combat = false
        watcher.callback()
        controls["action.auraCustom"].commit("Corruption")
        assert(neutral() == READY, host .. ": a mistyped Enemy aura ID shows on Neutral")
        controls["action.auraCustom"].commit("335467")
    end
    -- Resolve this feature's real targets through the host's actual contextual
    -- picker bridge. Exercise repeated drags and the cancel/restore callback.
    local shortcut, owners
    W.OpenColorContextPicker = function(_, targets) owners = targets end
    config.enemyAuraColorsIndividual, config.enemyAuraColorsNoneEnabled = true, true
    config.enemyAuraColorsData = A.Encode({ [101] = { saved[101][1] }, [102] = saved[102] })
    shortcut = W.AttachContextColorShortcut(Widget(), { getTargets = P.NameplatesAuraUI.ColorTargets, maxTargets = A.LIMIT + 2 })
    shortcut.scripts.OnClick(shortcut)
    assert(owners and #owners == 3, host .. ": feature picker lost global/individual color targets")
    local palette = { "04e18a", "f3027c", "126bd9" }
    for i, hex in ipairs(palette) do
        local r, g, b = NS.RGB(hex)
        owners[i]:SetRGB(r, g, b)
        owners[i]._msuf2OnColorChanged(r, g, b)
    end
    assert(config.enemyAuraColorsAll == palette[1] and config.enemyAuraColorsNone == palette[2]
        and A.Decode(config.enemyAuraColorsData)[101][1].color == palette[3],
        host .. ": contextual picker RGB did not reach the correct stored hex colors")
    local r, g, b = owners[3]:GetRGB()
    assert(r == 18 / 255 and g == 107 / 255 and b == 217 / 255, host .. ": picker readback changed RGB channels")
    owners[3]._msuf2OnColorChanged(1, 0, 0)
    owners[3]._msuf2OnColorChanged(r, g, b)
    assert(A.Decode(config.enemyAuraColorsData)[101][1].color == palette[3],
        host .. ": repeated picker writes/cancel failed to restore the individual color")
    local values = plateSupport.NameplateViews(NS, config).enemy
    for _, key in ipairs({ "auraColorsData", "auraColorsEnabled", "auraColorsAll", "auraColorsNone",
        "auraColorsNoneEnabled", "auraColorsIndividual" }) do cfg[key] = values[key] end
    C.Configure(plateSupport.NameplateConfig(NS, cfg))
    C.Apply(uf, "nameplate4", true)
    NativePass({ [589] = true })
    assert(VisibleColor() == palette[1] and A.Preview(A.Selected(D.Rows()), { [589] = true }, cfg) == palette[1],
        host .. ": picker all color differs from lone-DoT runtime/preview")
    -- A second DoT still missing: the picked individual color marks the first.
    local withSecond = A.Decode(config.enemyAuraColorsData)
    withSecond[101][2] = { id = 34914, ids = { 34914 }, enabled = true, color = "445566" }
    cfg.auraColorsData = A.Encode(withSecond)
    C.Configure(plateSupport.NameplateConfig(NS, cfg))
    C.Apply(uf, "nameplate4", true)
    NativePass({ [589] = true })
    assert(VisibleColor() == palette[3] and A.Preview(A.Selected(A.Decode(cfg.auraColorsData)[101]),
        { [589] = true }, cfg) == palette[3], host .. ": picker individual color differs from runtime/preview")
    NativePass({})
    assert(VisibleColor() == palette[2], host .. ": picker warning color differs from runtime")
    cfg.auraColorsIndividual = false
    C.Configure(plateSupport.NameplateConfig(NS, cfg))
    C.Apply(uf, "nameplate4", true)
    NativePass({ [589] = true, [34914] = true })
    assert(VisibleColor() == palette[1], host .. ": picker all color differs from runtime")
    local attach = W.AttachContextColorShortcut
    W.AttachContextColorShortcut = nil
    P.NameplatesAuraUI.Build({ key = "suite_nameplates", refreshers = {} }, Widget(), 688, function() end)
    W.AttachContextColorShortcut = attach
end
print("Actual Retail/Classic themes and callbacks: numeric fonts, drafts, picker RGB persistence and runtime/preview colors passed")
