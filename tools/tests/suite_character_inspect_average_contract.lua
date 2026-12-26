-- WoW Forever answers no item level for an inspected player, so the Inspect window averages the worn items itself. Shirt and
-- tabard have an item level but no part in the client's own averages. Real item reader, real gear model, real inspect request.
local root = assert(arg[1], "Suite root required")
local SHIRT, TABARD, RETAIL_AVERAGE = 4, 19, 61.5
local SLOTS = {
    HeadSlot = 1, NeckSlot = 2, ShoulderSlot = 3, ShirtSlot = SHIRT, ChestSlot = 5, WaistSlot = 6, LegsSlot = 7, FeetSlot = 8, WristSlot = 9,
    HandsSlot = 10, Finger0Slot = 11, Finger1Slot = 12, Trinket0Slot = 13, Trinket1Slot = 14, BackSlot = 15, MainHandSlot = 16,
    SecondaryHandSlot = 17, RangedSlot = 18, TabardSlot = TABARD,
}
local function Noop() end

local function Open(forever)
    local W = { levels = {} }
    local env = setmetatable({ MSUF_NS = { Client = { Flavor = "Mainline", IsForever = forever } } }, { __index = _G })
    env._G, env.wipe = env, function(values) for key in pairs(values) do values[key] = nil end end
    env.issecretvalue = function() return false end
    env.InCombatLockdown, env.UnitAffectingCombat = env.issecretvalue, env.issecretvalue
    env.UnitGUID = function(unit) return unit == "target" and "Player-1-00000002" or "Player-1-00000001" end
    env.UnitLevel = function() return 60 end
    env.UnitName = function() return "Mira" end
    env.Enum = { TooltipDataLineType = { ItemEnchantmentPermanent = 1, GemSocket = 2 }, GameRule = { CharacterPanelDisabled = 1 } }
    env.C_GameRules = { IsGameRuleActive = env.issecretvalue }
    env.C_TooltipInfo = { GetInventoryItem = function() return { lines = {} } end }
    env.C_PaperDollInfo = {
        GetInventorySlotInfo = function(token) return SLOTS[token], 136000 + SLOTS[token], false end,
        GetInspectItemLevel = function() assert(not forever, "Retail's inspect average reached Forever") return RETAIL_AVERAGE end,
    }
    env.GetInventoryItemLink = function(_, slot)
        return W.levels[slot] and ("|cffffffff|Hitem:%d::::::::60:::::|h[Item %d]|h|r"):format(2000 + slot, slot) or nil
    end
    env.GetInventoryItemTexture = function(_, slot) return W.levels[slot] and 133000 + slot or nil end
    env.GetInventoryItemID = function(_, slot) return W.levels[slot] and 2000 + slot or nil end
    local function Slot(link) return tonumber(link:match("item:(%d+)")) - 2000 end
    env.C_Item = {
        GetItemInfo = function(link) return "Item " .. Slot(link), link, 1, 0, 0, "Armor", "Cloth", 1, "INVTYPE_HEAD", 133000, 0, 4, 1, 1, 0 end,
        GetDetailedItemLevelInfo = function(link) return W.levels[Slot(link)] end,
        GetItemNumSockets = function() return 0 end, GetItemUpgradeInfo = Noop, GetItemStats = Noop, RequestLoadItemDataByID = Noop,
    }

    local host, NS, skin = {}, { GearActions = {}, Routing = {}, Travel = {} }, { L = {}, Theme = {} }
    env.MSUFSuite = host
    local function Load(path, addon, space) setfenv(assert(loadfile(root .. "/" .. path)), env)(addon, space) end
    Load("MSUF_Suite/Core/Platform.lua", "MSUF_Suite", host)
    local context = { Event = Noop, RemoveEvent = Noop, After = Noop, Cancel = Noop }
    host.Suite = { NewContext = function() return context end, GamepadUI = env.issecretvalue, ModuleState = Noop }
    host.AppearancePrimitives, host.Skin = { CombatGate = {} }, {}
    skin.Client, skin.Safety = host.Client, { Public = host.Public }
    skin.AdapterKit = {
        PublicValue = function(value) if host.Public(value) then return value end end,
        ReadValues = function(read, ...) return read(...) end,
    }
    Load("MSUF_Suite_Skin/Adapters/EquipmentInfo.lua", "MSUF_Suite_Skin", skin)
    for _, file in ipairs({ "Bootstrap", "Equipment", "PanelLifecycle" }) do
        Load("MSUF_Suite_CharacterPanel/" .. file .. ".lua", "MSUF_Suite_CharacterPanel", NS)
    end

    local reader = host.Skin.EquipmentReader
    env.InspectFrame = { IsShown = function() return true end }
    -- Each inspect starts a new request, as Blizzard's window does after it closed.
    function W.Inspect(levels)
        W.levels, env.InspectFrame.unit = levels, "target"
        W.module = { running = true, context = context, inspectJob = { Clear = Noop, Request = Noop }, reader = reader }
        NS.BindPanelLifecycle(W.module, "character", "inspect")
        NS.Inspect.Requested("target")
        local gear = NS.Inspect.Read(reader, "target", "Player-1-00000002")
        NS.Inspect.Cancel()
        -- The header reads the client's average first and this one without it.
        return gear, reader.AverageItemLevel("inspect", "target") or gear and gear.visibleAverage
    end
    return W
