-- Reminders beside the cursor while the whole UI is hidden: Alt+Z (binding TOGGLEUI), a cinematic or a movie hides
-- UIParent. The client then runs OnHide on every visible frame below it and OnShow when it returns, while the
-- frames' own shown flags stay set. OnUpdate runs on visible frames only.
local root = assert(arg[1], "suite root required")
local Support = assert(loadfile(root .. "/tools/tests/suite_test_support.lua"))()

------------------------------------------------------------------ client model
local frames, Widget = {}, {}
local Meta = { __index = function(_, key)
    return Widget[key] or type(key) == "string" and key:find("^[SCEHRU]%l+%u") and function() end or nil
end }
local function New(_, _, parent)
    local frame = setmetatable({ parent = parent, shown = true, scripts = {}, points = {} }, Meta)
    frames[#frames + 1] = frame
    return frame
end
CreateFrame = New
function Widget:IsShown() return self.shown end
function Widget:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
function Widget:SetShown(shown)
    if self.shown == shown then return end
    local seen = {}
    for i, frame in ipairs(frames) do seen[i] = frame:IsVisible() end
    self.shown = shown
    for i = 1, #seen do
        local frame = frames[i]
        local visible = frame:IsVisible()
        local script = frame.scripts[visible and "OnShow" or "OnHide"]
        if visible ~= seen[i] and script then script(frame) end
    end
end
function Widget:Show() self:SetShown(true) end
function Widget:Hide() self:SetShown(false) end
function Widget:SetScript(event, handler) self.scripts[event] = handler end
function Widget:GetScript(event) return self.scripts[event] end
function Widget:CreateTexture() return New(nil, nil, self) end
function Widget:CreateFontString() return New(nil, nil, self) end
function Widget:CreateAnimationGroup() return New(nil, nil, self) end
function Widget:CreateAnimation() return New(nil, nil, self) end
function Widget:Play() end
function Widget:Stop() end
function Widget:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Widget:ClearAllPoints() self.points = {} end
function Widget:GetEffectiveScale() return 1 end
function Widget:GetFrameLevel() return 1 end
local function Frames(times)
    for _ = 1, times do
        for i = 1, #frames do
            local frame = frames[i]
            if frame.scripts.OnUpdate and frame:IsVisible() then frame.scripts.OnUpdate(frame, .02) end
        end
    end
end

local cursor, reads, fight = { x = 500, y = 300 }, 0, false
local function No() return false end
local function Yes() return true end
local function Zero() return 0 end
local function Nothing() end
GetCursorPosition = function()
    reads = reads + 1
    return cursor.x, cursor.y
end
-- "[combat] hide; show": the client's state driver hides the host for a fight (Fight below).
RegisterStateDriver, UnregisterStateDriver = Nothing, Nothing
GameFontNormal = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end }
GameFontNormalLarge = GameFontNormal
Enum = { SpellBookSpellBank = { Player = 0, Pet = 1 }, PowerType = { Mana = 0 }, ItemClass = { Consumable = 0 },
    ItemConsumableSubclass = { Fooddrink = 5 } }
Constants = { InventoryConstants = { NumBagSlots = 4 } }
DifficultyUtil = { ID = { DungeonTimewalker = 24, RaidTimewalker = 33 } }
C_SpellBook = { IsSpellKnown = No, IsSpellInSpellBook = No }
C_Spell = { GetSpellName = function(id) return "Spell " .. id end, GetSpellTexture = function(id) return id end }
C_SpecializationInfo = { GetSpecialization = function() return 1 end, GetSpecializationInfo = function() return 258 end }
C_Container = { GetContainerNumSlots = Zero, GetContainerItemID = Nothing }
C_Item = { GetItemCount = Zero, GetItemIconByID = function(id) return id end }
C_PaperDollInfo = { GetTemporaryEnchantmentInfo = Nothing }
C_Secrets = { ShouldAurasBeSecret = No }
-- The player carries no buff at all, so the configured one is missing.
C_UnitAuras = { GetPlayerAuraBySpellID = Nothing, GetAuraDataBySpellName = Nothing, GetAuraDataByIndex = Nothing,
    GetUnitAuras = function() return {} end }
