-- The Bars and Castbar pages after the nameplate controls moved into the Nameplates editor, on a real core:
-- a core with the slanted preset hook (8.0) gets no Suite row on Bars and its "Apply slanted bars to all frames"
-- preset reaches nameplates through the hook; a core without it (7.0) keeps the Bars scope and its providers.
-- Both: the Castbar page has no Suite section and the editor holds the castbar texture rows.
local root = assert(arg[1]):gsub("\\", "/")
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local flavor = arg[2] or "Mainline"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function InstallLineMethods(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "deDE", clientScriptBindings = true, beforeCore = InstallLineMethods })
local env, M, world = mw.env, mw.M, mw.world
world.widgets.Methods.SetTextHeight = function(self, value) self.textHeight = value end
world.widgets.Methods.SetPointsOffset = function(self, x, y) self.pointsOffset = { x, y } end
world.widgets.Methods.ClearTextureSlice = function() end
world.widgets.Methods.CreateMaskTexture = function(self) return self:CreateTexture() end
world.widgets.Methods.AddMaskTexture = function(self, mask) self.testMask = mask end
world.widgets.Methods.RemoveMaskTexture = function(self) self.testMask = nil end
world.widgets.Methods.SetVertexOffset = function() end
world.widgets.Methods.SetGradient = function(self, axis) self.gradientAxis = axis end
world.widgets.Methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name) local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil return loaded, loaded end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
    GetNumAddOns = function() return 0 end,
}
local function Load(addon, namespace)
    local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local source = file:read("*a"); file:close()
    for line in source:gmatch("[^\r\n]+") do
        if line:sub(1, 1) ~= "#" then
            local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
            assert(ok, tostring(message))
        end
    end
