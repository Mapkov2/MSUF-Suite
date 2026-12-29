-- Text edits on the Nameplates page, in MSUF 8.0's menu on both clients: the row, the preview's grip and the plate
-- agree on one size.
local root = assert(arg[1]):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local support = dofile(root .. "/tools/tests/suite_test_support.lua")
local ID, CANDIES, CUSTOM = "nameplates", 1, 3

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local P, mw = support.MenuOptions(root, flavor, host)
    mw.env.AbbreviateLargeNumbers = function(value) return math.floor(value / 1000) .. "K" end
    mw.world.widgets.Methods.SetTextHeight = function(self, height) self.textHeight = height end
    local Text, Kinds, Size = P.Suite.NameplateText, P.Suite.NameplateKinds, P.NameplatesSize
    P.S.Config(ID).enabled = true
    assert(mw.M.SelectPage("suite_nameplates"))
    mw:RunTimers(1000)
    local ui = P.NameplatesWorkspace.ui.preview
    local function Key(scope, legacy) return P.NameplatesRegistry.Stored(scope, legacy) end
    local function Row(key) return P.RuleRow("suite_nameplates", ID, P.catalog[ID].rules[key]) end
    local function Enabled(key) return P.RuleEnabled(ID, P.catalog[ID].rules[key], nil, true) end
    -- What MSUF_Suite_Nameplates/Text.lua draws a plate type's text with.
    local function Style(scope, cast)
        Kinds.Resolve(P.S.Config(ID))
        local view = Kinds.Views[scope]
        return Text.FontStyle(view, Kinds.Side[scope] .. (cast and "Cast" or ""), Text.Shared(view))
    end
    -- One pixel on a corner grip of the part, or its exact field.
    local function Open(scope, element)
        assert(P.NameplatesWorkspace.Open(scope))
        mw:RunTimers(1000)
        ui:Paint()
        local handle = ui.kit.entries[Kinds.Side[scope] .. "." .. element].region
        ui:Select(handle)
        mw:RunTimers(100)
        return handle
    end

    -- 1. Candies draws the Suite's own text, Custom MSUF's nameplate font. A text size is the plate type's own text: its
    -- edit keeps Candies, so the plate draws the typed size and the rest of its text stays as it is.
    local TEXTS = {
        { "Name", "enemyNameSize", "size", { "enemy", "neutral", "friendly", "friendlyNpc" } },
        { "HealthText", "enemyHealthTextSize", "healthSize", { "enemy", "neutral" } },
        { "CastText", "enemyCastSize", "size", { "enemy", "neutral" }, true },
    }
    for _, text in ipairs(TEXTS) do
        local element, legacy, field, scopes, cast = unpack(text)
        for _, scope in ipairs(scopes) do
            local key, look = Key(scope, Kinds.Side[scope] .. legacy:sub(6)), Key(scope, "look")
            for _, how in ipairs({ "row", "field" }) do
                local what = ("%s: %s %s size by its %s on Candies"):format(flavor, scope, element, how)
                assert(P.Set(ID, look, CANDIES))
                assert(Style(scope, cast)[field] == P.Get(ID, key), what .. ": Candies does not draw its own size")
                if how == "row" then
                    Row(key).set(21)
                else
                    local handle = Open(scope, element)
                    assert(Size.Keys(handle) == key, what .. ": the part has no size")
                    Size.Write(ui, handle, key, 21)
                end
                assert(P.Get(ID, look) == CANDIES, what .. ": the edit left Candies")
                assert(Style(scope, cast)[field] == 21, ("%s: 21 set, the plate draws %s"):format(what, tostring(Style(scope, cast)[field])))
                assert(Row(key).get() == 21, ("%s: 21 set, the row shows %s"):format(what, tostring(Row(key).get())))
                assert(Size.Value(Open(scope, element), (Size.Keys(Open(scope, element)))) == 21, what .. ": the preview field shows another size")
            end
        end
    end
    for _, scope in ipairs(Kinds.List) do
        local look, side = Key(scope, "look"), Kinds.Side[scope]
        for _, name in ipairs({ "HealthTextSize", "CastSize", "CastTimeSize", "LevelSize" }) do
            local key = Key(scope, side .. name)
            assert(P.Set(ID, look, CANDIES))
            Row(key).set(21)
            assert(P.Get(ID, look) == CANDIES and P.Get(ID, key) == 21, ("%s: %s left Candies"):format(flavor, key))
        end
        -- Any other visual edit selects Custom as before, a text size in the same write included.
        local size, border = Key(scope, side .. "NameSize"), Key(scope, side .. "BorderSize")
        assert(P.Set(ID, border, 3) and P.Get(ID, look) == CUSTOM, flavor .. ": a border edit kept Candies")
        assert(P.Set(ID, look, CANDIES) and P.SetMany(ID, { [size] = 21, [border] = 3 }))
        assert(P.Get(ID, look) == CUSTOM and P.Get(ID, border) == 3, flavor .. ": a mixed edit kept Candies")
    end
    do -- An MSUF without a font for nameplates: Custom draws the Suite's own text too, so a size edit selects it.
        local bridge = P.Suite.HostBridge
        local formatter = bridge.NameFormatter
        bridge.NameFormatter = function() end
        assert(P.Set(ID, "enemyLook", CANDIES))
        Row("enemyNameSize").set(21)
        assert(P.Get(ID, "enemyLook") == CUSTOM and Style("enemy").size == 21, flavor .. ": an older MSUF lost the size")
        bridge.NameFormatter = formatter
    end
end
print("PASS nameplate text edits: Candies sizes reach the plate")
