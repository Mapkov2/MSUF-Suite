local root = assert(arg[1])
local file = assert(loadfile(root .. "/MSUF_Suite_QualityOfLife/TargetDotEstimate.lua"))
-- As the client's secret: Lua may pass it on, never compare it by size or calculate with it.
local function Refuse() error("Lua calculated with a secret", 2) end
local secret = setmetatable({}, { __lt = Refuse, __le = Refuse, __add = Refuse, __sub = Refuse, __mul = Refuse,
    __div = Refuse, __unm = Refuse, __concat = Refuse })

local function Run(locale, description)
    local combat, enteringCombat, restricted = false, false, false
    local fill, reverse, axis, auras = {}, false, "HORIZONTAL", {}
    local health, maximum, shade, moves = 800, 1000, nil, 0
    local handlers, module = {}, nil
    local attackable, auraReads = true, 0
    local bar = {}
    local function Public(value) return value ~= secret end
    local function CreateShade(kind, _, parent)
        assert(kind == "StatusBar" and parent == bar, "only a status bar can divide by a secret health")
        assert(not combat and not enteringCombat, "shade created at combat entry")
        shade = { colors = 0, shows = 0 }
        local texture = {}
        function texture:SetDrawLayer(layer, sublevel) shade.layer, shade.sublevel = layer, sublevel end
        function shade:Hide() self.visible = false end
        function shade:Show() self.shows, self.visible = self.shows + 1, true end
        function shade:SetStatusBarTexture() end
        function shade:GetStatusBarTexture() return texture end
        function shade:SetFrameLevel(level) self.level = level end
        function shade:ClearAllPoints()
            assert(not combat and not enteringCombat, "anchor cleared in combat")
        end
        function shade:SetAllPoints(region)
            assert(not combat and not enteringCombat, "anchor changed in combat")
            assert(region == fill, "wrong fill anchor")
            moves = moves + 1
        end
        function shade:SetOrientation(value) self.axis = value end
        function shade:SetReverseFill(value) self.edge = value and "RIGHT" or "LEFT" end
        function shade:SetMinMaxValues(low, high) self.low, self.high = low, high end
        function shade:SetValue(value) self.value = value end
        function shade:SetStatusBarColor(r) self.colors, self.lethal = self.colors + 1, r < 1 end
        return shade
    end
    function bar:GetStatusBarTexture() return fill end
    function bar:GetReverseFill() return reverse end
    function bar:GetOrientation() return axis end
    function bar:GetFrameLevel() return 7 end

    C_Secrets = { ShouldAurasBeSecret = function() return restricted end }
    C_UnitAuras = { GetUnitAuras = function(unit, filter, maximum)
        assert(not restricted and unit == "target" and filter == "HARMFUL|PLAYER" and maximum == 32)
        auraReads = auraReads + 1
        return auras
    end }
    C_Spell = { GetSpellDescription = function() return description end }
    canaccesstable = Public
    GetLocale = function() return locale end
    GetTime = function() return 10 end
    UnitCanAttack = function() return attackable end
    UnitHealth = function() return health end
    UnitHealthMax = function() return maximum end
    wipe = function(value) for key in pairs(value) do value[key] = nil end end

    local ns = {
        Client = { isForever = true },
        InCombat = function(event) return event == "PLAYER_REGEN_DISABLED" or combat end,
        HostBridge = { TargetHealthAnchor = function() return bar end },
        Safety = { CanAnchor = Public },
    }
    local suite = {
        Public = Public,
        CreateFrame = CreateShade,
        PublicText = function(value) return Public(value) and type(value) == "string" and value or nil end,
        Finite = function(value) return Public(value) and type(value) == "number" and math.abs(value) < math.huge end,
        Install = function(id, value)
            assert(id == "targetDotEstimate")
            module = value
        end,
    }
    file("MSUF_Suite_QualityOfLife", { NS = ns, Suite = suite })
    module.config = { opacity = 55 }
    module.context = { Event = function(_, event, callback, options, unit)
        assert(options.inCombat == true)
        if event:sub(1, 5) == "UNIT_" then assert(unit == "target") end
        handlers[event] = callback
    end }

    local function Fire(event)
        local handler = assert(handlers[event], "missing " .. event)
        handler(module, event, "target")
    end
    local function ApplyDoT() auras[1] = { spellId = 123, duration = 12, expirationTime = 16 } end
    module:Enable()
    assert(shade and not shade.visible, "idle preparation must leave the overlay hidden")
    enteringCombat = true
    Fire("PLAYER_REGEN_DISABLED")
    enteringCombat, combat = false, true
    ApplyDoT()
    Fire("UNIT_AURA")
    -- 600 damage are left: the bar shades 600 of the 800 health its fill shows, from the moving edge.
    local function Shades(left)
        return shade.visible and shade.low == 0 and rawequal(shade.high, left) and shade.value == 600
    end
    assert(Shades(800) and shade.edge == "RIGHT" and shade.axis == "HORIZONTAL" and not shade.lethal,
        "the first DoT after combat starts must show its overlay")
    assert(shade.level == 7 and shade.layer == "OVERLAY" and shade.sublevel == 1,
        "the overlay must stay between the health fill and the host's absorb bars and texts")

    health = 720
    Fire("UNIT_HEALTH")
    assert(Shades(720) and shade.colors == 1 and shade.shows == 1, "an unchanged tint or visibility was rewritten")
    module.config.opacity = 70
    Fire("UNIT_HEALTH")
    assert(shade.colors == 2 and shade.shows == 1, "a changed opacity must update the color once")

    -- Check a target whose current and maximum health are both restricted.
    health, maximum = secret, secret
    Fire("UNIT_HEALTH")
    assert(Shades(secret) and not shade.lethal, "the overlay must show on a target with secret health")
    health, maximum = 400, 1000
    Fire("UNIT_HEALTH")
    assert(Shades(400) and shade.lethal, "an estimate that kills must use the lethal color when health is readable")
    health = 0
    Fire("UNIT_HEALTH")
    assert(not shade.visible, "a dead target must hide the overlay")
    health = 800
    Fire("UNIT_HEALTH")
    assert(Shades(800) and not shade.lethal, "the overlay must resume with the health")
    restricted = true
    Fire("UNIT_AURA")
    assert(not shade.visible, "aura restrictions must hide the overlay")
    restricted = false
    Fire("UNIT_AURA")
    assert(shade.visible, "the overlay must resume when aura data are public")

    fill, reverse, axis = {}, true, "VERTICAL"
    Fire("UNIT_HEALTH")
    assert(not shade.visible and moves == 1, "changed fill must defer reanchoring in combat")
    auras[1], combat = nil, false
    Fire("PLAYER_REGEN_ENABLED")
    assert(not shade.visible and moves == 2 and shade.edge == "LEFT" and shade.axis == "VERTICAL", "rebind changed fill before the next DoT")
    ApplyDoT()
    enteringCombat = true
    Fire("UNIT_AURA")
    Fire("PLAYER_REGEN_DISABLED")
    enteringCombat, combat = false, true
    assert(Shades(800) and shade.edge == "LEFT",
        "combat entry must preserve the first DoT even when UNIT_AURA arrives first")

    combat, enteringCombat, fill = false, true, {}
    Fire("PLAYER_REGEN_DISABLED")
    assert(not shade.visible and moves == 2, "combat entry must defer anchoring even before the combat flag")
    module:Disable()
    assert(not shade.visible)

    -- Clients that report their aura restrictions: the module hears auras and health of an enemy only.
    -- The selected boss ends its speech in a running fight, then changes its flags with every stun.
    ns.Client.SupportsEvent = function() return true end
    module.context.RemoveEvent = function(_, event) handlers[event] = nil end
    local function Tell(event) if handlers[event] then Fire(event) end end
    handlers, auras[1], health, attackable = {}, nil, 800, false
    enteringCombat, combat = false, false
    module:Enable()
    combat = true
    Tell("PLAYER_REGEN_DISABLED")
    assert(not handlers.UNIT_AURA and not handlers.UNIT_HEALTH, "a unit that cannot be attacked is watched")
    attackable = true
    Tell("UNIT_FLAGS")
    ApplyDoT()
    Tell("UNIT_AURA")
    assert(Shades(800), "a target that can be attacked only now shows no estimate until it is selected again")
    local reads = auraReads
    Tell("UNIT_FLAGS")
    assert(auraReads == reads, "the flags of an enemy read its auras again")
    module:Disable()
    assert(not shade.visible)
end

Run("enUS", "Inflicts 1,200 Shadow damage over 12 sec.")
Run("deDE", "Verursacht 1.200 Schattenschaden im Verlauf von 12 Sek.")
print("Target DoT estimate combat entry and anchor lifecycle validated")
