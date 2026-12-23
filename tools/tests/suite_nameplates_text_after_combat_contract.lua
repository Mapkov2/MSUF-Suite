-- The extra texts of a nameplate after its pooled unit frame lost an enemy during a fight. While the Suite cannot give
-- the frame back yet, the old texts are hidden at once; the next unit must get its own texts again, on a plate that shows
-- only its name (friendly NPC with its title, neutral NPC with its quest) as well as on one with a health bar.
local root = assert(arg[1])
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local CLIENTS = { Retail = { isForever = false, requiresQuantityTag = true }, Forever = { isForever = true, requiresQuantityTag = true } }
local combat, units, plates, frames = false, {}, {}, {}
local function Nothing() end
local function Number(value) return type(value) == "number" end

local function Region(parent)
    local r = { parent = parent, shown = true, alpha = 1, level = 1, vertex = { 1, 1, 1, 1 }, color = { 1, 1, 1, 1 } }
    frames[#frames + 1] = r
    local function Write(self) assert(not (combat and self:IsProtected()), "a protected frame was changed in combat") end
    function r:IsForbidden() return false end
    function r:IsProtected() return self.protected == true or self.parent ~= nil and self.parent:IsProtected() end
    function r:CanBeAccessedInContext() return true end
    function r:GetAlpha() return self.alpha end
    function r:SetAlpha(value) self.alpha = value end
    function r:IsShown() return self.shown end
    function r:SetShown(value) Write(self) self.shown = value end
    function r:Show() self:SetShown(true) end
    function r:Hide() self:SetShown(false) end
    function r:SetText(value) self.text = value end
    function r:GetTextColor() return unpack(self.color) end
    function r:SetTextColor(red, green, blue) self.color = { red, green, blue, 1 } end
    function r:GetVertexColor() return unpack(self.vertex) end
    function r:SetVertexColor(red, green, blue) self.vertex = { red, green, blue, 1 } end
    function r:GetFrameLevel() return self.level end
    function r:SetFrameLevel(value) self.level = value end
    function r:ClearAllPoints() Write(self) end
    function r:SetPoint() Write(self) end
    function r:SetScript(_, callback) self.onEvent = callback end
    function r:RegisterEvent(event) self.event = event end
    function r:UnregisterEvent() self.event = nil end
    function r:GetStatusBarTexture() return self.fill end
    r.SetFontObject, r.SetFont, r.SetIsTarget, r.HookScript = Nothing, Nothing, Nothing, Nothing
    r.CreateFontString, r.CreateTexture = Region, Region
    return r
end

-- FrameAPINamePlateDocumentation: an addon may change the click area in combat only on the tick a unit is assigned.
local function BasePlate()
    local plate = Region()
    plate.points = {}
    function plate:CanChangeHitTestPoints() return not combat or self.assigning == true end
    function plate:GetHitTestPoints() return self.points end
    function plate:SetHitTestPoints(points) assert(self:CanChangeHitTestPoints()) self.points = points end
    function plate:ClearAllHitTestPoints() self:SetHitTestPoints({}) end
    return plate
end

local function UnitFrame()
    local uf = Region()
    uf.name, uf.RaidTargetFrame = Region(uf), Region(uf)
    uf.HealthBarsContainer, uf.CastBarsContainer = Region(uf), Region(uf)
    local health = Region(uf.HealthBarsContainer)
    health.fill, uf.HealthBarsContainer.healthBar, uf.CastBarsContainer.castBar = Region(health), health, Region(uf.CastBarsContainer)
    return uf
end

CreateFrame = function(_, _, parent) return Region(parent) end
canaccesstable = function() return true end
GetTime = function() return 0 end
IsInInstance = function() return false, "none" end
UnitExists = function(unit) return units[unit] ~= nil end
UnitName = function(unit) return units[unit].name end
UnitIsPlayer = function() return false end
UnitIsUnit = function() return false end
UnitIsDead, UnitIsTapDenied, UnitAffectingCombat = UnitIsPlayer, UnitIsPlayer, UnitIsPlayer
UnitReaction = function(unit) return units[unit].reaction end
UnitCanAttack = function(_, unit) return units[unit].reaction < 4 end
UnitClassification = function() return "normal" end
UnitCastingDuration, UnitChannelDuration = Nothing, Nothing
C_Spell, C_Secrets = {}, { ShouldUnitIdentityBeSecret = function() return false end }
C_NamePlate = { GetNamePlateForUnit = function(unit) return plates[unit] end }
Enum = { TooltipDataLineType = { None = 0, UnitName = 2, QuestObjective = 8, QuestTitle = 17, QuestPlayer = 18 } }
C_TooltipInfo = { GetUnit = function(unit)
    local lines = { { type = 2, leftText = units[unit].name }, { type = 0, leftText = units[unit].title } }
    if units[unit].quest then
        lines[3], lines[4] = { type = 17, leftText = "Quest" }, { type = 8, leftText = units[unit].quest }
    end
    return { lines = lines }
end }
NamePlateUnitFrameMixin = { UpdateHitTestArea = Nothing, UpdateShowOnlyName = Nothing }
hooksecurefunc = function(object, method, callback)
    if type(object) ~= "table" then return end
    local original = object[method]
    object[method] = function(...) original(...) callback(...) end
end

local function Load(client, settings)
    local module = { active = true, activeUnits = {}, pendingPlates = {}, facts = {}, visuals = {}, castbarStyle = {},
        context = { Event = Nothing, RemoveEvent = Nothing, Cancel = Nothing, After = Nothing,
            Coalesce = function() return { Request = Nothing, Cancel = Nothing } end } }
    local NS = { Client = CLIENTS[client], IsSecret = function() return false end, Public = function() return true end,
        Finite = Number, Text = function(text) return text end, RGB = function() return 1, 1, 1 end,
        IsCombatLocked = function() return combat end, InCombat = function() return combat end,
        Safety = { IsForbidden = function(frame) return frame:IsForbidden() end }, Dispatch = function(fn, ...) return fn(...) end }
    Support.NameplateKinds(root, NS)
    module.config = Support.NameplateConfig(NS, settings)
    local opacity = { SetOpacity = Nothing }
    local P = { NS = NS, UnitKinds = {}, Mode = { SHOW = 2, HIDE = 3, NPC_NAMES_ONLY = 4, GROUP_NAMES_ONLY = 3 },
        Suite = { Public = NS.Public, Finite = Number, RGB = NS.RGB, SetFont = Nothing, GlobalFontPath = Nothing,
            CreateFrame = function() return Region() end, NameplateUnits = {} },
        NameText = { CustomNameColor = Nothing, ColorOwnerChanged = Nothing }, HookPlates = Nothing,
        Layout = { InvalidateName = Nothing, Observe = Nothing, Reapply = Nothing, Restore = Nothing },
        Mouseover = opacity, AuraColors = opacity, EasyFeatures = opacity, Threat = opacity, Selection = {},
        Power = { SetExtraTextEvents = Nothing, EnemyBar = Nothing }, Text = { styles = {} }, Geometry = { Point = Nothing },
        Roles = { Quest = function(unit) return units[unit].quest ~= nil end, TakeTooltip = Nothing, Classify = function() return "Caster" end,
            QuestObjectiveIncomplete = function() return true end } }
    for _, file in ipairs({ "Modes", "FriendlyNames", "ExtensionLayout", "ExtensionText", "ExtensionEffects", "Extensions" }) do
        assert(loadfile(root .. "/MSUF_Suite_Nameplates/" .. file .. ".lua"))("MSUF_Suite_Nameplates", P)
    end
    P.FriendlyNames.Bind(module)
    P.FriendlyNames.ConfigureNameOnly()
    P.Extensions.Configure(module)
    return P, module
end

-- What Skin.lua does with these owners when a unit gets a plate and loses it. Blizzard's driver hands the unit frame
-- released last to the next unit of any type and has taken it off its base plate when the Suite hears of the removal.
local function World(client, settings)
    combat, units, plates, frames = false, {}, {}, {}
    local P, module = Load(client, settings)
    local uf = UnitFrame()
    local world = { frame = uf }
    function world.Add(token, unit)
        local plate = plates[token] or BasePlate()
        units[token], plates[token], plate.UnitFrame, uf.unit, module.activeUnits[token], plate.assigning = unit, plate, uf, token, uf, true
        uf.isFriend = unit.reaction > 4
        local kind = P.NS.NameplateExtensions.UnitKind(uf, token)
        P.UnitKinds[uf] = kind
        P.FriendlyNames.ApplyNameOnly(uf, token, nil, nil, kind)
        P.Extensions.Apply(uf, uf.HealthBarsContainer.healthBar, uf.CastBarsContainer.castBar, uf.isFriend and "friendly" or "enemy", token, true)
        plate.assigning = false
    end
    function world.Remove(token)
        plates[token].UnitFrame, uf.unit, units[token], module.activeUnits[token], P.UnitKinds[uf] = nil, nil, nil, nil, nil
        P.FriendlyNames.RestoreNameOnly(uf)
        P.Extensions.Restore(uf, true)
    end
    function world.EndCombat()
        combat, uf.protected = false, nil
        for i = 1, #frames do if frames[i].event == "PLAYER_REGEN_ENABLED" then frames[i].onEvent(frames[i], frames[i].event) end end
        P.Extensions.OnCombatEnded()
    end
    -- The texts the player sees on the frame, each with its opacity when it is not full.
    function world.Texts()
        local seen = {}
        for i = 1, #frames do
            local region = frames[i]
            if region.parent == uf and region.text and region.shown and region.alpha > 0 then
                seen[#seen + 1] = region.text .. (region.alpha < 1 and (" %.2f"):format(region.alpha) or "")
            end
        end
        table.sort(seen)
        return table.concat(seen, ", ")
    end
    return world
end

local failures = {}
local function Expect(got, wanted, what)
    if got ~= wanted then failures[#failures + 1] = ("%s: shows %q, not %q"):format(what, got, wanted) end
end

local innkeeper, baker = { name = "Anja", reaction = 5, title = "Innkeeper" }, { name = "Bert", reaction = 5, title = "Baker" }
local wolf = { name = "Wolf", reaction = 2, title = "Pack leader" }
local prisoner = { name = "Cora", reaction = 4, title = "Prisoner", quest = "2/8 prisoners freed" }
-- "Name only" is the shipped display of friendly NPCs. The focus reminder is a text only a health bar plate may show.
local BASE = { enemy = true, friendly = true, look = 3, friendlyNPCs = 5, friendlyNpcExtraTextTitle = true, enemyExtraTextTitle = true,
    focusReminderEnabled = true, neutralPlateNameOnly = true, neutralNameOnlyMode = 2 }
local function Settings(extra)
    local settings = {}
    for key, value in pairs(BASE) do settings[key] = value end
    for key, value in pairs(extra) do settings[key] = value end
    return settings
end
-- Why a frame that leaves in combat cannot be given back before the fight ends.
local HOLDS = {
    { "nothing held back", {} },
    { "custom click area", { enemyClickboxEnabled = true } },
    { "protected frame", {}, protected = true },
}

local function Fight(world, hold)
    combat, world.frame.protected = true, hold.protected
    world.Remove("nameplate2")
end

for _, client in ipairs({ "Retail", "Forever" }) do
    for _, hold in ipairs(HOLDS) do
        local tag = client .. ", " .. hold[1] .. ", "
        local world = World(client, Settings(hold[2]))
        world.Add("nameplate1", innkeeper)
        assert(world.Texts() == "Innkeeper", tag .. "the friendly NPC never showed its title: " .. world.Texts())
        world.Remove("nameplate1")
        world.Add("nameplate2", wolf)
        assert(world.Texts() == "Pack leader, Set a hostile focus", tag .. "the enemy never showed its texts: " .. world.Texts())
        Fight(world, hold)
        Expect(world.Texts(), "", tag .. "released in the fight")
        world.EndCombat()
        for i, unit in ipairs({ innkeeper, baker }) do
            world.Add("nameplate1", unit)
            Expect(world.Texts(), unit.title, tag .. "friendly NPC " .. i .. " after the fight")
            world.Remove("nameplate1")
        end
        world.Add("nameplate1", prisoner)
        assert(world.Texts() == "2/8 prisoners freed", tag .. "the neutral NPC never showed its quest: " .. world.Texts())
        world.Remove("nameplate1")
        world.Add("nameplate2", wolf)
        Fight(world, hold)
        world.EndCombat()
        world.Add("nameplate1", prisoner)
        Expect(world.Texts(), "2/8 prisoners freed", tag .. "neutral NPC after the fight")

        -- The opacity of a plate type covers its texts, before and after the fight.
        local fade = Settings(hold[2])
        fade.friendlyNpcFadeHealth, fade.enemyFadeHealth = 50, 40
        world = World(client, fade)
        local faded = "Pack leader 0.40, Set a hostile focus"
        for round = 1, 2 do
            world.Add("nameplate1", innkeeper)
            Expect(world.Texts(), "Innkeeper 0.50", tag .. "faded friendly NPC, round " .. round)
            world.Remove("nameplate1")
            world.Add("nameplate2", wolf)
            Expect(world.Texts(), faded, tag .. "faded enemy, round " .. round)
            Fight(world, hold)
            world.EndCombat()
        end
        world.Add("nameplate2", wolf)
        Expect(world.Texts(), faded, tag .. "faded enemy straight after the fight")
    end

    -- The next unit can take the frame and the token while the fight goes on.
    local world = World(client, Settings({ enemyClickboxEnabled = true }))
    world.Add("nameplate1", innkeeper)
    world.Remove("nameplate1")
    world.Add("nameplate2", wolf)
    Fight(world, HOLDS[2])
    world.Add("nameplate2", baker)
    Expect(world.Texts(), "Baker", client .. ", friendly NPC during the fight")
end

assert(#failures == 0, "\n" .. table.concat(failures, "\n"))
print("Nameplate texts after combat: friendly titles, neutral quests and faded enemy texts return on both clients")
