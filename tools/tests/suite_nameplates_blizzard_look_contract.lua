-- The look "Blizzard" is the game's own plate whatever look came before it: neither its card nor the Look dropdown
-- of a plate type may leave a frame outline "Off" behind, which hides Blizzard's border and bar background.
local root = assert(arg[1], "repository root required"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local World = dofile(root .. "/tools/tests/suite_search_world.lua")
local ID, CANDIES, BLIZZARD, OFF = "nameplates", 1, 2, 4
local failures = {}

local function Region()
    return { alpha = 1, shown = true, CanBeAccessedInContext = function() return true end, SetVertexColor = function() end,
        IsShown = function(self) return self.shown end, Hide = function(self) self.shown = false end,
        Show = function(self) self.shown = true end,
        SetAlpha = function(self, alpha) self.alpha = alpha end, GetAlpha = function(self) return self.alpha end }
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local W = World(root, host, flavor, "enUS")
    local P, Suite, env = W.P, W.Suite, W.env
    local Kinds, Style = Suite.NameplateKinds, Suite.NameplateStyle
    env.NamePlateHealthBarMixin = { UpdateSelectionBorder = function() end }
    local private = { NS = Suite, Suite = Suite.Suite, Roles = {}, Mouseover = { IsHovered = function() return false end },
        Textures = { HasHealthBackground = function() return false end } }
    for _, file in ipairs({ "Modes", "Selection" }) do
        assert(W.world:LoadFile(root .. "/MSUF_Suite_Nameplates/" .. file .. ".lua", "MSUF_Suite_Nameplates", private))
    end
    local Selection = private.Selection
    -- What the runtime (Skin.lua Refresh, Paint) leaves of the Blizzard parts of one plate type.
    local function Native(scope)
        Kinds.Resolve(Suite.Suite.Config(ID))
        local settings = {}
        for _, kind in ipairs(Kinds.List) do
            local view = Kinds.Views[kind]
            settings[kind] = Style.BarSettings(view, not view.barsOverride and Style.SharedBars())
        end
        Selection.Configure(settings)
        local health = { selectedBorder = Region(), bgTexture = Region(), deselectedOverlay = Region(),
            UpdateSelectionBorder = env.NamePlateHealthBarMixin.UpdateSelectionBorder }
        if Selection.inUse then Selection.Apply(health, Kinds.Skinned[scope] == true, {}, scope, nil, 0, "000000") end
        local native = health.selectedBorder.alpha == 1 and health.bgTexture.alpha == 1 and health.bgTexture:IsShown()
        Selection.RestoreAll()
        return native
    end
    local function Card(choice) assert(P.SetMany(ID, P.NameplatesLooks.Values(choice), "look")) end
    local function Check(message)
        for _, scope in ipairs(Kinds.List) do
            if not Native(scope) then
                failures[#failures + 1] = ("%s, %s: %s plates lost Blizzard's border and background"):format(flavor, message, scope)
            end
        end
    end
    assert(P.SetMany(ID, { friendlyNamesOnly = 4, friendlyNPCs = 2 }))
    Card(BLIZZARD)
    Check("Blizzard card")
    Card(CANDIES)
    assert(P.Set(ID, "enemyCastOutlineSize", 2))
    Card(BLIZZARD)
    assert(not Style.SharedCastbar(Kinds.Views.enemy.look, Kinds.Views.enemy), "Off overrode the Blizzard castbar")
    Check("Blizzard card after Candies")
    Card(CANDIES)
    for _, scope in ipairs(Kinds.List) do assert(P.Set(ID, Kinds.Key(scope, "look"), BLIZZARD)) end
    Check("Look dropdowns after Candies")
    -- An outline turned off afterwards is the player's own choice.
    assert(P.Set(ID, "friendlyOutlineMode", OFF))
    if Native("friendly") then failures[#failures + 1] = flavor .. ": Off no longer hides the frame outline" end
end

if #failures > 0 then error("Blizzard nameplate look:\n" .. table.concat(failures, "\n"), 0) end
print("The Blizzard nameplate look keeps the game's border and background after every other look")
