-- Window categories (Skinning, "Window categories") and the skin profile.
-- A profile switch, an Undo or a Redo that turns a category off gives its
-- Blizzard windows back, like the category's own switch does: windows of the
-- generic catalog and of the adapters with parts of their own, open, closed
-- or never opened. Windows of the other categories keep the skin, and a
-- switch that turns nothing off releases nothing. The real Suite and Skin
-- run from their TOC in MSUF's client world, for Retail and WoW Forever.
local root = assert(arg[1], "Suite root required"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local checks, failures = 0, {}
local function Check(value, message)
    checks = checks + 1
    if not value then failures[#failures + 1] = message end
end
local function Nothing() end

------------------------------------------------------------------ the client
-- What the shared world leaves out of the widgets the skin paints with.
local function InstallWidgetMethods(methods)
    for _, name in ipairs({ "SetTextHeight", "SetPointsOffset", "AdjustPointsOffset", "SetGradient", "AddMaskTexture",
        "RemoveMaskTexture", "ClearTextureSlice", "SetTextureSliceMargins", "SetTextureSliceMode", "SetVertexOffset",
        "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetPushedTextOffset", "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        methods[name] = methods[name] or Nothing
    end
    methods.CreateMaskTexture = function(self) return self:CreateTexture() end
    methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
    methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
end

local function InstallClient(env, world)
    InstallWidgetMethods(world.widgets.Methods)
    rawset(env.PixelUtil, "GetNearestPixelSize", function(value) return value end)
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = Nothing }
    env.C_AddOns = {
        GetAddOnMetadata = Nothing,
        IsAddOnLoaded = function(name)
            local loaded = name:find("^Blizzard_") ~= nil or name:find("^MSUF") ~= nil or name:find("^Midnight") ~= nil
            return loaded, loaded
        end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil or name:find("^Blizzard_") ~= nil end,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    env.C_CVar.GetCVar = function() return "1" end
    env.C_GameRules = { IsGameRuleActive = function() return false end, GetGameRuleAsFloat = function() return 0 end }
    env.C_EventUtils = { IsEventValid = function() return true end }
    -- Blizzard windows this contract does not build are missing (nil).
    local globals = getmetatable(env)
    local fallback = globals.__index
    globals.__index = function(tbl, key)
        if type(key) == "string" and (key:find("Frame%d*$") or key:find("Panel$") or key:find("Menu$") or key:find("List$")
            or key:find("Journal$") or key:find("Objectives$") or key == "DamageMeter") then return nil end
        return fallback(tbl, key)
    end
end

------------------------------------------------------------------ Blizzard's windows
local EDGES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner", "TopEdge", "BottomEdge",
    "LeftEdge", "RightEdge" }
local MATERIAL = { "MaterialTopLeft", "MaterialTopRight", "MaterialBotLeft", "MaterialBotRight" }

local function Textures(parent, layer, keys)
    for _, key in ipairs(keys) do parent[key] = parent:CreateTexture(nil, layer) end
end

local function NewWindow(env, name)
    local frame = env.CreateFrame("Frame", name, env.UIParent)
    env[name] = frame
    frame:SetSize(336, 444)
    return frame
end

local function PortraitWindow(env, name)
    local frame = NewWindow(env, name)
    Textures(frame, "BACKGROUND", { "Bg", "TopTileStreaks" })
    frame.NineSlice = env.CreateFrame("Frame", nil, frame)
    Textures(frame.NineSlice, "BORDER", EDGES)
    local close = env.CreateFrame("Button", nil, frame)
    for _, state in ipairs({ "Normal", "Pushed", "Disabled", "Highlight" }) do
        close["Set" .. state .. "Texture"](close, "RedButton-Exit-" .. state)
    end
    frame.CloseButton = close
    return frame
end

-- One window per owner of the skin's Blizzard window adapter: the generic
-- catalog (with a named region of CommonMenus), DeepWindows, SharedChrome,
-- MajorWindows and the Social UI; ModelPreviewFrame's category stays on.
local function BuildWindows(env)
    local merchant, quest = PortraitWindow(env, "MerchantFrame"), PortraitWindow(env, "QuestLogPopupDetailFrame")
    env.BuybackBG = merchant:CreateTexture(nil, "BACKGROUND")
    Textures(quest, "ARTWORK", MATERIAL)
    -- The quest pages the reward and objective texts live on: no quest is open.
    env.QuestInfoRewardsFrame, env.QuestInfoObjectivesFrame, env.QuestInfoSealFrame = { XPFrame = {} }, { Objectives = {} }, {}
    env.QuestFrameGreetingPanel = { titleButtonPool = { EnumerateActive = function() return next, {} end } }
    local head = NewWindow(env, "TalkingHeadFrame")
    head.BackgroundFrame, head.MainFrame = env.CreateFrame("Frame", nil, head), env.CreateFrame("Frame", nil, head)
    Textures(head.BackgroundFrame, "BACKGROUND", { "TextBackground" })
    local mission = NewWindow(env, "CovenantMissionFrame")
    Textures(mission, "OVERLAY", { "Border" })
    Textures(mission, "BACKGROUND", { "BackgroundTile" })
    local social = PortraitWindow(env, "SocialUIFrame")
    Textures(social, "ARTWORK", { "TopFade", "BottomFade" })
    social:Hide() -- Blizzard creates it hidden
    return {
        { frame = merchant, category = "npc" }, { frame = quest, category = "quest" }, { frame = head, category = "hud" },
        { frame = mission, category = "expansion" }, { frame = social, category = "social" },
    }, PortraitWindow(env, "ModelPreviewFrame")
end

------------------------------------------------------------------ what the player sees
-- Every drawn layer of a window and its alpha.
local function Look(frame, names)
    local drawn = {}
    local function Visit(object, path)
        if not object:IsShown() then return end
        for index, region in ipairs({ object:GetRegions() }) do
            local alpha = region:GetAlpha() or 1
            if region:IsShown() and alpha > 0 then
                names[region] = names[region] or path .. "/" .. index
                drawn[#drawn + 1] = ("%s %.2f"):format(names[region], alpha)
            end
        end
        for index, child in ipairs({ object:GetChildren() }) do Visit(child, path .. "." .. index) end
    end
    Visit(frame, "")
    table.sort(drawn)
    return table.concat(drawn, "\n")
end

local function RunClient(flavor)
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, open = false })
    local env, world = mw.env, mw.world
    InstallClient(env, world)
    local combat = false
    env.InCombatLockdown, env.UnitAffectingCombat = function() return combat end, function() return combat end
    local function Load(addon)
        local file = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
        local source, namespace = file:read("*a"), {}
        file:close()
        for line in source:gmatch("[^\r\n]+") do
            if line:sub(1, 1) ~= "#" then
                local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, tostring(message))
            end
        end
    end
    local windows, kept = BuildWindows(env)
    local names, native = {}, {}
    for _, item in ipairs(windows) do
        item.frame:Show()
        native[item] = Look(item.frame, names)
    end
    env.SocialUIFrame:Hide()
    local keptNative = Look(kept, names)

    Load("MSUF_Suite")
    local Suite = env.MSUFSuite
    assert(Suite.Database.Initialize(nil))
    env.MSUFSuiteSkinDB = {}
    Load("MSUF_Suite_Skin")
    assert(Suite.Skin.EnsureEngine(), "the skin engine did not load")
    local skin = env.MapkoSkin
    skin.DB.typography.enabled = false -- the font pass reads the inner parts of windows this world does not have

    -- Every open window in the Suite skin (suite), or with exactly its native layers.
    local function Expect(suite, step)
        for _, item in ipairs(windows) do
            if item.frame:IsShown() then
                Check((Look(item.frame, names) ~= native[item]) == suite, ("%s: %s (%s) %s the Suite skin %s"):format(flavor,
                    item.frame.frameName, item.category, suite and "has lost" or "still has", step))
            end
        end
    end
    local function Categories(profile, on)
        for _, item in ipairs(windows) do profile.skinCategories[item.category] = on end
    end
    -- MSUF reports its profile switch to the Suite with this call.
    local function Switch(name)
        assert(Suite.API.OnMSUFProfileChanged(name) and skin.Database.GetActiveProfileName() == name)
        mw:RunTimers()
    end
    -- The switches of the Skinning page, one after the other.
    local function Flick(on)
        for _, item in ipairs(windows) do assert(skin.GenericWindows.SetCategoryEnabled(item.category, on)) end
        mw:RunTimers()
    end
    local social = env.SocialUIFrame
    local first = skin.Database.GetActiveProfileName()

    -- A login in combat paints the open Social UI and quest window at once and queues the rest. The combat gate
    -- spreads that queue over frames, so the Suite can select this character's profile before it is through.
    social:Show()
    combat = true
    skin.EnsureLoginApplied()
    mw:RunTimers()
    Check(Look(social, names) ~= native[windows[5]], flavor .. ": the Social UI was not painted in combat")
    combat = false
    assert(skin.Database.CreateProfile("Native", true))
    Categories(skin.Database.GetProfile("Native"), false)
    Switch("Native")
    Expect(false, "after a combat login and the switch to a profile with the category off")
    social:Hide()
    Switch(first)
    Expect(true, "after the switch back")

    -- The control: the switches of the page.
    Flick(false)
    Expect(false, "after its switch went off by hand")
    Flick(true)
    Expect(true, "after its switch went on by hand")
    local keptLook = Look(kept, names)
    Check(keptLook ~= keptNative, flavor .. ": the window whose category stays on is not painted")

    -- The Social UI is ready for its next opening, but was not opened since the category is on.
    Switch("Native")
    social:Show()
    mw:RunTimers()
    Expect(false, "after the switch to a profile with the category off")
    Check(Look(kept, names) == keptLook, flavor .. ": a window whose category stays on lost its skin")
    Switch(first)
    Expect(true, "after the second switch back")

    -- MSUF's history restores the skin part of a step with this call.
    Flick(false)
    local off = assert(Suite.SuiteProfiles.CaptureWorkbenchSkin())
    Flick(true)
    assert(Suite.SuiteProfiles.RestoreWorkbenchSkin(off, "MSUF2_SUITE_HISTORY"))
    mw:RunTimers()
    Expect(false, "after Undo")
    Flick(true)
    Expect(true, "after its switch went on again")

    -- Same categories: no window is given back and painted again.
    assert(skin.Database.CreateProfile("Same", true))
    local given = 0
    local bg, SetAlpha = env.MerchantFrame.Bg, env.MerchantFrame.Bg.SetAlpha
    bg.SetAlpha = function(self, alpha)
        if alpha > 0 then given = given + 1 end
        return SetAlpha(self, alpha)
    end
    Switch("Same")
    Check(given == 0, flavor .. ": a switch between equal categories released the merchant window")
    Expect(true, "after a switch between equal categories")

    -- Deleting the active profile activates another one.
    Categories(skin.Database.GetProfile(first), false)
    assert(first == "Default" and skin.Database.DeleteProfile("Same"))
    mw:RunTimers()
    Expect(false, "after the active profile was deleted")
    Check(given > 0, flavor .. ": the release of the merchant window was not counted")
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do RunClient(flavor) end
assert(#failures == 0, table.concat(failures, "\n"))
print(("Skin window categories and profiles: %d checks passed"):format(checks))
