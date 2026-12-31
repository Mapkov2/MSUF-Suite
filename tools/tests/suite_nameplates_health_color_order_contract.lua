-- Aggro color, base color, target pattern, cast color and DoT colors on one hostile health bar: the player's order
-- decides which one shows, the DoT colors stay right below the aggro and base color, and the preview shows what the game
-- draws. Runs the real settings, Threat.lua, EasyFeatures.lua, AuraColors.lua, Mouseover.lua and preview painter; the
-- plate below resolves layers and masks like the client: the highest opaque texture hides the rest.
local root = assert(arg[1], "repository root required"):gsub("\\", "/")
local World = dofile(root .. "/tools/tests/suite_search_world.lua")
local ID, UNIT, SPEC = "nameplates", "nameplate1", 265
local COLORS = { aggro = "ff0000", base = "00ff00", cast = "0000ff" }
local ROLE, ALL, NONE = "808080", "aa00aa", "bbbb00"
local DEFAULT = { "aggro", "base", "pattern", "cast" }
local failures, compared = {}, 0

local function Orders()
    local orders = {}
    for _, a in ipairs(DEFAULT) do for _, b in ipairs(DEFAULT) do for _, c in ipairs(DEFAULT) do for _, d in ipairs(DEFAULT) do
        if a ~= b and a ~= c and a ~= d and b ~= c and b ~= d and c ~= d then orders[#orders + 1] = { a, b, c, d } end
    end end end end
    return orders
end
local function Rank(texture) return (texture.layer == "OVERLAY" and 16 or 0) + texture.sublevel end

-- Blizzard seals an aura slot after initializeFrame; whatever hangs on it is then closed to addon code.
local function Sealed(region)
    if not region then return false end
    if region.sealed then return true end
    for _, point in pairs(region.points or {}) do if Sealed(point.target) then return true end end
    return false
end

local function Regions()
    local list, methods, moves = {}, {}, { count = 0 }
    methods.__index = methods
    for _, name in ipairs({ "ClearAllPoints", "SetTexCoord", "SetRotation", "SetTextColor", "SetIgnoringChildrenForBounds",
        "SetMouseClickEnabled", "SetMouseMotionEnabled" }) do methods[name] = function() end end
    function methods:CanBeAccessedInContext() return true end
    function methods:IsProtected() return false end
    function methods:IsShown() return self.shown end
    function methods:Show() self.shown = true end
    function methods:Hide() self.shown = false end
    function methods:SetShown(shown) self.shown = shown == true end
    function methods:SetAlpha(alpha) self.alpha = alpha end
    function methods:SetAllPoints(target) self.target = target end
    function methods:SetBlendMode(mode) self.add = mode == "ADD" end
    function methods:SetTexture(path) self.texture = path end
    function methods:SetColorTexture(r, g, b, a)
        self.texture = nil
        self.Color = function() return r, g, b, a or 1 end
    end
    function methods:SetVertexColor(r, g, b, a) self.Color = function() return r, g, b, a or 1 end end
    -- The engine reads the boolean, secret or not.
    function methods:SetVertexColorFromBoolean(value, yes, no)
        self.Color = function()
            if type(value) == "table" then return (value.truth and yes or no):GetRGBA() end
            return (value and yes or no):GetRGBA()
        end
    end
    function methods:SetDrawLayer(layer, sublevel)
        moves.count = moves.count + 1
        self.layer, self.sublevel = layer, sublevel or 0
    end
    function methods:GetStatusBarTexture() return self.fill end
    function methods:GetParent() end
    function methods:SetSize(_, height) self.height = height end
    function methods:SetHeight(height) self.height = height end
    function methods:SetCollapsesLayout(value) self.collapse = value end
    function methods:SetPoint(point, target, relative, _, y)
        assert(not Sealed(self) and not Sealed(target), "a sealed aura slot was named as an anchor")
        self.points = self.points or {}
        self.points[point] = { target = target, relative = relative, y = y or 0 }
    end
    function methods:AddMaskTexture(mask)
        assert(not Sealed(mask), "a mask of a sealed aura slot was named")
        self.masks = self.masks or {}
        self.masks[#self.masks + 1] = mask
        -- Blizzard stops at three per texture (EncounterTimelineTrackView.lua); the bar's shape needs one.
        assert(#self.masks <= 2, "no room for the shape mask")
    end
    local function New(values) return setmetatable(values or { shown = true }, methods) end
    function methods:CreateMaskTexture() return New() end
    function methods:CreateTexture(_, layer, _, sublevel)
        local texture = New({ shown = true, layer = layer, sublevel = sublevel or 0 })
        list[#list + 1] = texture
        return texture
    end
    function methods:AddAuraSlot(key, _, options)
        local slot = New()
        options.initializeFrame(slot)
        slot.sealed, slot.filter = true, options.candidateFilters
        self.slots = self.slots or {}
        self.slots[key] = slot
    end
    function methods:SetAuraSlotCandidateFilters(key, filter) self.slots[key].filter = filter end
    function methods:SetEnabled() end
    function methods:SetUnit() end
    return New, list, moves
end

-- Where the native layout puts a region, up from the bottom of the health bar.
local Top
local function Bottom(region)
    if region.isHealth then return 0 end
    local point = region.points.BOTTOM
    if point then return (point.relative == "TOP" and Top(point.target) or Bottom(point.target)) + point.y end
    point = region.points.TOP
    return (point.relative == "TOP" and Top(point.target) or Bottom(point.target)) + point.y - region.height
end
Top = function(region) return Bottom(region) + (region.collapse and not region.shown and 0 or region.height) end

local function Visible(texture, height)
    if not texture.shown then return false end
    for _, mask in ipairs(texture.masks or {}) do
        local bottom = Bottom(mask)
        if bottom >= height or bottom + mask.height <= 0 then return false end
    end
    return texture.texture == "stripes" or (select(4, texture.Color()) or 1) > 0
end

local function LoadPlate(W, flavor, state)
    local Suite, env, idle = W.Suite, W.env, function() end
    local Kinds, config = Suite.NameplateKinds, Suite.Suite.Config(ID)
    env.UnitDetailedThreatSituation = function() return state.aggro end
    env.UnitCastingInfo = function() if state.casting then return "Spell", "Spell", 1, 0, 1, false, 1, false end end
    env.UnitChannelInfo = idle
    env.C_SpecializationInfo.GetSpecialization = function() return 1 end
    env.C_SpecializationInfo.GetSpecializationInfo = function() return SPEC, "Affliction" end
    local hooks, New, textures, moves = {}, Regions()
    env.hooksecurefunc = function(_, name, callback) if callback then hooks[name] = callback end end
    local NS = setmetatable({ IsSecret = function(value) return rawequal(value, state.secret) end,
        Public = function(value) return not rawequal(value, state.secret) end, InCombat = function() return state.combat end,
        ResolveTexture = function(path) if path and path ~= "" then return path end end,
        Client = { isForever = flavor == "Forever", AuraBuildBlocked = function() return false end,
            RealAurasOnly = function() return true end },
        Safety = { IsForbidden = function() return false end, HookScript = idle } }, { __index = Suite })
    local overlays, enabled = {}, function() return true end
    local health, cast, uf = New({ shown = true, isHealth = true, height = 32 }), New(), New()
    local plate = New({ shown = true, UnitFrame = uf })
    env.C_NamePlate = { GetNamePlateForUnit = function(unit)
        if unit ~= "mouseover" or not state.away then return plate end
    end }
    local private = { NS = NS, Suite = Suite.Suite, Mode = { LOOK_BLIZZARD = 2 }, UnitKinds = {}, RoleKey = {},
        CanAccess = function(region) return region ~= nil end, CanAccessContext = function(region) return region ~= nil end,
        PlateConfig = function() return Kinds.Views[state.scope] end, PlateScope = function() return state.scope end,
        PlatePrefix = function() return "enemy" end,
        SlantedHealth = { FillMask = idle, AcquireOverlay = function(_, bar, key, create)
            overlays[key] = overlays[key] or create(bar)
            return overlays[key]
        end },
        Geometry = { Writable = enabled, CombatWritable = function() return not state.blocked end }, Textures = { HealthFill = idle },
        Selection = { ReadAggro = function() return false end },
        TargetResource = { Configure = idle, Attach = idle, Selection = idle } }
    for _, file in ipairs({ "Threat", "Mouseover", "EasyFeatures", "AuraColors" }) do
        assert(W.world:LoadFile(root .. "/MSUF_Suite_Nameplates/" .. file .. ".lua", "MSUF_Suite_Nameplates", private))
    end
    health.fill, uf.isFriend, uf.name, uf.HealthBarsContainer = New(), false, New(), { healthBar = health }
    for _, method in ipairs({ "HandleCastStart", "UpdateInterruptibleState", "PlayInterruptAnims", "PlayFinishAnim", "UpdateIconShown" }) do
        cast[method] = idle
    end
    local role = health:CreateTexture(nil, "ARTWORK", nil, 3)
    role:SetColorTexture(Suite.RGB(ROLE))
    local owner = { active = true, config = config, pendingPlates = {},
        context = { Event = function(_, _, callback) hooks.mouseover = callback end, RemoveEvent = idle,
            Ticker = function() return { Cancel = idle } end } }
    private.Mouseover.Bind(owner)
    private.AuraColors.Bind(owner, idle)
    local create, containers = env.CreateFrame, {}
    local function Build(kind)
        local frame = New()
        if kind == "AuraContainer" then containers[#containers + 1] = frame end
        return frame
    end

    local Plate = { overlays = overlays, textures = textures, moves = moves, role = role, private = private, health = health }
    local draw = Suite.NameplateStyle.Decor
    local glow = draw.MouseGlow
    draw.MouseGlow = function(...)
        Plate.glow = glow(...)
        Plate.glowPaints = (Plate.glowPaints or 0) + 1
        return Plate.glow
    end
    function Plate.Hover(on)
        state.away = not on
        hooks.mouseover()
    end
    function Plate.NameOnly(on)
        private.FriendlyNames.IsNameOnly = function() return on end
        private.Mouseover.SyncUnit(uf)
    end
    -- Skin.lua: what a changed setting recompiles, and the paint sequence of a plate.
    function Plate.Configure(restoringBar)
        if restoringBar then private.FriendlyNames = { plain = { [uf] = true }, IsNameOnly = idle } end
        private.Threat.Refresh()
        private.EasyFeatures.Configure(owner)
        local sync = private.Mouseover.Configure(private.EasyFeatures.hoverPatterns)
        private.AuraColors.Configure(config)
        private.UnitKinds[uf] = state.scope == "enemy" and "enemyNpc" or "neutralNpc"
        if restoringBar then private.FriendlyNames.plain[uf] = nil end
        private.Threat.Apply(uf, Kinds.Views[state.scope], UNIT, health, false)
        env.CreateFrame = Build
        private.AuraColors.Apply(uf, UNIT, true, state.scope)
        env.CreateFrame = create
        private.EasyFeatures.Paint(uf, health, cast, "enemy", UNIT, true)
        if sync then sync() else hooks.mouseover() end
    end
    -- What happens in a fight: threat, cast and aura changes, without another paint of the plate.
    function Plate.Fight()
        private.Threat.HealthChanged(uf, UNIT)
        if cast.shown ~= state.casting then
            cast.shown = state.casting
            hooks[state.casting and "HandleCastStart" or "PlayFinishAnim"](cast)
        end
        for _, container in ipairs(containers) do
            for _, slot in pairs(container.slots or {}) do
                slot.shown = false
                for id in pairs(slot.filter.includeSpellIDs) do slot.shown = slot.shown or state.present[id] == true end
            end
        end
    end
    -- The visible color, whether the pattern shows on it, and what is wrong with the layers.
    function Plate.Look(own)
        local top, pattern, shown, problem = role, nil, {}, nil
        for _, texture in ipairs(textures) do
            if not texture.add and Visible(texture, health.height) then
                shown[#shown + 1] = texture
                if texture.texture == "stripes" then pattern = texture elseif Rank(texture) >= Rank(top) then top = texture end
            end
        end
        for _, texture in ipairs(shown) do
            if Rank(texture) >= 14 then problem = "a health color covers the gradient, the gloss or the native art" end
            for _, other in ipairs(shown) do
                -- The cast color has always shared the layer of the role tint.
                if texture ~= other and Rank(texture) == Rank(other) and Rank(texture) >= Rank(top)
                    and texture ~= role and other ~= role then problem = "two visible health colors share a layer" end
            end
        end
        local r, g, b = top.Color()
        local color, striped = ("%02x%02x%02x"):format(r * 255, g * 255, b * 255), pattern ~= nil and Rank(pattern) > Rank(top)
        -- Aggro, base and DoT colors have always covered the additive highlight; the pattern and the cast color never did.
        local lifted = striped and pattern or color == COLORS.cast and top
        if own and lifted and Rank(lifted) > Rank(overlays.mouseHighlight) then problem = "the order covers the mouseover highlight" end
        return color, striped, problem
    end
    return Plate
end

local FILLS = { { aggro = true, base = true }, { aggro = true }, { base = true }, {} }
local FIGHTS = { { false, false }, { false, true }, { true, false }, { true, true }, { "secret", true }, { "secret", false } }
-- Which of the eight tracked DoTs are up; false: the DoT colors are off.
local DOTS = { false, {}, { 1 }, { 7 }, { 8 }, { 7, 8 }, { 1, 2, 3, 4, 5, 6, 7, 8 } }

local function DotColor(up)
    if #up == 8 then return ALL end
    return up[1] and ("0%d0%d0%d"):format(up[1], up[1], up[1]) or NONE
end

-- The topmost active color of an order and whether the pattern stands above it, from the rule alone.
local function Expected(order, fills, aggro, casting, up)
    local active = { aggro = fills.aggro and aggro, base = fills.base, cast = casting }
    local above, color, pattern = fills.base and "base" or fills.aggro and "aggro", nil, false
    local function Dots() if up then color = color or DotColor(up) end end
    if not above then Dots() end
    for _, key in ipairs(order) do
        if key == "pattern" then pattern = color == nil elseif active[key] then color = color or COLORS[key] end
        if key == above then Dots() end
    end
    return color or ROLE, pattern
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local W = World(root, root .. "/../MidnightSimpleUnitFrames-8.0", flavor, "enUS")
    local P, Suite, env = W.P, W.Suite, W.env
    local Kinds, config, A, Draft = Suite.NameplateKinds, Suite.Suite.Config(ID), Suite.NameplateAuraColors, P.NameplatesAuraDraft
    local state = { aggro = false, casting = false, present = {}, scope = "enemy", secret = { truth = true } }
    local Plate = LoadPlate(W, flavor, state)
    local function check(value, message) if not value then failures[#failures + 1] = flavor .. ": " .. message end end
    config.enemy = true
    Draft.sample = "custom"
    local rows = {}
    for i = 1, 8 do rows[i] = { id = 1000 + i, ids = { 1000 + i }, enabled = true, color = ("0%d0%d0%d"):format(i, i, i) } end

    local function Preview()
        local sample = { prefix = "enemy", pattern = {} }
        local color = P.NameplatesPreviewExtras.AggroHealth({ aggroSample = state.aggro ~= false }, sample,
            { view = Kinds.Views[state.scope], scope = state.scope, showCast = state.casting, styled = true },
            state.dots and Draft.Color(state.scope) or ROLE)
        return color, not sample.patternCovered
    end

    -- One order with every fill, DoT and fight state. own: the player's own order is on.
    local function Try(kind, name, order, own)
        local function Key(legacy) return Kinds.Key(kind, legacy) end
        for _, fills in ipairs(FILLS) do
            for _, up in ipairs(kind == "enemy" and DOTS or { false, DOTS[#DOTS] }) do
                state.dots = up ~= false
                config[Key("enemyBaseFillEnabled")], config[Key("enemyAggroFillEnabled")] = fills.base == true, fills.aggro == true
                config[Key("auraColorsEnabled")] = state.dots
                Kinds.Resolve(config)
                for i = 1, 8 do state.present[1000 + i] = nil end
                for _, i in ipairs(up or {}) do state.present[1000 + i] = true end
                Draft.present = state.present
                Plate.Configure()
                for _, fight in ipairs(FIGHTS) do
                    state.aggro, state.casting = fight[1] == "secret" and state.secret or fight[1], fight[2]
                    Plate.Fight()
                    local color, pattern = Expected(order, fills, fight[1] ~= false, fight[2], up)
                    local where = ("%s, %s, base %s, aggro %s %s, casting %s, DoTs %s"):format(kind, name, tostring(fills.base),
                        tostring(fills.aggro), tostring(fight[1]), tostring(fight[2]), up and "{" .. table.concat(up, " ") .. "}" or "off")
                    -- Without an own order the layers are the ones from before: "no DoT" and the last DoTs share theirs there.
                    if own or not up or #up == 8 or up[1] == 1 then
                        local seen, striped, problem = Plate.Look(own)
                        check(not problem, ("game, %s: %s"):format(where, tostring(problem)))
                        check(seen == color and striped == pattern, ("game, %s: %s, pattern %s instead of %s, pattern %s"):format(where,
                            tostring(seen), tostring(striped), tostring(color), tostring(pattern)))
                    end
                    local seen, striped = Preview()
                    check(seen == color and striped == pattern, ("preview, %s: %s, pattern %s instead of %s, pattern %s"):format(where,
                        tostring(seen), tostring(striped), tostring(color), tostring(pattern)))
                    compared = compared + 1
                end
            end
        end
    end

    for _, kind in ipairs({ "enemy", "neutral" }) do
        state.scope = kind
        local function Key(legacy) return Kinds.Key(kind, legacy) end
        assert(P.SetMany(ID, { [Key("enemyBaseFillColor")] = COLORS.base, [Key("enemyAggroFillColor")] = COLORS.aggro,
            [Key("castHealthColors")] = true, [Key("castHealthInterruptible")] = COLORS.cast, [kind .. "TargetPatternTexture"] = "stripes",
            [Key("mouseoverHighlight")] = true, [Key("auraColorsNoneEnabled")] = true, [Key("auraColorsIndividual")] = true,
            [Key("auraColorsAll")] = ALL, [Key("auraColorsNone")] = NONE, [Key("auraColorsData")] = A.Encode({ [SPEC] = rows }) }))
        local moved = Plate.moves.count
        Try(kind, "no own order", DEFAULT)
        check(kind ~= "enemy" or Plate.moves.count == moved, "the layers moved without an own order")
        local editor = P.NameplateBarTextures.Editors.healthPriority
        check(editor, kind .. ": the player cannot choose the order")
        if editor then
            -- The list of the settings column: dragging its rows saves the order, once the switch is on.
            local bridge, list = Suite.HostBridge, nil
            local build = bridge.HighlightPriorityRows
            bridge.HighlightPriorityRows = function(_, _, definitions, options)
                list = { definitions = definitions, options = options }
                return { GetHeight = function() return 100 end }, function(order) list.order = order end
            end
            editor({}, env.CreateFrame("Frame"), 240, nil, 0, true, nil, nil, kind)
            bridge.HighlightPriorityRows = build
            check(table.concat(list.order, " ") == table.concat(DEFAULT, " ") and #list.definitions == 4
                and list.definitions[1].label == "Aggro", "the list does not start with today's order")
            local function Drag(order)
                local rowsNow = {}
                for slot, key in ipairs(order) do rowsNow[slot] = { key = key, slotIndex = slot } end
                list.options.onReorder(rowsNow)
            end
            Drag({ "cast", "aggro", "base", "pattern" })
            check(P.Get(ID, Key("enemyHealthColorOrder")) == "1234", "the order changed with the switch off")
            assert(P.Set(ID, Key("enemyHealthColorPriority"), true))
            for _, order in ipairs(Orders()) do
                Drag(order)
                Try(kind, table.concat(order, " > "), order, true)
            end
            assert(P.Set(ID, Key("enemyHealthColorPriority"), false))
            Try(kind, "own order switched off again", DEFAULT)
        end
        config[Key("mouseoverHighlight")] = false
        config[Key("enemyBaseFillEnabled")], config[Key("enemyAggroFillEnabled")], config[Key("auraColorsEnabled")] = false, false, false
        config[kind .. "HoverPatternTexture"] = "hover-stripes"
        config[kind .. "HoverPatternEnabled"] = true
        config[Key("mouseoverTextureEnabled")], config[Key("mouseoverTexture")], config[Key("mouseoverTextureAlpha")] = true, "smooth", 60
        config[Key("mouseoverGlow")], config[Key("mouseoverGlowSize")], config[Key("mouseoverGlowAlpha")] = true, 6, 40
        Kinds.Resolve(config)
        Plate.Configure()
        local pattern, texture = Plate.overlays.pattern, Plate.overlays.mouseTexture
        local glow = Plate.glow
        assert(glow and glow.glow.host:IsShown() and glow.glowSoft.host:IsShown(), "missing mouseover glow")
        check(glow.glow.size == 6 and glow.glow.alpha == .4, kind .. " ignored glow style")
        check(pattern and pattern.shown and pattern.texture == "hover-stripes", kind .. " target swallowed the hover pattern")
        check(texture and texture.shown and texture.texture == "smooth" and texture.alpha == .6, kind .. " missing independent hover texture")
        Plate.Hover(false)
        check(not glow.glow.host:IsShown() and not glow.glowSoft.host:IsShown(), kind .. " glow stayed up on leave")
        check(pattern and pattern.shown and pattern.texture == "stripes", kind .. " failed to restore target pattern")
        check(not texture or not texture.shown, kind .. " retained a mouseover texture on leave")
        local count = #Plate.textures
        Plate.Hover(true)
        local paints = Plate.glowPaints
        Plate.Hover(true)
        check(Plate.glowPaints == paints and Plate.glow == glow, kind .. " repeated a stable glow paint")
        check(#Plate.textures == count, kind .. " allocated a second hover texture")
        Plate.Configure(true)
        check(glow.glow.host:IsShown() and texture.shown, kind .. " switching from name-only lost a stationary pointer")
        Plate.NameOnly(true)
        check(not glow.glow.host:IsShown() and not texture.shown, kind .. " name-only kept the hover effects")
        Plate.Hover(false)
        Plate.Hover(true)
        Plate.NameOnly(false)
        check(glow.glow.host:IsShown() and texture.shown, kind .. " a bar revealed in combat lost a stationary pointer")
        Plate.Hover(false)
        config[Key("mouseoverHighlight")] = true
        Kinds.Resolve(config)
        Plate.Configure()
        state.combat, state.blocked = true, true
        Plate.Hover(true)
        check(not glow.glow.host:IsShown() and not texture.shown and Plate.private.Mouseover.retry, kind .. " protected hover was painted")
        check(Plate.overlays.mouseHighlight.shown, kind .. " blocked texture and glow suppressed an available highlight")
        Plate.private.Mouseover.Restore({})
        state.combat, state.blocked = false, false
        Plate.private.Mouseover.RetryEffects()
        check(glow.glow.host:IsShown() and texture.shown, kind .. " did not replay the current hover")
        state.combat, state.blocked = true, true
        Plate.Hover(false)
        Plate.Hover(true)
        Plate.Hover(false)
        state.combat, state.blocked = false, false
        Plate.private.Mouseover.RetryEffects()
        check(not glow.glow.host:IsShown() and not texture.shown, kind .. " repainted a stale hover")
        config[Key("mouseoverHighlight")] = false
        Plate.Hover(true)
        config[Key("highlightPriority")], config[Key("highlightOrder")] = true, "1234"
        config[Key("mouseoverTextureEnabled")], config[Key("mouseoverGlow")] = false, false
        Kinds.Resolve(config)
        Plate.Configure()
        check(pattern and pattern.texture == "stripes" and not texture.shown, kind .. " ignored custom priority or texture switch")
        check(not glow.glow.host:IsShown(), kind .. " disabling glow failed")
        local oldHide, border = config.hideHealthBarBorders
        config[Key("highlightPriority")] = false
        config[kind .. "HoverPatternEnabled"], config[Key("mouseoverMarkerEnabled")] = false, true
        Kinds.Resolve(config)
        Plate.Configure()
        local marker
        for _, region in ipairs(Plate.textures) do if region._markerView then marker = region end end
        assert(marker and marker.shown and marker.texture and pattern.texture == "stripes",
            kind .. " default marker invisible or disabled pattern covered the target")
        config[Key("mouseoverMarkerStyle")] = 4
        config[kind .. "HoverPatternEnabled"] = true
        Kinds.Resolve(config)
        Plate.Configure()
        check(marker.shown and marker.texture:find("ChevronDouble", 1, true) and pattern.texture == "hover-stripes",
            kind .. " failed to restore the pattern alongside the selected marker")
        Plate.Hover(false)
        check(not marker.shown and pattern.texture == "stripes", kind .. " did not clear the two effects on leave")
        Plate.Hover(true)
        config[Key("mouseoverMarkerEnabled")], config[kind .. "HoverPatternTexture"] = false, ""
        Kinds.Resolve(config)
        Plate.Configure()
        check(not marker.shown and pattern.shown and pattern.texture ~= "stripes" and pattern.texture ~= "hover-stripes",
            kind .. " default pattern invisible or switched-off marker still painted")
        config[kind .. "HoverPatternEnabled"] = false
        Plate.private.Selection.HighlightMouseover = function(_, on) border = on end
        for mask = 0, 7 do
            local rim, overlay, light = mask % 2 == 1, mask % 4 >= 2, mask >= 4
            config[Key("highlightMouseover")], config[Key("mouseoverTextureEnabled")], config[Key("mouseoverGlow")] = rim, overlay, light
            config.hideHealthBarBorders = not rim
            Kinds.Resolve(config)
            border = false
            Plate.Configure()
            check(border == rim and texture.shown == overlay and glow.glow.host:IsShown() == light,
                kind .. " coupled border, texture or glow at combination " .. mask)
            check(config[Key("mouseoverTexture")] == "smooth", kind .. " lost the stored texture")
            Plate.Hover(false)
            check(not border and not texture.shown and not glow.glow.host:IsShown(), kind .. " left an effect on mouse-out")
            Plate.Hover(true)
        end
        config.hideHealthBarBorders = oldHide
        config[Key("highlightMouseover")], config[Key("mouseoverGlow")] = false, false
        config[Key("mouseoverTextureEnabled")], config[Key("mouseoverTexture")] = false, ""
        Kinds.Resolve(config)
        Plate.Configure()
        Plate.Hover(false)
        config[kind .. "HoverPatternTexture"], config[Key("highlightPriority")] = "", false
        state.away = false
    end
end

assert(#failures == 0, ("nameplate health colors, %d differences:\n%s"):format(#failures,
    table.concat(failures, "\n", 1, math.min(#failures, 14))))
print(("The order of the health colors is the player's choice, in the game and in the preview (%d states)"):format(compared))
