-- The talking head in the Suite skin, on Retail and WoW Forever. Blizzard's parchment, sheen and glow bars stay hidden
-- while its animations write their alpha for every new line, and the text, black for the parchment, takes the theme's
-- colors without showing before its own fade-in. Without the skin, or while combat still delays it, both are Blizzard's.
-- The real Suite and Skin run from their TOC in MSUF's client world.
local root = assert(arg[1], "Suite root required"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local checks = 0
local function Check(value, message) assert(value, message) checks = checks + 1 end
local function Nothing() end

local function InstallClient(env, world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetTextHeight", "SetPointsOffset", "AdjustPointsOffset", "SetGradient", "AddMaskTexture",
        "RemoveMaskTexture", "ClearTextureSlice", "SetTextureSliceMargins", "SetTextureSliceMode", "SetVertexOffset",
        "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetPushedTextOffset", "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        methods[name] = methods[name] or Nothing
    end
    methods.CreateMaskTexture = function(self) return self:CreateTexture() end
    -- In the client the alpha of a texture's vertex color or of a text color is the region's alpha
    -- (SimpleRegionAPIDocumentation.lua, SimpleFontStringAPIDocumentation.lua: the same Alpha aspect).
    for _, name in ipairs({ "VertexColor", "TextColor" }) do
        local field = "client" .. name
        methods["Set" .. name] = function(self, r, g, b, a)
            self[field] = { r, g, b }
            self:SetAlpha(a or 1)
        end
        methods["Get" .. name] = function(self)
            local color = self[field] or { 1, 1, 1 }
            return color[1], color[2], color[3], self:GetAlpha() or 1
        end
    end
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
    local globals = getmetatable(env)
    local fallback = globals.__index
    globals.__index = function(tbl, key)
        if type(key) == "string" and (key:find("Frame%d*$") or key:find("Panel$") or key:find("Menu$") or key:find("List$")
            or key:find("Journal$") or key:find("Objectives$") or key == "DamageMeter") then return nil end
        return fallback(tbl, key)
    end
end

-- Blizzard_FrameXML/TalkingHeadUI.lua and .xml: PlayCurrent, Reset and what the Fadein groups leave (setToFinalAlpha).
local NAME, TEXT = { .02, .17, .33 }, { 0, 0, 0 } -- the TalkingHeads-Alliance kit
local function BuildTalkingHead(env)
    local head = env.CreateFrame("Button", "TalkingHeadFrame", env.UIParent)
    env.TalkingHeadFrame = head
    head:SetSize(570, 155)
    for _, key in ipairs({ "NameFrame", "TextFrame", "BackgroundFrame", "MainFrame" }) do
        head[key] = env.CreateFrame("Frame", nil, head)
    end
    head.NameFrame.Name, head.TextFrame.Text = head.NameFrame:CreateFontString(), head.TextFrame:CreateFontString()
    local main, art = head.MainFrame, {}
    main.Overlay, main.CloseButton = env.CreateFrame("Frame", nil, main), env.CreateFrame("Button", nil, main)
    local function Art(parent, key)
        parent[key] = parent:CreateTexture()
        art[key] = parent[key]
    end
    Art(head.BackgroundFrame, "TextBackground")
    for _, key in ipairs({ "Sheen", "TextSheen" }) do Art(main, key) end
    for _, key in ipairs({ "Glow_TopBar", "Glow_LeftBar", "Glow_RightBar" }) do Art(main.Overlay, key) end
    local name, text = head.NameFrame.Name, head.TextFrame.Text
    function head:PlayCurrent(continued)
        name:SetTextColor(unpack(NAME))
        text:SetTextColor(unpack(TEXT))
        self:Show()
        if continued then return end
        for _, texture in pairs(art) do texture:SetAlpha(.01) end
        name:SetAlpha(.01)
        text:SetAlpha(.01)
    end
    function head:RunFadeins()
        for _, texture in pairs(art) do texture:SetAlpha(.7) end
        art.TextBackground:SetAlpha(1)
        name:SetAlpha(1)
        text:SetAlpha(1)
    end
    head:Hide()
    return head, art, name, text
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, open = false })
    local env, world, combat = mw.env, mw.world, false
    InstallClient(env, world)
    env.InCombatLockdown, env.UnitAffectingCombat = function() return combat end, function() return combat end
    local head, art, name, text = BuildTalkingHead(env)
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

    local function Drawn(texture) return texture:IsShown() and (texture:GetAlpha() or 1) > 0 end
    local function Shows(label, r, g, b)
        local red, green, blue = label:GetTextColor()
        return math.abs(red - r) + math.abs(green - g) + math.abs(blue - b) < .001
    end
    local function Skinned(step)
        for key, texture in pairs(art) do Check(not Drawn(texture), ("%s, %s: %s is drawn"):format(flavor, step, key)) end
        Check(Shows(name, skin.Theme.GetColor("title")) and Shows(text, skin.Theme.GetColor("text")),
            ("%s, %s: the text has Blizzard's parchment colors on the Suite panel"):format(flavor, step))
    end
    local function Native(step)
        Check(Drawn(art.TextBackground) and Shows(name, unpack(NAME)) and Shows(text, unpack(TEXT)),
            ("%s, %s: the parchment and its text colors are not Blizzard's"):format(flavor, step))
    end

    -- A login in combat: the skin waits, a talking head stays Blizzard's until the fight is over.
    combat = true
    skin.EnsureLoginApplied()
    head:PlayCurrent()
    head:RunFadeins()
    Native("login in combat")
    combat = false
    skin.Adapters.ApplyAll()
    mw:RunTimers()
    Skinned("after the skin was applied")
    Check(name:GetAlpha() == 1 and text:GetAlpha() == 1, flavor .. ": painting the shown text changed its opacity")

    head:Hide()
    head:PlayCurrent()
    Check(name:GetAlpha() == .01 and text:GetAlpha() == .01, flavor .. ": the text shows before its fade-in")
    Skinned("a new talking head")
    head:RunFadeins()
    Skinned("after the fade-in")
    head:PlayCurrent(true)
    Skinned("the next line")

    assert(skin.GenericWindows.SetCategoryEnabled("hud", false))
    mw:RunTimers()
    Native("the HUD category off")
    head:PlayCurrent()
    head:RunFadeins()
    Native("a new talking head without the category")
    assert(skin.GenericWindows.SetCategoryEnabled("hud", true))
    mw:RunTimers()
    Skinned("the category on again")
end
print(("Talking head skin: %d checks passed"):format(checks))
