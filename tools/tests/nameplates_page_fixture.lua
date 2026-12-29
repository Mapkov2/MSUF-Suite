-- The real Nameplates page in MSUF 8.0's menu for the preview contracts: Open(flavor) selects it with Suite plates on
-- every plate type and returns the menu world, the options namespace and the mouse. Anchors resolve to places as in the client.
local root = ...
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local ID = "nameplates"

local RATIO = { LEFT = { 0, .5 }, RIGHT = { 1, .5 }, TOP = { .5, 1 }, BOTTOM = { .5, 0 }, CENTER = { .5, .5 },
    TOPLEFT = { 0, 1 }, TOPRIGHT = { 1, 1 }, BOTTOMLEFT = { 0, 0 }, BOTTOMRIGHT = { 1, 0 } }

-- The low and high edge of a region on one axis (1 = x, 2 = y), in screen pixels.
local function Edges(region, axis)
    local scale = region:GetEffectiveScale()
    local size = ((axis == 1 and region.width or axis == 2 and region.height) or 0) * scale
    local low, high, start
    for index = 1, region:GetNumPoints() do
        local point, relative, relativePoint, x, y = region:GetPoint(index)
        local a, b = Edges(relative or region:GetParent(), axis)
        local target = a + (b - a) * RATIO[relativePoint or point][axis] + ((axis == 1 and x or axis == 2 and y) or 0) * scale
        local ratio = RATIO[point][axis]
        if ratio == 0 then low = target elseif ratio == 1 then high = target end
        start = start or target - size * ratio
    end
    if low and high then return low, high end
    start = start or 0
    return start, start + size
end

local function InstallWidgets(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness", "SetTextHeight", "SetPointsOffset", "ClearTextureSlice",
        "AddMaskTexture", "RemoveMaskTexture", "SetVertexOffset", "SetGradient" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
    function methods:CreateMaskTexture() return self:CreateTexture() end
    function methods:GetUnboundedStringWidth() return self:GetStringWidth() end
    function methods:IsVisible()
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    function methods:GetCenter()
        local left, right = Edges(self, 1)
        local bottom, top = Edges(self, 2)
        local scale = self:GetEffectiveScale()
        return (left + right) / 2 / scale, (bottom + top) / 2 / scale
    end
end

return function(flavor)
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallWidgets })
    local env = mw.env
    local input = { x = 400, y = 300 }
    env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
    env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = function() return nil end
    env.IsControlKeyDown, env.IsAltKeyDown = function() return false end, function() return false end
    env.IsShiftKeyDown = function() return input.shift == true end
    env.GetCursorPosition = function() return input.x, input.y end
    env.IsMouseButtonDown = function() return input.pressed == true end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    env.AbbreviateLargeNumbers = function(value) return math.floor(value / 1000) .. "K" end
    env.C_AddOns = {
        GetAddOnMetadata = function() end,
        IsAddOnLoaded = function(name)
            local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil
            return loaded, loaded
        end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    env.C_CVar.GetCVar = function() return "1" end
    env.C_GameRules = { IsGameRuleActive = function() return false end }
    local function Load(addon, namespace)
        local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
        local source = file:read("*a")
        file:close()
        for line in source:gmatch("[^\r\n]+") do
            if line:sub(1, 1) ~= "#" then
                local ok, message = mw.world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, tostring(message))
            end
        end
    end
    Load("MSUF_Suite", {})
    local P = {}
    assert(env.MSUFSuite.Database.Initialize(nil))
    env.MSUFSuite.Suite.Config(ID).enabled = true
    dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    -- Suite plates with a health bar for every plate type.
    assert(P.SetMany(ID, { enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4, enemy = true, friendly = true,
        friendlyNamesOnly = 4, friendlyNPCs = 2 }))
    P.PreviewSnap.SetEnabled(false) -- a snap would round the way to another part's edge
    assert(mw.M.SelectPage("suite_nameplates"))
    mw:RunTimers(1000)
    return mw, P, input
end
