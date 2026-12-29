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

    -- 2. A type's own nameplate size scales its texts. An inherited size (0) starts from the setting that draws what is
    -- shown, so the first pixel of a grip or the first step of the field is one step, not the whole scale again.
    local KEEP, SMALL, LARGE, HUGE = 1, 2, 4, 6
    local INHERITED = {
        { "friendly", "HealthText", "value" }, { "friendly", "CastTime", "castTimeText" },
        { "enemy", "CastTime", "castTimeText" }, { "enemy", "Level", "levelText" },
    }
    local HEALTH_BARS = 4 -- friendlyNamesOnly
    assert(P.SetMany(ID, { enemyLook = CUSTOM, friendlyLook = CUSTOM, friendlyNamesOnly = HEALTH_BARS, enemyLevelEnabled = true }))
    for _, plate in ipairs({ KEEP, SMALL, LARGE, HUGE }) do
        assert(P.SetMany(ID, { enemyPlateSize = plate, friendlyPlateSize = plate }))
        for _, how in ipairs({ "grip", "field" }) do
            for _, text in ipairs(INHERITED) do
                local scope, element, label = unpack(text)
                local handle = Open(scope, element)
                local key = Size.Keys(handle)
                local what = ("%s: %s %s, nameplate size %d, %s"):format(flavor, scope, element, plate, how)
                assert(key and P.Get(ID, key) == 0, what .. ": the size is not inherited")
                local function Drawn()
                    ui:Paint()
                    local region = ui.samplesByPrefix[ui.sampleKind][label]
                    return element == "Level" and region.textHeight or (select(2, region:GetFont()))
                end
                if element == "Level" then
                    -- The font object's own size, whatever SetTextHeight draws.
                    ui.samplesByPrefix.enemy.levelText.GetFont = function() return "font", 10, "" end
                end
                local before = Drawn()
                if how == "grip" then
                    local spec = P.NameplatesEditorGeometry.Spec(ui, handle)
                    spec.write((spec.clamp(spec.read() + 1, nil, true, 0)))
                else
                    local field = ui.sizeBar.fields[key]
                    field.data.set(field.data.get() + 1)
                end
                local after = Drawn()
                assert(after >= before and after - before <= 2, ("%s: one step took the text from %s to %s (stored %s)")
                    :format(what, before, after, P.Get(ID, key)))
                assert(P.Set(ID, key, 0))
            end
        end
    end
    assert(P.SetMany(ID, { enemyPlateSize = KEEP, friendlyPlateSize = KEEP }))

    -- 3. MSUF's Fonts > Nameplates has no effect on Candies, so the Suite's own text settings are open there, and an
    -- edit stays on Candies: Custom would draw MSUF's font instead. Any other look keeps them locked.
    local FONT = "Interface\\AddOns\\Test\\Own.ttf"
    local EDITS = {
        { "enemyNameFont", FONT, function(style) return style.font == FONT end },
        { "enemyTextOutline", 2, function(style) return style.flags == "THICKOUTLINE" end },
        { "enemyTextShadow", "toggle", function(style, value) return style.shadow == value end },
        { "enemyTextEnabled", "toggle", function(style, value) return style.enabled == value end },
        { "enemyCastFont", FONT, function(style) return style.font == FONT end, true },
        { "enemyNameNoEllipsis", "toggle", function() return true end },
    }
    for _, scope in ipairs({ "enemy", "friendlyNpc" }) do
        local look = Key(scope, "look")
        assert(P.Set(ID, look, CUSTOM))
        local locked, lockReason = Enabled(Key(scope, Kinds.Side[scope] .. "NameFont"))
        assert(not locked and lockReason:find("Fonts > Nameplates", 1, true), "Custom opened a font setting MSUF owns")
        assert(P.Set(ID, look, CANDIES))
        for _, edit in ipairs(EDITS) do
            local legacy, value, Drawn, cast = unpack(edit)
            local key = Key(scope, Kinds.Side[scope] .. legacy:sub(6))
            local what = ("%s: %s on Candies"):format(flavor, key)
            local enabled, reason = Enabled(key)
            assert(enabled or not tostring(reason):find("Fonts > Nameplates", 1, true), what .. ": " .. tostring(reason))
            local before = P.Get(ID, key)
            if value == "toggle" then value = not before end
            Row(key).set(value)
            assert(P.Get(ID, key) == value and P.Get(ID, look) == CANDIES, what .. ": the edit left Candies")
            assert(Drawn(Style(scope, cast), value), what .. ": the edit has no effect on the plate")
            assert(mw.M.Undo() and P.Get(ID, key) == before and P.Get(ID, look) == CANDIES, what .. ": Undo did not take it back")
        end
        -- The setting that chooses between the Suite's text and MSUF's does nothing on Candies: it says so.
        local open, why = Enabled(Key(scope, "nameTextUseCustomSettings"))
        assert(not open and why == P.Tr("Candies always uses its own text settings."), tostring(why))
    end
    -- The switch of the cast text opens its rows on Candies, and a size edit after a font edit keeps the font.
    for _, scope in ipairs(Kinds.List) do
        local side, look = Kinds.Side[scope], Key(scope, "look")
        local function Text(name) return Key(scope, side .. name) end
        assert(P.Set(ID, look, CUSTOM))
        local open, why = Enabled(Text("CastTextEnabled"))
        assert(open, ("%s: %s is locked on Custom: %s"):format(flavor, Text("CastTextEnabled"), tostring(why)))
        assert(P.Set(ID, look, CANDIES))
        for _, on in ipairs({ false, true }) do
            Row(Text("CastTextEnabled")).set(on)
            assert(P.Get(ID, Text("CastTextEnabled")) == on and P.Get(ID, look) == CANDIES,
                ("%s: %s %s left Candies"):format(flavor, Text("CastTextEnabled"), tostring(on)))
        end
        for _, name in ipairs({ "CastOutline", "CastTextShadow", "CastCustomFont" }) do
            open, why = Enabled(Text(name))
            assert(open, ("%s: %s stays locked with the cast text on: %s"):format(flavor, Text(name), tostring(why)))
        end
        local shadow = not P.Get(ID, Text("CastTextShadow"))
        Row(Text("CastOutline")).set(2)
        Row(Text("CastTextShadow")).set(shadow)
        local cast = Style(scope, true)
        assert(cast.enabled and cast.flags == "THICKOUTLINE" and cast.shadow == shadow, ("%s: %s cast text is not drawn as set"):format(flavor, scope))
        Row(Text("NameFont")).set(FONT)
        Row(Text("NameSize")).set(18)
        local name = Style(scope)
        assert(name.font == FONT and name.size == 18 and P.Get(ID, look) == CANDIES, ("%s: %s lost its font with the size edit"):format(flavor, scope))
    end
end
print("PASS nameplate text edits: Candies sizes and fonts reach the plate, an inherited size grows by one step")
