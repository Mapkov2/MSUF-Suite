-- The reset arrow of the Skinning page, on the opened page with the real skin engine:
-- a color set back to the style's own brings the names of the style and its palette back,
-- and the arrow's tooltip names the value a click writes.
--   lua suite_skinning_reset_contract.lua <suiteRoot>
local root = assert(arg[1], "repository root required"):gsub("\\", "/"):gsub("/$", "")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function Noop() end

local function Open(flavor)
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true })
    local env, M, methods = mw.env, mw.M, mw.world.widgets.Methods
    for _, name in ipairs({ "SetTextHeight", "SetPointsOffset", "ClearTextureSlice", "AddMaskTexture", "RemoveMaskTexture",
        "SetVertexOffset", "SetGradient", "SetPropagateKeyboardInput", "SetTextureSliceMargins", "SetTextureSliceMode",
        "SetSnapToPixelGrid", "SetTexelSnappingBias", "SetDataProvider", "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        methods[name] = methods[name] or Noop
    end
    methods.CreateMaskTexture = function(self) return self:CreateTexture() end
    methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
    methods.IsVisible = function(self)
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
    env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
    env.GetCurrentKeyBoardFocus = Noop
    env.IsControlKeyDown, env.IsShiftKeyDown = env.InCombatLockdown, env.InCombatLockdown
    env.LOSS_OF_CONTROL_DISPLAY_STUN, env.LOSS_OF_CONTROL_SECONDS = "Stunned", "seconds"
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = Noop }
    env.C_CVar.GetCVar = function() return "1" end
    env.C_GameRules = { IsGameRuleActive = env.InCombatLockdown, GetGameRuleAsFloat = function() return 0 end }
    env.C_EventUtils = { IsEventValid = function() return true end }
    env.QuestFrameGreetingPanel = { titleButtonPool = { EnumerateActive = function() return next, {} end } }
    env.MicroMenu = false
    env.C_AddOns = {
        GetAddOnMetadata = Noop, GetNumAddOns = function() return 0 end, GetAddOnEnableState = function() return 2 end,
        IsAddOnLoaded = function(name)
            local loaded = name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil
            return loaded, loaded
        end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        LoadAddOn = function() return false, "MISSING" end,
    }
    local function Load(addon, namespace)
        for line in io.lines(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc") do
            line = line:gsub("\r", "")
            if line ~= "" and line:sub(1, 1) ~= "#" then
                local ok, message = mw.world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, tostring(message))
            end
        end
    end
    Load("MSUF_Suite", {})
    local P = {}
    assert(env.MSUFSuite.Database.Initialize(nil))
    dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    env.MSUFSuiteSkinDB = {}
    rawset(env.PixelUtil, "GetNearestPixelSize", function(value) return value end)
    Load("MSUF_Suite_Skin", {})
    assert(env.MSUFSuite.Skin.EnsureEngine() and env.MapkoSkin.DB, "the skin engine did not load")
    local skin, style = env.MapkoSkin, flavor == "Forever" and "foreverGlass" or "cleanModern"
    -- The client's factory skin is a packed string this world cannot read: a new profile that wears its style.
    local create = skin.Database.CreateFactoryProfile
    skin.Database.CreateFactoryProfile = function()
        local profile = create()
        assert(skin.Theme.StyleProfile(profile, style))
        return profile
    end
    assert(skin.Theme.ApplyLook(style, true))
    skin.DB.menuEdits = nil
    local tips, addTooltip = {}, M.AddTooltip
    M.AddTooltip = function(widget, title, body, ...)
        tips[widget] = body
        return addTooltip(widget, title, body, ...)
    end
    local mod = P.EditorRegistry.Module("skinning")
    assert(M.SelectPage(mod.page), "the Skinning page did not open")
    mw:RunTimers(500)
    return { flavor = flavor, P = P, M = M, mod = mod, skin = skin, style = style, Store = P.SkinningStore, tips = tips }
end

local function Colors(w)
    local text = {}
    for key, color in pairs(w.skin.DB.theme.colors) do text[#text + 1] = key .. "=" .. table.concat(color, ",") end
    table.sort(text)
    return table.concat(text, ";")
end

-- What the two dropdowns read, after a changed value was set back with its row's reset arrow.
local function StyleNames(w)
    local look, palette = w.Store.Row("skin:theme.look"), w.Store.Row("skin:theme.preset")
    local function Reads(style, colors, when)
        assert(look.get() == style, ("%s: Style reads %s %s"):format(w.flavor, tostring(look.get()), when))
        assert(palette.get() == colors, ("%s: Color palette reads %s %s"):format(w.flavor, tostring(palette.get()), when))
    end
    local function Reset(...) assert(w.mod.rows.Reset({ ... })) end
    local accent, text, radius = w.Store.Row("skin:color.accent"), w.Store.Row("skin:color.text"), w.Store.Row("skin:geometry.radius")
    local colors, corner = Colors(w), radius.get()
    Reads(w.style, "style", "on a new profile")
    accent.set(.9, .2, .1, 1)
    Reads("custom", "custom", "with an own accent color")
    text.set(.1, .2, .3, 1)
    Reset("skin:color.accent")
    Reads("custom", "custom", "while another color is the player's")
    Reset("skin:color.text")
    assert(Colors(w) == colors, w.flavor .. ": a reset left another color")
    Reads(w.style, "style", "after the last own color was reset")
    -- No style owns the outline's color, and a role in the class color keeps the style's under it: neither is in the way.
    local theme = w.skin.Theme
    for _, case in ipairs({
        { "an own outline color", function(on)
            if on then w.Store.Row("skin:color.windowOutline").set(.1, .9, .1, 1) else Reset("skin:color.windowOutline") end
        end },
        { "a class colored title", function(on) assert(theme.SetClassColor("title", on)) end },
    }) do
        local name, own = case[1], case[2]
        own(true)
        Reads(w.style, "style", "with " .. name)
        accent.set(.9, .2, .1, 1)
        Reset("skin:color.accent")
        Reads(w.style, "style", "after the accent was reset beside " .. name)
        radius.set(corner == 8 and 12 or 8)
        Reset("skin:geometry.radius")
        Reads(w.style, "style", "after the corner radius was reset beside " .. name)
        own(false)
        assert(Colors(w) == colors, w.flavor .. ": the test left another color")
    end
    -- An own color under the class color is still the player's.
    text.set(.1, .2, .3, 1)
    assert(theme.SetClassColor("text", true))
    accent.set(.9, .2, .1, 1)
    Reset("skin:color.accent")
    Reads("custom", "custom", "with an own color under the class color")
    Reset("skin:color.text")
    Reads(w.style, "style", "after that color was reset")
    -- The palette is the style's again before the style is.
    radius.set(corner == 8 and 12 or 8)
    local named = palette.get()
    assert(named ~= "custom", w.flavor .. ": a corner radius renamed the palette")
    accent.set(.9, .2, .1, 1)
    Reset("skin:color.accent")
    Reads("custom", named, "with an own corner radius and the style's colors")
    Reset("skin:geometry.radius")
    Reads(w.style, "style", "after color and corner radius were reset")
    -- A palette picked by hand is the player's choice: another setting's reset keeps it.
    w.Store.Row("skin:theme.preset").set("ember")
    radius.set(corner == 8 and 12 or 8)
    Reset("skin:geometry.radius")
    Reads("custom", "ember", "with a picked palette")
    Reset("skin:theme.preset")
    Reads(w.style, "style", "after the palette was reset")
end

-- The arrow's tooltip on a changed row, and the value its click then writes.
local function TooltipValues(w)
    local mod, Store = w.mod, w.Store
    local function Names(key, set, text)
        local before = { Store.Value(key) }
        set()
        w.P.Refresh()
        assert(mod.nav.Reveal(key, { quiet = true }), "not revealed: " .. key)
        local row = mod.allSettings.Current(mod.nav.ui).rowByKey[key]
        assert(row.reset:IsShown(), w.flavor .. ": no reset arrow on " .. key)
        local tip = w.tips[row.reset]()
        assert(tip == "Default value: " .. text, ("%s: %s reads \"%s\", not %s"):format(w.flavor, key, tip, text))
        row.reset:GetScript("OnClick")(row.reset)
        for index, value in ipairs({ Store.Value(key) }) do
            assert(value == before[index], w.flavor .. ": the arrow wrote another value to " .. key)
        end
    end
    local function Edit(key, ...)
        local values = { ... }
        return function() Store.Row(key).set(unpack(values)) end
    end
    Names("skin:theme.windowOutline", Edit("skin:theme.windowOutline", 6), "0")
    Names("skin:theme.windowFocusDimming", Edit("skin:theme.windowFocusDimming", false), "On")
    local r, g, b = Store.Value("skin:color.accent")
    Names("skin:color.accent", Edit("skin:color.accent", .9, .2, .1, 1),
        ("#%02x%02x%02x"):format(math.floor(r * 255 + .5), math.floor(g * 255 + .5), math.floor(b * 255 + .5)))
    Names("skin:theme.preset", Edit("skin:theme.preset", "ember"), "Same as style")
    -- Dropdowns whose choices are listed when they open.
    Names("skin:font.face", Edit("skin:font.face", "friz"), "Follow MSUF Fonts")
    Names("skin:theme.artWindow", Edit("skin:theme.artWindow", w.skin.ArtworkWindows[2][1]), "Game menu (Esc)")
    Names("skin:font.path", Edit("skin:font.path", "Interface\\AddOns\\Media\\Own.ttf"), "None")
    if Store.ToastHere() then
        assert(w.P.Set("bnetToast", "enabled", true))
        Names("bnetToast:opacity", function() assert(w.P.Set("bnetToast", "opacity", 40)) end, "92")
    end
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local w = Open(flavor)
    StyleNames(w)
    TooltipValues(w)
end
print("Skinning resets: style and palette names, tooltip values")
