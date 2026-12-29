-- Blizzard's Edit Mode settings dialog keeps its native size in the Suite skin. The dialog is a ResizeLayoutFrame
-- (Blizzard_SharedXML/LayoutFrame.lua): Layout measures every shown region and child without ignoreInLayout, and the
-- content starts 15 px below the dialog's top. The panel stays off that measurement on Retail and WoW Forever, also
-- after a change of depth, solid texture or outline, and still spans the dialog. The real Suite and Skin run from
-- their TOC in MSUF's client world.
local root = assert(arg[1], "Suite root required"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local checks = 0
local function Check(value, message) assert(value, message) checks = checks + 1 end
local function Nothing() end

local function InstallClient(env, methods)
    for _, name in ipairs({ "SetTextHeight", "SetPointsOffset", "AdjustPointsOffset", "SetGradient", "AddMaskTexture",
        "RemoveMaskTexture", "ClearTextureSlice", "SetTextureSliceMargins", "SetTextureSliceMode", "SetVertexOffset",
        "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetPushedTextOffset", "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        methods[name] = methods[name] or Nothing
    end
    methods.CreateMaskTexture = function(self) return self:CreateTexture() end
    env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
    rawset(env.PixelUtil, "GetNearestPixelSize", function(value) return value end)
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = Nothing }
    local function Loaded(name)
        local loaded = name:find("^Blizzard_") ~= nil or name:find("^MSUF") ~= nil or name:find("^Midnight") ~= nil
        return loaded, loaded
    end
    env.C_AddOns = { GetAddOnMetadata = Nothing, IsAddOnLoaded = Loaded, DoesAddOnExist = Loaded,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end }
    env.C_CVar.GetCVar = function() return "1" end
    env.C_GameRules = { IsGameRuleActive = function() return false end, GetGameRuleAsFloat = function() return 0 end }
    env.C_EventUtils = { IsEventValid = function() return true end }
    local globals = getmetatable(env)
    local fallback = globals.__index
    globals.__index = function(tbl, key)
        if type(key) == "string" and (key:find("Frame%d*$") or key:find("Panel$") or key:find("Menu$") or key:find("List$")
            or key:find("Dialog$") or key:find("Journal$") or key:find("Objectives$") or key == "DamageMeter") then return nil end
        return fallback(tbl, key)
    end
end

-- EditModeDialogs.xml: Title 15 px below the top, Border (useParentLevel, over the whole dialog) and CloseButton ignored.
local function BuildDialog(env)
    local dialog = env.CreateFrame("Frame", "EditModeSystemSettingsDialog", env.UIParent)
    env.EditModeSystemSettingsDialog = dialog
    dialog:SetSize(370, 330)
    dialog.Title = dialog:CreateFontString()
    dialog.Title:SetPoint("TOP", dialog, "TOP", 0, -15)
    local border, close = env.CreateFrame("Frame", nil, dialog), env.CreateFrame("Button", nil, dialog)
    border:SetAllPoints(dialog)
    border.Bg = border:CreateTexture()
    for _, key in ipairs({ "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
        "LeftEdge", "RightEdge" }) do border[key] = border:CreateTexture() end
    close:SetPoint("TOPRIGHT", dialog, "TOPRIGHT", 0, 0)
    border.ignoreInLayout, close.ignoreInLayout = true, true
    dialog.Border, dialog.CloseButton = border, close
    dialog.Settings = env.CreateFrame("Frame", nil, dialog)
    dialog.Settings:SetPoint("TOP", dialog.Title, "BOTTOM", 0, -12)
    dialog.UpdateDialog = Nothing
    return dialog
end

-- How far below the dialog's top the measured part of it starts: Layout adds its paddings to what lies under that.
local function MeasuredTop(dialog)
    local top
    local function Visit(...)
        for index = 1, select("#", ...) do
            local region = select(index, ...)
            for point = 1, region:IsShown() and not region.ignoreInLayout and region:GetNumPoints() or 0 do
                local at, relative, _, _, y = region:GetPoint(point)
                if relative == dialog and at:find("^TOP") then top = math.max(top or -math.huge, y or 0) end
            end
        end
    end
    Visit(dialog:GetRegions())
    Visit(dialog:GetChildren())
    return top
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, open = false })
    local env, world = mw.env, mw.world
    InstallClient(env, world.widgets.Methods)
    local manager = env.CreateFrame("Frame", "EditModeManagerFrame", env.UIParent)
    env.EditModeManagerFrame = manager
    manager:SetSize(400, 500)
    local dialog = BuildDialog(env)
    Check(MeasuredTop(dialog) == -15, "the native dialog is built wrong")
    for _, addon in ipairs({ "MSUF_Suite", "MSUF_Suite_Skin" }) do
        local namespace = {}
        for line in io.lines(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc") do
            line = line:gsub("\r", "")
            if line ~= "" and line:sub(1, 1) ~= "#" then
                assert(world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace))
            end
        end
        if addon == "MSUF_Suite" then
            assert(env.MSUFSuite.Database.Initialize(nil))
            env.MSUFSuiteSkinDB = {}
        end
    end
    assert(env.MSUFSuite.Skin.EnsureEngine(), "the skin engine did not load")
    local skin = env.MapkoSkin
    skin.DB.typography.enabled = false
    assert(skin.EditModeSkin.Apply(manager, "contract"))
    mw:RunTimers()

    local function Expect(step)
        Check(MeasuredTop(dialog) == -15, ("%s, %s: the skin makes the dialog %s px taller"):format(flavor, step,
            tostring(15 + MeasuredTop(dialog))))
        local panel = skin.Registry.GetSurface(dialog.Border)
        Check(panel and panel.visible ~= false and panel.fill:IsShown() and (panel.fill:GetAlpha() or 1) > 0
            and panel.spec.role == "popup" and select(2, panel.fill:GetPoint(1)) == dialog.Border,
            ("%s, %s: the dialog has no Suite panel"):format(flavor, step))
        Check((dialog.Border:GetAlpha() or 1) > 0 and dialog.Border.TopEdge:GetAlpha() == 0,
            ("%s, %s: Blizzard's border is still drawn"):format(flavor, step))
        local surface = skin.Registry.GetSurface(dialog)
        Check(surface and surface.visible ~= false and surface.spec.role == "popup",
            ("%s, %s: the dialog is no window for its menus and motion any more"):format(flavor, step))
    end
    Expect("skinned")
    assert(skin.Theme.SetAppearance("materialDepth", .9) ~= false)
    Expect("with depth")
    skin.DB.theme.solidSurfaces, skin.DB.theme.solidTexture = true, "Interface\\Buttons\\WHITE8X8"
    assert(skin.Theme.SetAppearance("materialDepth", .5) ~= false)
    skin.Registry.RefreshAll()
    Expect("with a surface texture")

    assert(skin.EditModeSkin.Disable(manager, "contract"))
    Check(MeasuredTop(dialog) == -15 and not skin.Registry.GetSurface(dialog.Border).fill:IsShown()
        and dialog.Border.TopEdge:GetAlpha() ~= 0, flavor .. ": the skin off did not give the dialog back")
end
print(("Edit Mode settings dialog: %d checks passed"):format(checks))
