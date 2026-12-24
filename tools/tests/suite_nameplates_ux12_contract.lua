-- Real-host contract of the UX12 Nameplates fixes: the all-auras click-through has a control (E11), "Apply to all
-- plate types" asks first (E26), labels follow the wording rules (E27, F06, F08, F12), the class resource has its
-- own part and the visibility rules and fade rows sit in their parts (E28), aura rows use their short label (E29),
-- and a greyed color names its reason instead of the generic one.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local support = dofile(root .. "/tools/tests/suite_test_support.lua")
local host = arg[3] or support.HostRoot(root)
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function InstallLineMethods(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallLineMethods })
local env = mw.env
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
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
env.C_CVar.GetCVar = function() return "1" end
env.C_GameRules = { IsGameRuleActive = function() return false end }
Load("MSUF_Suite", {})
local Suite, P = env.MSUFSuite, {}
assert(Suite.Database.Initialize(nil))
Suite.Suite.Config("nameplates").enabled = true
support.InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

local R, Elements, ID = P.NameplatesRegistry, P.NameplatesElements, "nameplates"
local rules = P.catalog[ID].rules

-- E11: the setting the "Same as all auras" choice follows has a row of its own.
local clickthrough = R.Stored("enemy", "auraClickthrough")
local record = clickthrough and R.Setting(clickthrough)
assert(record and not record.hidden and not record.noControl, "E11: the all-auras click-through has no control")
assert(rules[clickthrough].label == "Let clicks pass through all auras" and not rules[clickthrough].hidden,
    "E11: the all-auras click-through has no label of its own")
assert(P.Suite.NameplateAuraDisplay.ClickthroughChoices[1] == "Same as all auras", "E11: the inherit choice is not N7")

-- E29: an aura row shows its short label in the inspector.
local short
for _, rule in pairs(rules) do
    if rule.short then short = rule break end
end
assert(short and P.NameplatesSettingRows.Proxy(short).label == short.short, "E29: an aura row keeps its long label")

-- E26: one control per plate type plus an action that asks before it writes the other types.
do
    local Rows = P.NameplatesSettingRows
    local saved = { P.Button, P.Confirm, Rows.CatalogRow, P.M.TrackRefresh }
    local label, click, question, accept, verb, cancel
    P.Button = function(_, _, text, _, _, _, fn)
        label, click = text, fn
        return { SetEnabled = function() end }
    end
    P.Confirm = function(_, text, fn, yes, no) question, accept, verb, cancel = text, fn, yes, no end
    Rows.CatalogRow = function() return -30 end
    P.M.TrackRefresh = function() end
    -- The cut row reserves a divider under its button, inside the inspector at both widths.
    for _, width in ipairs({ 180, 400 }) do
        local frame, dashes = env.CreateFrame("Frame"), {}
        local create = frame.CreateTexture
        function frame:CreateTexture(...)
            local dash = create(self, ...)
            dashes[#dashes + 1] = dash
            return dash
        end
        local y = Rows.EDITORS.slantedCut({ ctx = {}, controlWidth = width, width = width + 40, sectionId = "test" },
            { widgets = {}, frame = frame }, { keys = { R.Stored("neutral", "slantedDirection") } })
        assert(#dashes > 1, "Cut direction and Rounded have no dashed separator")
        local right
        for _, dash in ipairs(dashes) do
            local _, _, _, x, top = dash:GetPoint(1)
            assert(x >= 16 and (not right or x > right) and top <= -62 and top > y and dash:GetHeight() == 1)
            right = x + dash:GetWidth()
        end
        assert(right == width + 16, "the shape divider does not fit the controls")
    end
    local key = R.Stored("neutral", "roundedHealth")
    Rows.EDITORS.roundedAll({ ctx = {}, controlWidth = 300, width = 320, sectionId = "test" }, { widgets = {}, frame = {} },
        { keys = { key } })
    P.Button, Rows.CatalogRow, P.M.TrackRefresh = saved[1], saved[3], saved[4]
    assert(label == "Apply to all plate types" and click, "E26: no Apply to all plate types action")
    for _, kind in ipairs(R.KINDS) do assert(P.Set(ID, R.Stored(kind, "roundedHealth"), kind == "neutral")) end
    click()
    P.Confirm = saved[2]
    assert(question and question:find("all plate types", 1, true), "E26: the action does not ask first (N10)")
    assert(verb == P.Tr("Apply") and cancel == P.Tr("Cancel"), "E26: the question's buttons are not Apply and Cancel (N10)")
    assert(P.Get(ID, R.Stored("enemy", "roundedHealth")) == false, "E26: the action wrote before the answer")
    accept()
    for _, kind in ipairs(R.KINDS) do
        assert(P.Get(ID, R.Stored(kind, "roundedHealth")) == true, "E26: " .. kind .. " did not get the value")
    end
end

-- E27, F06, F12 and the wording rules over every nameplate label.
assert(rules.auraDebuffPadding.label == "Space above debuffs", "F12: the debuff spacing still says padding")
assert(rules.enemyTextMode.label == "Names and health text", "E27: the shared text row still says enemy")
for key, rule in pairs(rules) do
    local text = rule.label or ""
    assert(not text:find("&", 1, true) and not text:find("%f[%a]HP%f[%A]") and text ~= "Frame Outline",
        "wording: " .. key .. " reads " .. text)
end
-- F08: a number box with an off value names its unit.
assert(R.Setting("enemyHealthGlossEnabled").label == "Health gloss strength (%)", "F08: the gloss box names no unit")

-- E28: the class resource is a part; the visibility rules and the fade rows sit in their parts.
local part, group = R.PartOf(R.Stored("enemy", "targetClassResource"))
assert(part and part.key == "classResource" and group.id == "shown", "E28: the class resource has no part")
part, group = R.PartOf("targetUnitFrameResource")
assert(not part and R.Dropped("targetUnitFrameResource"), "the unit frame resource leaked into Nameplates")
assert(Elements.BY_KEY.classResource and Elements.ForHandle({ _key = "enemy.classResource" }).key == "classResource",
    "E28: the class resource pips do not select their part")
part = R.LegacySection("suite_nameplates_classResources")
assert(part and part.key == "classResource", "E28: the old class resource section lands elsewhere")
assert(R.PartOf("enemyHideInCombat").key == "visibility", "E28: the visibility rules are not in Visibility")
assert(R.PartOf(R.Stored("enemy", "enemyFadeHealth")).key == "opacity", "E28: the fade rows are not in Opacity")

-- A greyed color says why (not "Unavailable with the current settings.").
assert(P.SetMany(ID, { enemyHighlightTarget = false, enemySelectionBorder = 1, enemyOutlineMode = 2 }))
local _, reason = P.Gates[ID](rules.enemySelectionTargetColor, "enemySelectionTargetColor")
assert(reason == 'Turn on Target border, or choose Custom colors for "Target and focus border".',
    "reason: the target border color gives " .. tostring(reason))
assert(P.Set(ID, R.Stored("enemy", "barsOverride"), true))
_, reason = P.Gates[ID](rules.enemyBorderSize, "enemyBorderSize")
assert(reason == 'Choose Custom for "Frame outline".', "reason: the outline gives " .. tostring(reason))
print("suite_nameplates_ux12_contract: ok")
