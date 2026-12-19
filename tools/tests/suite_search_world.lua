-- One MSUF client with MSUF_Suite and MSUF_Suite_Options loaded, for search contracts.
-- local S = dofile(root .. "/tools/tests/suite_search_world.lua")(root, host, flavor, locale, allOn)
-- S = { P, Suite, M, api, world, env, Ready() -> the built index records }. allOn switches every
-- module and Quality of Life feature on (rows stay the same; inactive rows read "Off > ...").
-- host is an MSUF checkout with tools/tests/client_world.lua (7.0 or 8.0).
return function(root, host, flavor, locale, allOn)
    local function Read(path)
        local file = assert(io.open(path, "rb"), "cannot open " .. path)
        local text = file:read("*a"):gsub("\r\n", "\n")
        file:close()
        return text
    end
    local World = assert(loadfile(host .. "/tools/tests/client_world.lua"),
        "an MSUF checkout is required (" .. host .. ")")()
    local world = World.New(host, flavor, { locale = locale })
    -- Blizzard's constant (the stub client answers unknown names with a function); an Undo re-applies MSUF's frames.
    rawset(world.env, "MAX_BOSS_FRAMES", 5)
    world:Boot()
    local failure = world:FirstFailure()
    assert(failure == nil, "MSUF did not boot: " .. tostring(failure and failure.file) .. " " .. tostring(failure and failure.message))
    local env = world.env
    if flavor == "Forever" then
        -- Forever's CharacterFrame and PaperDollFrame query both functions.
        local specs = env.C_SpecializationInfo
        specs.GetSpecialization = function() return 1 end
        specs.GetSpecializationInfo = function() return 1482, "Fixture specialization" end
    end
    -- Native widget methods the client-world fixture omits.
    local methods = getmetatable(env.UIParent).__index
    methods.EnableKeyboard = methods.EnableKeyboard or function() end
    methods.SetPropagateKeyboardInput = methods.SetPropagateKeyboardInput or function() end
    methods.SetObeyStepOnDrag = methods.SetObeyStepOnDrag or function() end
    methods.SetThumbTexture = methods.SetThumbTexture or function(self) self.thumbTexture = self.thumbTexture or self:CreateTexture() end
    methods.GetThumbTexture = methods.GetThumbTexture or function(self) return self.thumbTexture end
    methods.SetScrollChild = methods.SetScrollChild or function(self, child) self.scrollChild = child end
    methods.GetScrollChild = methods.GetScrollChild or function(self) return self.scrollChild end
    methods.SetVerticalScroll = methods.SetVerticalScroll or function(self, offset) self.scrollOffset = offset end
    methods.GetVerticalScroll = methods.GetVerticalScroll or function(self) return self.scrollOffset or 0 end
    local M = world.core.MSUF2
    M.frame = { IsShown = function() return true end }
    env.InCombatLockdown = function() return false end
    env.UnitAffectingCombat = function() return false end
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
    local getCVar = env.C_CVar.GetCVar
    env.C_CVar.GetCVar = function(name) if name == "combinedBags" then return "1" end return getCVar(name) end
    local loaded = { MidnightSimpleUnitFrames = true, MidnightSimpleUnitFrames_Options = true }
    local support = dofile(root .. "/tools/tests/suite_test_support.lua")
    env.C_AddOns = {
        GetAddOnMetadata = function() return nil end,
        IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end,
        LoadAddOn = function(name)
            if support.LoadLocaleAddon(root, name, env) then loaded[name] = true return true end
            return false, "MISSING"
        end,
        GetNumAddOns = function() return 0 end,
    }
    local function LoadAddOn(addon, namespace)
        for line in Read(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc"):gmatch("[^\n]+") do
            line = line:match("^%s*(.-)%s*$")
            if line ~= "" and line:sub(1, 1) ~= "#" then
                local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, addon .. "/" .. line .. ": " .. tostring(message))
            end
        end
        loaded[addon] = true
    end
    LoadAddOn("MSUF_Suite", {})
    local Suite = env.MSUFSuite
    assert(Suite.Database.Initialize(nil), "Suite test profile did not initialize")
    if allOn then for _, id in ipairs(Suite.SuiteOrder) do Suite.Suite.Config(id).enabled = true end end
    local P = {}
    support.InstallEditorLoader(env.C_AddOns, LoadAddOn)
    LoadAddOn("MSUF_Suite_Options", P)
    if allOn then
        for _, feature in ipairs(P.QualityOfLifeSearchFeatures or {}) do Suite.Suite.Config(feature.id)[feature.switch] = true end
    end
    P.InvalidateSearch()
    local api = M.Search._CoreAPI
    local function Ready()
        api.GetSearchRecords()
        if api.WhenIndexReady then
            local ready = false
            assert(api.WhenIndexReady(function() ready = true end), "search readiness refused")
            for _ = 1, 3000 do
                if ready then break end
                world.widgets:RunTimers(1000)
            end
            assert(ready, "asynchronous search index did not complete")
        end
        return api.GetSearchRecords()
    end
    return { P = P, Suite = Suite, M = M, api = api, world = world, env = env, Ready = Ready }
end