C_Timer = { After = Nothing }
GetTime = function() return 100 end
UnitClass = function() return "Priest", "PRIEST" end
UnitIsUnit = function(unit, other) return unit == other end
UnitExists = function(unit) return unit == "player" end
UnitIsConnected, UnitIsVisible = Yes, Yes
UnitOnTaxi, UnitIsDeadOrGhost, UnitInVehicle, IsMounted, IsResting, IsInRaid = No, No, No, No, No, No
UnitGroupRolesAssigned = function() return "DAMAGER" end
UnitPower, UnitPowerMax, GetNumSubgroupMembers = function() return 100 end, function() return 100 end, Zero
GetInventoryItemID, GetDifficultyInfo = Nothing, Nothing
GetInstanceInfo = function() return "World", "none" end

------------------------------------------------------------------ the module
local function World(flavor)
    frames, fight = {}, false
    UIParent, GameTooltip = New(), New()
    function GameTooltip:IsOwned(owner) return self.owner == owner end
    local W, module, events = {}, nil, {}
    function W.Check(value, message) assert(value, flavor .. ": " .. message) end
    local S = { PixelUnit = function() return 1 end, Public = Yes, Text = function(text) return text end,
        Install = function(_, installed) module = installed end, CreateFrame = New,
        CreateTexture = function(parent) return New(nil, nil, parent) end,
        CreateFontString = function(parent) return New(nil, nil, parent) end,
        RGB = function() return 1, 1, 1 end, SetFont = Nothing, ResolveFont = function(value) return value end,
        Finite = function(value) return type(value) == "number" end,
        PublicText = function(value) return type(value) == "string" and value ~= "" and value or nil end,
        RegisterOwnedMover = Nothing, editMode = false }
    Support.IconSampling(root, S)
    local config, catalog = Support.CatalogDefaults(root, "buffReminders")
    local NS = { Safety = Support.LoadPlatform(root).Safety, IsCombatLocked = function() return fight end, InCombat = function() return fight end,
        Client = { isForever = flavor == "Forever", modernEquipment = flavor ~= "Forever", SupportsEvent = Yes },
        AnchorPoints = catalog.AnchorPoints, BuffReminderClassReminders = catalog.BuffReminderClassReminders,
        BuffReminderDemons = catalog.BuffReminderDemons, Dispatch = function(callback, ...) return callback(...) end }
    catalog.Defaults = {}
    catalog.FinalizeCatalog()
    NS.Defaults, NS.IconShapeIds = catalog.Defaults, catalog.IconShapeIds
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeRuntime.lua"))("MSUF_Suite", NS)
    Support.SquareShape(root, NS)
    Support.Load(root, "MSUF_Suite_BuffReminders", { NS = NS, Suite = S }, nil, { ["Bootstrap.lua"] = true })
    module.context = Support.ModuleTimers(root, S, NS)("buffReminders", module, {
        Event = function(_, event, handler) events[event] = handler end,
        RemoveEvent = function(_, event) events[event] = nil end,
    })
    module.config = {}
    for key, value in pairs(config) do module.config[key] = value end
    module.config.followCursor, module.config.spellIDs = true, "777" -- "Additional self-buff spell IDs"
    module.config.point, module.config.x, module.config.y = 1, 11, 22
    module.active = true
    module:Enable()
    W.module, W.host = module, module.view.host
    function W.Fire(event, ...) if events[event] then events[event](module, event, ...) end end
    function W.HideUI() UIParent:Hide() end
    function W.ShowUI() UIParent:Show() end
    -- PLAYER_REGEN_DISABLED comes before the lockdown and the state driver's Hide.
    function W.StartFight()
        W.Fire("PLAYER_REGEN_DISABLED")
        fight = true
        W.host:Hide()
    end
    function W.At()
        local point = W.host.points[1]
        return point[4], point[5]
    end
    function W.Follows(x, y)
        cursor.x, cursor.y = x, y
        Frames(1)
        local atX, atY = W.At()
        return atX == x + module.config.cursorOffsetX and atY == y + module.config.cursorOffsetY
    end
    function W.Reads(times)
        local before = reads
        Frames(times)
        return reads - before
    end
    W.Check(module.view.shown > 0 and W.host:IsVisible() and W.Follows(500, 300) and W.Follows(700, 300),
        "fixture: the reminder does not follow the cursor")
    return W
