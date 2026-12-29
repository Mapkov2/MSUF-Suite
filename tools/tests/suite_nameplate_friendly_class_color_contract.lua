-- Friendly players have their own class color setting (friendlyNameClassColor). On and Off win over MSUF's player
-- name color on the plate (owner 2026-12-29); Keep Blizzard setting leaves MSUF's. The other plate types follow MSUF
-- alone. Real MSUF 8.0 formatter, real NameplateText.lua, NameplatePortableText.lua and NameText.lua.
local root = assert(arg[1]):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local support = dofile(root .. "/tools/tests/suite_test_support.lua")
local ClientWorld = assert(loadfile(host .. "/tools/tests/client_world.lua"))()
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local KEEP, ON, OFF = 1, 2, 3
local MAGE, FONT, CUSTOM = { .25, .78, .92 }, { 1, 1, 1 }, { .2, .4, .6 }
-- MSUF's player name color -> the color drawn for Keep, On and Off
local MODES = { "DEFAULT", "CLASS", "CUSTOM" }
local CASES = { { FONT, MAGE, FONT }, { MAGE, MAGE, FONT }, { CUSTOM, MAGE, CUSTOM } }

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local world = ClientWorld.New(host, flavor)
    local env = world.env
    env.UnitExists = function(unit) return unit == "nameplate1" end
    env.UnitIsPlayer = function() return true end
    env.UnitIsTapDenied = function() return false end
    env.UnitClass = function() return "Mage", "MAGE", 8 end
    env.RAID_CLASS_COLORS = { MAGE = { r = .25, g = .78, b = .92 }, WARRIOR = { r = .78, g = .61, b = .43 } }
    env.CUSTOM_CLASS_COLORS = false
    env.C_ClassColor = { GetClassColor = function(class) return env.RAID_CLASS_COLORS[class] end }
    env.MAX_BOSS_FRAMES = 5
    world:Boot()
    local mw = MenuWorld.Open(host, flavor, { open = false, world = world })
    local general = mw.M.EnsureDB().general
    general.fontTextAlpha = .8
    general.nameColorR, general.nameColorG, general.nameColorB = unpack(CUSTOM)
    local provider = assert(mw.core.HostAPI.GetNameFormatter())
    assert(provider.Nameplates, "MSUF 8.0 has no nameplate text")

    local platform = support.LoadPlatform(root)
    local S = { Public = platform.Public, Finite = platform.Finite }
    local stored
    local NS = { Suite = S, Finite = S.Finite, Public = S.Public, RGB = platform.RGB, Client = platform.Client,
        IsSecret = function() return false end, IsCombatLocked = function() return false end,
        ResolveFont = function() end, GlobalFontPath = function() return "font" end,
        NameplateHostSettings = { Normalize = function(value) return value end },
        HostBridge = { NameFormatter = function() return provider end, HasNameplateFontSettings = function() return stored == nil end,
            ResolveNameplateTypography = function() end, CaptureNameplateSettings = function() end } }
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplatePortableText.lua"))("MSUF_Suite", NS)
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateText.lua"))("MSUF_Suite", NS)
    support.NameplateKinds(root, NS)

    local scope, native
    local private = { NS = NS, Suite = S, Mode = { LOOK_BLIZZARD = 2 }, Layout = { NameLimits = function() end },
        FriendlyNames = { OwnsColor = function() return false end }, PlateScope = function() return scope end }
    RAID_CLASS_COLORS, C_Secrets = env.RAID_CLASS_COLORS, { ShouldUnitIdentityBeSecret = function() return false end }
    UnitIsPlayer, UnitPlayerControlled, UnitClass = env.UnitIsPlayer, env.UnitIsPlayer, env.UnitClass
    hooksecurefunc = function(name, callback)
        assert(name == "CompactUnitFrame_UpdateName")
        native = callback
    end
    assert(loadfile(root .. "/MSUF_Suite_Nameplates/NameText.lua"))("MSUF_Suite_Nameplates", private)
    local Names = private.NameText
    local config = { friendly = true, friendlyLook = 4, friendlyNpcLook = 4 }
    local label = {}
    function label:GetText() return self.text end
    function label:SetText(text) self.text = text end
    function label:GetTextColor() return self.r, self.g, self.b, self.a end
    function label:SetTextColor(r, g, b, a) self.r, self.g, self.b, self.a = r, g, b, a or 1 end
    function label:IsShown() return true end
    function label:IsForbidden() return false end
    function label:IsProtected() return false end
    local uf = { name = label, IsForbidden = label.IsForbidden, IsProtected = label.IsProtected }
    Names.Bind({ active = true, config = config, pendingPlates = {}, activeUnits = { nameplate1 = uf } })

    -- One native name update. Blizzard paints the class color by the CVar CVars.lua sets from the same setting.
    local function Check(what, choice, plate, want)
        config.friendlyNameClassColor, scope = choice, plate
        Names.Begin(uf)
        Names.Configure(support.NameplateViews(NS, config))
        Names.Apply(uf, "friendly", "nameplate1", nil, scope)
        label:SetText("Alexandriana")
        label:SetTextColor(unpack(choice == ON and plate == "friendly" and MAGE or FONT))
        native(uf)
        what = ("%s: %s, class color choice %d, %s plate"):format(flavor, what, choice, plate)
        for index, channel in ipairs({ label.r, label.g, label.b }) do
            assert(math.abs(channel - want[index]) < .001, ("%s: the name is drawn %s/%s/%s"):format(what, label.r, label.g, label.b))
        end
        assert(label.a == .8, what .. ": the name lost MSUF's text opacity")
    end
    for index, mode in ipairs(MODES) do
        local want = CASES[index]
        general.nameColorMode, general.nameClassColor = mode, mode == "CLASS"
        for choice = KEEP, OFF do Check("MSUF name color " .. mode, choice, "friendly", want[choice]) end
        for choice = ON, OFF do Check("MSUF name color " .. mode, choice, "friendlyNpc", want[KEEP]) end
    end
    -- An MSUF without a nameplate text of its own: the profile's portable text takes the same choice.
    for index, mode in ipairs(MODES) do
        local want = CASES[index]
        stored = { fontOverride = true, fontTextAlpha = .8, nameColorMode = mode,
            nameColorR = CUSTOM[1], nameColorG = CUSTOM[2], nameColorB = CUSTOM[3] }
        NS.DB = { nameplateShared = { nameplates = stored } }
        for choice = KEEP, OFF do Check("portable name color " .. mode, choice, "friendly", want[choice]) end
        assert(stored.nameColorMode == mode and stored.nameClassColor == nil, "a paint rewrote the stored text")
    end
end
print("PASS friendly player names: the Suite's class color setting wins over MSUF's name color")
