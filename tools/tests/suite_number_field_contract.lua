-- The exact number fields (EditorSettingRows.NumberField, also under every preview) show the saved
-- value and take the values Edit Mode takes; a setting's step belongs to the - and + buttons only.
-- Where the game itself takes only steps (the aura icon size's CVar), the field shows what it gets.
local root = assert(arg[1]):gsub("\\", "/")
local host = arg[2] or root .. "/../MidnightSimpleUnitFrames-8.0"

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local world = dofile(root .. "/tools/tests/suite_search_world.lua")(root, host, flavor, "enUS", false)
    local P, env, Suite = world.P, world.env, world.Suite.Suite
    P.LoadEditorSearchRows()
    local parent = env.CreateFrame("Frame", nil, env.UIParent)
    local methods = getmetatable(parent).__index
    for _, name in ipairs({ "SetAutoFocus", "SetMaxLetters", "HighlightText", "SetWordWrap", "ClearFocus" }) do
        methods[name] = methods[name] or function() end
    end
    function methods:HasFocus() return self.typing == true end

    local function Field(data, Build)
        local paints, row = {}, { frame = env.CreateFrame("Frame", nil, parent), widgets = {} }
        Build = Build or P.EditorSettingRows.NumberField
        Build({ ctx = { refreshers = paints }, controlWidth = 196, sectionId = "auraWorkspace" }, row, data)
        local box, field = row.box, {}
        function field.Shows()
            for _, paint in ipairs(paints) do paint() end
            return box:GetText()
        end
        function field.Click(button) row[button]:GetScript("OnClick")(row[button]) end
        function field.Type(text)
            box.typing = true
            box:GetScript("OnEditFocusGained")(box)
            box:SetText(text)
            box.typing = false
            box:GetScript("OnEditFocusLost")(box)
        end
        return field
    end
    local function Check(label, data, Save, case)
        local field = Field(data)
        local function Is(value, what)
            local saved = data.get()
            assert(math.abs(saved - value) < 1e-9, ("%s, %s: %s saved %s instead of %s"):format(flavor, label, what, saved, value))
            assert(field.Shows() == tostring(value), ("%s, %s: %s is saved and shown as %s"):format(flavor, label, value, field.Shows()))
        end
        Save(case.saved)
        Is(case.saved, "Edit Mode")
        field.Type(tostring(case.saved))
        Is(case.saved, "the same number")
        field.Click("plus")
        Is(case.plus, "+")
        Save(case.saved)
        field.Click("minus")
        Is(case.minus, "-")
        for text, value in pairs(case.typed) do
            field.Type(text)
            Is(value, "typed " .. text)
        end
    end

    -- Settings whose Edit Mode control goes by one while the setting steps by five.
    for _, case in ipairs({
        { "dataTexts", "bar1Width", saved = 393, plus = 398, minus = 388, typed = { ["397"] = 397, ["396.6"] = 397, ["9000"] = 900, ["1"] = 180 } },
        { "announcements", "scale", saved = 93, plus = 98, minus = 88, typed = { ["97"] = 97 } },
        { "objectives", "scale", saved = 158, plus = 160, minus = 153, typed = { ["97"] = 97 } },
    }) do
        local id, key = case[1], case[2]
        assert(P.catalog[id].rules[key].step == 5, "fixture: " .. key .. " no longer steps by five")
        Check(id .. "." .. key, P.PreviewFields.Rule(id, key), function(value) assert(Suite.Set(id, key, value)) end, case)
    end
    -- The Micro Bar's size is a factor: Edit Mode saves hundredths, its row steps by .05.
    local scale = 1
    Check("a factor", { min = .5, max = 1.5, step = .05, get = function() return scale end, set = function(value) scale = value end },
        function(value) scale = value end, { saved = .93, plus = .98, minus = .88, typed = { ["0.97"] = .97, ["1.234"] = 1.23, ["7"] = 1.5 } })

    -- Nameplates > Aura icon size (%): the real editor against what the runtime sends as nameplateAuraScale.
    local private = { NS = world.Suite, Suite = setmetatable({ RestoreCVar = function() end }, { __index = Suite }) }
    for _, file in ipairs({ "Modes", "CVars" }) do
        assert(world.world:LoadFile(root .. "/MSUF_Suite_Nameplates/" .. file .. ".lua", "MSUF_Suite_Nameplates", private))
    end
    local Auras
    for i = 1, 60 do
        local name, value = debug.getupvalue(private.CVars.Apply, i)
        if name == "Auras" then Auras = value end
    end
    local sent
    local module = { context = {} }
    function module.context:CVar(key, value) if key == "nameplateAuraScale" then sent = value end end
    world.Suite.NameplateKinds.Skinned.any = true
    assert(Suite.SetMany("nameplates", { enabled = true, auraScaleMode = 2, auraScalePercent = 100 }))
    P.EditorRegistry.Module("nameplates")
    local field = Field({ keys = { "auraScaleMode", "auraScalePercent" } }, P.NameplatesSettingRows.EDITORS.auraSize)
    local function Sent(what, percent)
        sent = nil
        assert(Auras, "fixture: CVars.Apply lost its aura step")(module, Suite.Config("nameplates"))
        local shown = field.Shows()
        assert(tonumber(shown) == math.floor(sent * 100 + .5), ("%s, aura icon size, %s: %s %% shown, the game gets %s"):format(flavor, what, shown, sent))
        assert(not percent or tonumber(shown) == percent, ("%s, aura icon size, %s: %s %% shown instead of %s"):format(flavor, what, shown, tostring(percent)))
    end
    for text, percent in pairs({ ["93"] = 90, ["96"] = 100, ["120"] = 120, ["500"] = 140, ["1"] = 70 }) do
        field.Type(text)
        Sent("typed " .. text, percent)
        assert(Suite.Config("nameplates").auraScalePercent == percent, "the saved aura icon size is not what the game gets")
    end
    for percent = 70, 140 do
        assert(Suite.Set("nameplates", "auraScalePercent", percent))
        Sent("saved " .. percent)
    end
    field.Type("110")
    field.Click("plus")
    Sent("+", 120)
    field.Click("minus")
    Sent("-", 110)
    field.Type("0")
    assert(Suite.Config("nameplates").auraScaleMode == 1, "0 does not hand the aura icon size back to Blizzard")
    field.Type("112")
    Sent("switched on again", 110)
end
print("number fields: the saved value is shown, typed values are kept exact, - and + go by the step")