end

------------------------------------------------------------------ cases
local cases = {}
local function Case(run) cases[#cases + 1] = run end

Case(function(W)
    for i = 1, 3 do
        W.HideUI()
        W.Check(W.Reads(20) == 0, "the cursor is read while nothing is on screen")
        W.ShowUI()
        W.Check(W.Follows(800 + i, 400), "the reminder stays where the cursor was when the UI went away")
    end
    local count = #frames
    W.HideUI()
    W.ShowUI()
    W.Check(#frames == count, "a hidden UI builds new frames")
end)

-- An aura change under the hidden UI repaints the reminders, but nobody sees them.
Case(function(W)
    W.HideUI()
    W.Fire("UNIT_AURA", "player", { addedAuras = { { spellId = 8, icon = 8, auraInstanceID = 80 } } })
    W.Check(W.Reads(20) == 0, "an aura change under a hidden UI starts the cursor reader")
    W.ShowUI()
    W.Check(W.Follows(900, 410), "the reminder does not follow after an aura change under a hidden UI")
end)

-- A fight hides the reminders. The state driver may show them again before the module hears of the end.
Case(function(W)
    for _, driverFirst in ipairs({ true, false }) do
        W.StartFight()
        W.Check(W.Reads(20) == 0, "the cursor is read in a fight")
        local x, y = W.At()
        fight = false
        if driverFirst then
            W.host:Show()
            local nowX, nowY = W.At()
            W.Check(nowX == x and nowY == y, "the end of a fight throws the reminder back to its anchor for a moment")
        end
        W.Fire("PLAYER_REGEN_ENABLED")
        W.host:Show()
        W.Check(W.Follows(driverFirst and 610 or 620, 420), "the reminder does not follow after a fight")
    end
end)

Case(function(W)
    W.HideUI()
    W.StartFight()
    fight = false
    W.Fire("PLAYER_REGEN_ENABLED")
    W.host:Show()
    W.Check(W.Reads(20) == 0, "a fight that ended under a hidden UI started the cursor reader")
    W.ShowUI()
    W.Check(W.Follows(630, 430), "the reminder does not follow after a fight under a hidden UI")
    W.HideUI()
    W.StartFight()
    W.ShowUI()
    W.Check(W.Reads(20) == 0, "the UI came back in a fight and the cursor is read")
end)

-- The option or the module goes off under the hidden UI.
Case(function(W)
    W.HideUI()
    W.module.config.followCursor = false
    W.module:Refresh()
    W.ShowUI()
    local x, y = W.At()
    W.Check(W.Reads(20) == 0 and x == 11 and y == 22, "the option went off under a hidden UI and the reminder is not at its anchor")
    W.module.config.followCursor = true
    W.module:Refresh()
    W.Check(W.Follows(640, 440), "fixture: the option is on again")
    W.HideUI()
    W.module.active = false
    W.module:Disable()
    W.ShowUI()
    W.Check(W.Reads(20) == 0, "the module went off under a hidden UI and the cursor is read")
    W.HideUI()
    W.module.active = true
    W.module:Enable()
    W.Check(W.Reads(20) == 0, "the module went on under a hidden UI and reads the cursor for nobody")
    W.ShowUI()
    W.Check(W.Follows(650, 450), "the module went on under a hidden UI and the reminder does not follow")
end)

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    for _, run in ipairs(cases) do run(World(flavor)) end
end
print("suite_buff_reminders_hidden_ui_contract: " .. #cases .. " cases ok")
