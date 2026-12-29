-- The ::: of a Tooltips section with MSUF's own color picker, on the real host page and both clients:
--   1. every tooltip color takes a pick of the wheel (which names no opacity) and keeps the opacity it had;
--      one undo step;
--   2. Cancel leaves the saved tooltip settings exactly as they were, the preset, the frame choice and the palette
--      switch a pick sets included, tells the window outline that follows the tooltip frame, and adds no undo step;
--   3. the picker edits the opacity of each color that is drawn with one (the header tint starts fully transparent).
-- usage: lua suite_tooltip_color_picker_contract.lua <suite root>
local root = assert(arg[1], "suite root"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local CARD, ID = "skin:theme.tooltipLayout.", "tooltipAppearance"
local FIELDS = { "headerColor", "accentColor", "titleColor", "fillColor", "endColor", "borderColor", "unitHealthColor",
    "unitHealthBackgroundColor", "unitHealthTextColor", "unitPowerColor", "unitPowerBackgroundColor" }

local function Open(flavor)
    local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true,
        beforeCore = MenuWorld.InstallNativeUnitInputs })
    local env, world = mw.env, mw.world
    local methods = world.widgets.Methods
    function methods:IsVisible()
        local parent = self:GetParent()
        return self:IsShown() and (not parent or parent:IsVisible())
    end
    function methods:GetUnboundedStringWidth() return #(self:GetText() or "") * 7 end
    for _, name in ipairs({ "SetColorWheelTexture", "SetColorWheelThumbTexture", "SetColorValueTexture",
        "SetColorValueThumbTexture", "SetColorRGB" }) do methods[name] = methods[name] or function() end end
    methods.GetColorWheelThumbTexture = methods.GetColorWheelThumbTexture or methods.CreateTexture
    methods.GetColorValueThumbTexture = methods.GetColorValueThumbTexture or methods.CreateTexture
    local function No() return false end
    env.InCombatLockdown, env.UnitAffectingCombat, env.IsControlKeyDown, env.IsShiftKeyDown = No, No, No, No
    env.GetCurrentKeyBoardFocus = function() end
    env.C_AddOns = {
        GetAddOnMetadata = function() end, IsAddOnLoaded = function() return true, true end,
        DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
        GetAddOnEnableState = function() return 2 end, LoadAddOn = function() return false, "MISSING" end,
        GetNumAddOns = function() return 0 end,
    }
    local function Load(addon, namespace)
        for line in io.lines(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc") do
            line = line:gsub("\r", "")
            if line ~= "" and line:sub(1, 1) ~= "#" then
                local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
                assert(ok, tostring(message))
            end
        end
    end
    local P = {}
    Load("MSUF_Suite", {})
    assert(env.MSUFSuite.Database.Initialize(nil))
    dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
    Load("MSUF_Suite_Options", P)
    Load("MSUF_Suite_Modules", {})
    Load("MSUF_Suite_Tooltips", {})
    return mw, P
end

-- Everything the module saves, in one string.
local function Saved(P)
    local function Dump(value)
        if type(value) ~= "table" then return tostring(value) end
        local keys, parts = {}, {}
        for key in pairs(value) do keys[#keys + 1] = key end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for _, key in ipairs(keys) do parts[#parts + 1] = tostring(key) .. "=" .. Dump(value[key]) end
        return "{" .. table.concat(parts, " ") .. "}"
    end
    return Dump(P.S.Config(ID))
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local mw, P = Open(flavor)
    local M, Suite = mw.M, mw.env.MSUFSuite
    assert(M.SelectPage("suite_tooltips"))
    mw:RunTimers(1000)
    assert(M.SyncExternalHistoryState())
    local mod, ui = P.EditorRegistry.Modules()[ID], P.TooltipsPage.ui
    ui.body:SetSize(1500, 700)
    ui:Layout()
    mw:RunTimers(1000)
    local card = P.TooltipsKeys.Card()
    local panel
    local OpenPicker = M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(...)
        panel = OpenPicker(...)
        return panel
    end
    local outline = {}
    Suite.Skin.TooltipAppearanceChanged = function() outline[#outline + 1] = ("%.2f"):format((card.BorderColor())) end

    -- A click on the ::: of the section that holds the color; its target is chosen in the picker.
    local function Pick(field)
        assert(mod.nav.Reveal(CARD .. field, { quiet = true }), field .. " has no place on the page")
        mw:RunTimers(200)
        local dots
        for _, group in pairs(mod.allSettings.Current(ui).groups) do
            for _, key in ipairs(group.registry.dotColors and group.registry.dotColors.keys or {}) do
                if key == CARD .. field then dots = group.header.colorDots end
            end
        end
        assert(dots, field .. " is behind no :::")
        panel = nil
        dots:GetScript("OnClick")(dots, "LeftButton")
        assert(panel, "the ::: of " .. field .. " opened no picker")
        local label = P.Tr(P.TooltipsKeys.Label(CARD .. field))
        for _, owner in ipairs(panel.owners) do
            if owner._msuf2ColorLabel == label then panel:SetOwner(owner) end
        end
        assert(panel.owner._msuf2ColorLabel == label, "the picker does not list " .. field)
        return select(4, P.TooltipsKeys.Get(CARD .. field))
    end
    local function Wheel() panel.colorSelect:GetScript("OnColorSelect")(panel.colorSelect, .9, .1, .4) end
    local function Shown(field) return ("%.2f %.2f %.2f %.2f"):format(P.TooltipsKeys.Get(CARD .. field)) end

    for _, field in ipairs(FIELDS) do
        local tag = flavor .. " " .. field .. ": "
        local before, shown, steps = Saved(P), Shown(field), #M.historyUndo
        local alpha = Pick(field)
        Wheel()
        assert(Shown(field) == ("0.90 0.10 0.40 %.2f"):format(alpha),
            tag .. "a pick on the wheel gave " .. Shown(field) .. ", opacity was " .. alpha)
        local marks = #outline
        panel:Finish(true)
        assert(Saved(P) == before and Shown(field) == shown,
            tag .. "Cancel left something behind\n  before " .. before .. "\n  after  " .. Saved(P))
        assert(#M.historyUndo == steps, tag .. "Cancel added an undo step")
        if field == "borderColor" then
            assert(#outline > marks and outline[#outline] == shown:match("^%S+"), tag .. "Cancel did not reach the window outline")
        end

        Pick(field)
        Wheel()
        panel:Finish(false)
        assert(Shown(field):find("^0%.90 0%.10 0%.40 ") and #M.historyUndo == steps + 1, tag .. "Done did not keep the pick")
        assert(M.Undo() ~= false and Saved(P) == before, tag .. "one undo does not take the pick back")

        Pick(field)
        panel:ApplyOpacity(.5)
        -- The title's text is always drawn opaque.
        assert(Shown(field):match("%S+$") == (field == "titleColor" and shown:match("%S+$") or "0.50"),
            tag .. "the opacity slider gave " .. Shown(field))
        panel:Finish(true)
        assert(Saved(P) == before, tag .. "Cancel did not take the opacity back")
    end

    -- Two colors of one section, picked before Cancel.
    local before = Saved(P)
    Pick("unitHealthColor")
    Wheel()
    for _, owner in ipairs(panel.owners) do
        if owner._msuf2ColorLabel == P.Tr("Bar background color") then panel:SetOwner(owner) end
    end
    Wheel()
    assert(Shown("unitHealthBackgroundColor") == "0.90 0.10 0.40 0.95")
    panel:Finish(true)
    assert(Saved(P) == before, flavor .. ": Cancel left one of two picked colors")
end
print("PASS suite_tooltip_color_picker_contract")