end
env.C_CVar.GetCVar = function() return "1" end
env.C_GameRules = { IsGameRuleActive = function() return false end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.Config("nameplates").enabled = true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

local Textures = P.NameplateBarTextures
local keys = Textures.Expand({ "enemySlantedHealth" })
assert(#keys == 2, "the slanted setting should exist for the enemy and neutral plate types")
local function SetAll(value) for _, key in ipairs(keys) do P.Set("nameplates", key, value) end end
local function AllEqual(value)
    for _, key in ipairs(keys) do
        if P.Get("nameplates", key) ~= value then return false end
    end
    return true
end

-- Both cores: the Castbar page holds no Suite section, and the editor holds the 16 castbar texture rows.
if M.SelectPage("opt_castbar") and M.cache.opt_castbar then
    mw:RunTimers(1000)
    for section in pairs(M.cache.opt_castbar.sections) do
        assert(not tostring(section):find("^suite_nameplate"), "the Castbar page builds the Suite section " .. tostring(section))
    end
end
local castKeys = 0
for key in pairs(Textures.CastDefaults()) do
    castKeys = castKeys + 1
    assert(P.NameplatesRegistry.PartOf(key), "the editor has no row for the castbar texture key " .. key)
end
assert(castKeys == 16, "the castbar texture reset covers " .. castKeys .. " keys, not 16")

local button
local preset = M.ControlMeta("opt_bars", "global", "slanted.apply_preset").controlId
if M.RegisterSlantedPresetTarget then
    -- 8.0: the Suite uses the preset hook. Find the button in Frame Defaults, where the editor actually draws it.
    assert(Suite.HostBridge.HasSlantedPresetTarget(M), "the bridge missed the core's preset hook")
    assert(not (M.BarsSlantedProvider and M.BarsSlantedProvider()) and not (M.BarsRoundedProvider and M.BarsRoundedProvider()),
        "the Suite registered a Bars scope on a core with the preset hook")
    assert(M.Open("home"))
    mw:RunTimers(5000)
    local ui = assert(M.EditorPilot.Open("all frames", "Frame shape"))
    ui.body:SetSize(1250, 540)
    ui.inspectorPanel:SetSize(380, 470)
    ui:Layout()
    local setting
    for _, row in ipairs(ui.partByKey["Frame shape"].settings) do
        if row.control == preset then setting = row end
    end
    assert(setting, "Slanted preset missing from Frame shape")
    assert(ui:Reveal("all frames", "Frame shape", setting))
    mw:RunTimers(5000)
    button = ui.unitEditorWidgets[preset]
    for section in pairs(M.cache.opt_bars and M.cache.opt_bars.sections or {}) do
        assert(not tostring(section):find("^suite_nameplate"), "the Bars page builds the Suite section " .. tostring(section))
    end
else
    -- 7.0: no hook yet, so the Bars scope stays and the preset reaches nameplates through its Slanted provider.
    assert(M.RegisterBarsScope and M.BarsSlantedProvider and M.BarsRoundedProvider, "the core offers neither the hook nor the Bars scope")
    local slanted, rounded = assert(M.BarsSlantedProvider(), "the Bars scope has no Slanted provider"),
        assert(M.BarsRoundedProvider(), "the Bars scope has no Rounded provider")
    SetAll(false)
    assert(P.Set("nameplates", "enemyRoundedHealth", true))
    assert(not slanted.getEnabled())
    assert(slanted.setEnabled(true) and AllEqual(true) and slanted.getEnabled(), "the Slanted provider skipped a plate type")
    assert(not P.Get("nameplates", "enemyRoundedHealth"), "the provider left the enemy health bar rounded")
    SetAll(false)
    assert(not rounded.getEnabled())
    assert(rounded.setEnabled(true) and rounded.getEnabled(), "the Rounded provider did not switch every plate type")
    assert(rounded.setEnabled(false) and not rounded.getEnabled())
    assert(Suite.HostBridge.OpenExactMenuSetting(M, "opt_bars", "bars_slanted", "bars.slantedBarsEnabled"))
    mw:RunTimers(5000)
    button = assert(M.RuntimeControlCatalog.Get(preset)).widget
end

-- The preset must work with Rounded on, including a mixed profile and a plate with its own cut direction.
local bars = env.MSUF_DB.bars
bars.roundedFramesEnabled, bars.slantedBarsEnabled = true, false
bars.slantedBarDirection = "LEFT_UP"
assert(P.SetMany("nameplates", { enemyRoundedHealth = true, neutralRoundedHealth = true, friendlyRoundedHealth = true,
    enemySlantedHealth = false, neutralSlantedHealth = true, enemySlantedDirection = 1, neutralSlantedDirection = 3 }))
mw:RunTimers(5000)
assert(button and button:IsVisible() and button:IsEnabled(), "the Slanted preset button is not available")
button:Click("LeftButton")
mw:RunTimers(5000)
local function CheckApplied()
    assert(env.MSUF_DB.bars.slantedBarsEnabled and AllEqual(true), "Apply skipped a supported plate type")
    assert(not P.Get("nameplates", "enemyRoundedHealth") and not P.Get("nameplates", "neutralRoundedHealth"),
        "Apply left a slanted plate rounded")
    assert(P.Get("nameplates", "friendlyRoundedHealth"), "Slanted changed a friendly plate")
    Suite.NameplateKinds.Resolve(P.S.Config("nameplates"))
    local shape = Suite.NameplateStyle.NameplateShapeSettings
    local enemy, shared = shape(Suite.NameplateKinds.Views.enemy)
    local neutral, own = shape(Suite.NameplateKinds.Views.neutral)
    assert(enemy and shared == "LEFT_UP" and neutral and own == "RIGHT_UP", "Apply lost the shared or local cut")
end
CheckApplied()
assert(M.SelectPage("suite_nameplates"))
mw:RunTimers(1000)
local workspace = P.NameplatesWorkspace
assert(workspace.Open("enemy"))
mw:RunTimers(1000)
local sample = workspace.ui.preview.samplesByPrefix.enemy
assert(sample.progress.testMask and sample.progress.testMask:GetTexture():find("mask_left_up", 1, true),
    "the Nameplates preview did not pick up the global Apply button")
assert(M.Undo() and not env.MSUF_DB.bars.slantedBarsEnabled and env.MSUF_DB.bars.roundedFramesEnabled
    and not P.Get("nameplates", "enemySlantedHealth") and P.Get("nameplates", "neutralSlantedHealth")
    and P.Get("nameplates", "enemyRoundedHealth") and P.Get("nameplates", "neutralRoundedHealth"),
    "one undo did not restore the Core switch and both plate types")
assert(M.Redo())
CheckApplied()

print(("suite_nameplate_bars_hook_contract %s %s ok"):format(flavor, M.RegisterSlantedPresetTarget and "hook" or "scope"))