end

for _, forever in ipairs({ false, true }) do
    local W = Open(forever)
    local client = forever and "Forever: " or "Retail: "
    local function Gear(level, shirt, tabard)
        local levels = {}
        for token, slot in pairs(SLOTS) do
            if slot ~= SHIRT and slot ~= TABARD and (forever or token ~= "RangedSlot") then levels[slot] = level end
        end
        levels[SHIRT], levels[TABARD] = shirt, tabard
        return levels
    end
    local function Average(levels, expected, case)
        local gear, average = W.Inspect(levels)
        expected = forever and expected or RETAIL_AVERAGE
        assert(math.abs(average - expected) < 1e-9,
            ("%san inspected player %s has item level %.2f instead of %.2f"):format(client, case, average, expected))
        return gear
    end
    Average(Gear(60), 60, "without shirt and tabard")
    Average(Gear(60, 1), 60, "with a shirt")
    Average(Gear(60, nil, 1), 60, "with a tabard")
    local gear = Average(Gear(60, 1, 1), 60, "with shirt and tabard")

    -- Both keep their place, name and level in the window.
    for _, slot in ipairs({ SHIRT, TABARD }) do
        local row = gear.bySlot[slot]
        assert(row.level == 1 and row.name == "Item " .. slot and row.icon == 133000 + slot, client .. "a cosmetic slot lost its item")
    end

    -- Neither takes an enchantment or a gem: they leave nothing to verify, and the other slots still count.
    if not forever then
        local worn = W.Inspect(Gear(60)).unverified
        assert(worn > 0 and gear.unverified == worn, ("Retail: shirt and tabard are %d unverified items"):format(gear.unverified - worn))
        for _, slot in ipairs({ SHIRT, TABARD }) do
            assert(gear.bySlot[slot].audit.enchantLabel == nil, "Retail: a cosmetic slot shows an enchantment")
        end
        assert(gear.bySlot[1].audit.enchantLabel ~= nil, "Retail: the head slot lost its enchantment check")
    end

    -- Every other slot still counts, the weapons and the ranged slot included.
    for token, slot in pairs(SLOTS) do
        if slot ~= SHIRT and slot ~= TABARD then
            local levels = Gear(60, 1, 1)
            levels[slot] = 94
            Average(levels, 62, "with a better " .. token)
        end
    end

    -- A player in nothing but a shirt has no item level of his own, and the window still opens.
    local bare, average = W.Inspect({ [SHIRT] = 1 })
    assert(bare and not bare.missingLinks, client .. "a player in a shirt was not shown")
    assert(average == (not forever and RETAIL_AVERAGE or nil), client .. "a shirt alone counts as an item level")
end
print("Character inspect average: shirt and tabard stay out of the item level, and the client's own average keeps its place")
