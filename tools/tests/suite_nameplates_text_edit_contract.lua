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
    local Text, Kinds = P.Suite.NameplateText, P.Suite.NameplateKinds
    P.S.Config(ID).enabled = true
    local function Key(scope, legacy) return P.NameplatesRegistry.Stored(scope, legacy) end
    local function Row(key) return P.RuleRow("suite_nameplates", ID, P.catalog[ID].rules[key]) end
    local function Enabled(key) return P.RuleEnabled(ID, P.catalog[ID].rules[key], nil, true) end
    local function ShadowRows(prefix, expected)
        for _, suffix in ipairs({ "Shadow", "ShadowOpacity", "ShadowDistance" }) do
            local key = prefix .. suffix
            local rule = assert(P.catalog[ID].rules[key], key)
            for _, global in ipairs({ false, true }) do
                local enabled, reason = P.RuleEnabled(ID, rule, nil, true, global)
                -- With explicit Slug, the switch opens the renderer chooser.
                -- Opacity and distance remain unavailable until it commits.
                local choose = suffix == "Shadow" and P.Get(ID, prefix .. "Rendering") == 3
                    and P.RuleEnabled(ID, P.catalog[ID].rules[prefix .. "Rendering"], nil, false, global)
                assert(enabled == (expected or choose), ("%s: %s (%s) expected %s, got %s"):format(flavor, key,
                    global and "Global Font" or "Nameplates", tostring(expected or choose), tostring(reason or enabled)))
            end
        end
    end
    local function PowerRows(scope)
        if Kinds.Side[scope] ~= "enemy" then
            assert(not P.catalog[ID].rules[scope .. "PowerTextShadow"], scope .. " has no resource text")
            return
        end
        local c, look, prefix, power = P.S.Config(ID), Kinds.Key(scope, "look"), scope .. "PowerText", scope .. "PowerEnabled"
        local visible, shadow, mode = prefix .. "Visible", prefix .. "Shadow", prefix .. "Rendering"
        local savedLook, on, shown, value, renderer = c[look], c[power], c[visible], c[shadow], c[mode]
        c[power], c[visible], c[shadow], c[mode] = true, true, true, 1
        for _, choice in ipairs({ 1, 2, 3, 4 }) do
            c[look] = choice
            ShadowRows(prefix, choice ~= 2)
        end
        c[look], c[mode] = 1, 3
        ShadowRows(prefix, false)
        c[look], c[power], c[visible], c[shadow], c[mode] = savedLook, on, shown, value, renderer
    end
    -- Global Font opens without the optional inspector. Both entry paths
    -- must expose the same keys, without crossing plate types.
    local cold, initialRegistry = {}, rawget(P, "NameplatesRegistry")
    for _, scope in ipairs(Kinds.List) do
        PowerRows(scope)
        for _, part in ipairs({ "Name", "HealthText", "Cast", "Aura" }) do
            P.NameplateFonts.EachTextColor(scope, part, function(key)
                assert(not cold[key] and (Kinds.KindOf(key) == scope or key == "focusReminderColor" and scope == "enemy"),
                    "wrong or duplicate cold color " .. scope .. " / " .. key)
                cold[key] = part
            end)
        end
    end
    assert(rawget(P, "NameplatesRegistry") == initialRegistry, "listing text settings forced the plate editor to load")
    assert(mw.M.SelectPage("suite_nameplates"))
    mw:RunTimers(1000)
    local ui, Size = P.NameplatesWorkspace.ui.preview, P.NameplatesSize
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
    -- edit stays on Candies. The other skinned looks inherit until a role is edited.
    local FONT, FILE = "MapkoSkin - Expressway Semibold", "Interface\\AddOns\\MSUF_Suite_Skin\\Media\\Fonts\\Expressway SemiBold.ttf"
    local media = assert(P.Suite.SharedMedia(), "missing SharedMedia")
    assert(media:Register("font", FONT, FILE))
    -- Stock 5.1 xpcall drops CallbackHandler's extra arguments. Deliver the
    -- same registration to Core's listener as in blizzard_preset_texture_smoke.
    local onRegistered = assert(media.callbacks.events.LibSharedMedia_Registered[mw.core.LSMCallbackOwner])
    onRegistered("LibSharedMedia_Registered", "font", FONT)
    assert(media:Fetch("font", FONT, true) == FILE, flavor .. ": missing registered Suite font")
    assert(P.Suite.NameplateStyle.Font(FONT) == FILE, flavor .. ": SharedMedia key did not resolve to its registered file")
    assert(P.Suite.NameplateStyle.Font(FILE) == FILE, flavor .. ": registered Suite font path was rejected")
    assert(P.Suite.NameplateStyle.Font("Interface\\AddOns\\Test\\Own.ttf") == P.Suite.GlobalFontPath(),
        flavor .. ": unknown imported file bypassed the global fallback")
    local EDITS = {
        { "enemyNameFont", FONT, function(style) return style.font == FILE end },
        { "enemyTextOutline", 2, function(style) return style.flags == "THICKOUTLINE" end },
        { "enemyTextShadow", "toggle", function(style, value) return style.shadow == value end },
        { "enemyTextEnabled", "toggle", function(style, value) return style.enabled == value end },
        { "enemyCastFont", FONT, function(style) return style.font == FILE end, true },
        { "enemyNameNoEllipsis", "toggle", function() return true end },
    }
    for _, scope in ipairs({ "enemy", "friendlyNpc" }) do
        local look = Key(scope, "look")
        assert(P.Set(ID, look, CUSTOM))
        local face = Key(scope, Kinds.Side[scope] .. "NameFont")
        assert(Enabled(face) and not P.LinkedText.Find(ID, face):Own(), "Custom should allow a first font edit")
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
        assert(name.font == FILE and name.size == 18 and P.Get(ID, look) == CANDIES, ("%s: %s lost its font with the size edit"):format(flavor, scope))
        for _, castText in ipairs({ false, true }) do
            local base = castText and "CastText" or "Text"
            assert(P.catalog[ID].rules[Text(base .. "Rendering")], scope .. " missing plate rendering selector")
            Row(Text(base .. "Rendering")).set(2)
            Row(Text(base .. "Shadow")).set(true)
            Row(Text(base .. "ShadowOpacity")).set(55)
            Row(Text(base .. "ShadowDistance")).set(2)
            local effect = Style(scope, castText)
            assert(effect.flags:find("MONOCHROME", 1, true) and effect.shadow and effect.shadowAlpha == .55
                and effect.shadowX == 2 and effect.shadowY == -2 and P.Get(ID, look) == CANDIES, scope .. " lost its local shadow")
            Row(Text(base .. "Rendering")).set(3)
            effect = Style(scope, castText)
            assert(effect.flags:find("SLUG", 1, true) and not effect.shadow and Enabled(Text(base .. "Shadow"))
                and not Row(Text(base .. "Shadow")).get()
                and P.Get(ID, Text(base .. "Shadow")), scope .. " Slug lost the stored shadow or drew it")
            local cfg, prefix = P.S.Config(ID), scope .. base
            ShadowRows(prefix, false)
            local outline, rendering = Text(castText and "CastOutline" or "TextOutline"), prefix .. "Rendering"
            local oldOutline, oldRendering = cfg[outline], cfg[rendering]
            -- Legacy outlines retain the previous shadow contract. Only the
            -- new, explicit Slug renderer suppresses the stored shadow.
            for _, choice in ipairs({ 4, 5, 10, 11, 12, 13 }) do
                cfg[outline], cfg[rendering] = choice, 4
                effect = Style(scope, castText)
                assert(effect.flags:find("SLUG", 1, true) and effect.shadow and effect.shadowAlpha == .55 and effect.shadowX == 2,
                    prefix .. " changed a legacy shadow")
                ShadowRows(prefix, true)
            end
            cfg[rendering] = nil
            assert(Style(scope, castText).shadow, prefix .. " changed an older profile without rendering")
            ShadowRows(prefix, true)
            cfg[rendering] = 3
            assert(not Style(scope, castText).shadow and cfg[prefix .. "Shadow"], prefix .. " explicit Slug changed the saved shadow")
            ShadowRows(prefix, false)
            cfg[rendering] = 1
            local smooth = Style(scope, castText)
            assert(smooth.shadow and smooth.shadowAlpha == .55 and smooth.shadowX == 2, prefix .. " lost the saved shadow")
            ShadowRows(prefix, true)
            cfg[outline], cfg[rendering] = oldOutline, oldRendering
        end
        PowerRows(scope)
        local colors, switches = {}, {}
        for _, part in ipairs({ "Name", "HealthText", "Cast", "Aura" }) do
            P.NameplateFonts.EachTextColor(scope, part, function(key, switch)
                local _, bits = P.NameplatesRegistry.Setting(key)
                local bit = Kinds.Bit[scope]
                assert(bits and bits % (2 * bit) >= bit and not colors[key], "wrong or duplicate inspector color " .. key)
                assert(cold[key] == part, "cold and warm colors differ for " .. key)
                cold[key] = nil
                assert(not switch or P.NameplatesRegistry.Setting(switch), "unreachable plate color switch " .. key)
                colors[key], switches[key] = part, switch
            end)
        end
        assert(colors[scope .. "AuraTimeColor"] == "Aura" and colors[scope .. "AuraStackColor"] == "Aura")
        assert(colors[scope .. "RangeTextColor"] == "Name" and colors[scope .. "InterruptTextColor"] == "Cast")
        assert(colors[scope .. "ExtraTextTargetColor"] == "Name", "missing status color for " .. scope)
        assert((colors[side .. "StatusRaceColor"] ~= nil) == (scope == side), "wrong race color on " .. scope)
        assert((colors[scope .. "ExtraTextForcesColor"] ~= nil) == (scope == "enemy"), "unsupported forces color on " .. scope)
        for _, key in ipairs({ "HealthText", "CastText", "CastTime", "CastTarget", "LevelText" }) do
            local color = Text(key .. "Color")
            local part = key == "HealthText" and "HealthText" or key:sub(1, 4) == "Cast" and "Cast" or "Name"
            assert(colors[color] == part and switches[color] == color .. "Enabled",
                "Global Font and the plate inspector disagree on " .. color)
            assert(P.SetMany(ID, { [color] = "ff0080", [color .. "Enabled"] = true }))
            Kinds.Resolve(P.S.Config(ID))
            local tint = P.Suite.NameplateText.Tint(Kinds.Views[scope], side .. key)
            assert(tint and tint.r == 1 and tint.g == 0 and math.abs(tint.b - 128 / 255) < .001, scope .. " " .. key)
            assert(P.Get(ID, look) == CANDIES, color .. " unexpectedly changed the plate look")
        end
        for _, base in ipairs({ "AuraText", "LabelText", (side == "enemy" and "PowerText" or nil) }) do
            for _, suffix in ipairs({ "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }) do
                local key = scope .. base .. suffix
                assert(P.catalog[ID].rules[key] and Row(key), "missing text style row " .. key)
            end
        end
    end
    assert(not next(cold), "only visible before opening the inspector: " .. tostring(next(cold)))
    -- A first edit through either menu changes only the selected role. Its
    -- parent still supplies all siblings, the sizes and the name colors.
    for _, scope in ipairs(Kinds.List) do
        local side, look = Kinds.Side[scope], Key(scope, "look")
        assert(P.Set(ID, look, CUSTOM))
        local function Styles()
            Kinds.Resolve(P.S.Config(ID))
            local view = Kinds.Views[scope]
            local shared = assert(Text.Shared(view))
            local name = Text.FontStyle(view, side, shared)
            local standalone, compiled = Text.Compile(view, side, scope), Text.Compile(view, side, scope, { [scope] = shared })
            assert(standalone.enabled == compiled.enabled and standalone.max == compiled.max
                and standalone.hideRealm == compiled.hideRealm, scope .. " preview and runtime disagreed on name limits")
            return { Name = name, HealthText = Text.HealthStyle(view, side, shared, name),
                Cast = Text.FontStyle(view, side .. "Cast", shared), names = compiled }
        end
        local roles = { "Name", "HealthText", "Cast" }
        for _, part in ipairs(roles) do
            local face = scope .. part .. "Font"
            local link = assert(P.LinkedText.Find(ID, face), face)
            local before = Styles()
            local gate = scope .. part .. "StyleOverride"
            assert(link.gate == gate and not link:Own() and Enabled(face), face .. " did not start linked")
            local global = assert(P.RuleRow("opt_fonts", ID, P.catalog[ID].rules[face]))
            local draft = assert(global.previewValues(FONT))
            assert(draft[gate] and not link:Own() and draft[face] == FONT, face .. " preview committed a change")
            global.set(FONT)
            local changed = Styles()
            assert(link:Own() and Row(face).get() == FONT and changed[part].font == FILE and P.Get(ID, look) == CUSTOM,
                face .. " was not applied or the inspector disagrees")
            for _, other in ipairs(roles) do
                assert((part == other or changed[other].font == before[other].font)
                    and changed[other].flags == before[other].flags, face .. " also changed " .. other)
            end
            assert(mw.M.Undo() and not link:Own(), face .. " undo left the role detached")
            local prefix = scope .. (part == "Name" and "Text" or part == "Cast" and "CastText" or "HealthText")
            Row(prefix .. "Rendering").set(2)
            Row(scope .. (part == "Cast" and "CastOutline" or part == "Name" and "TextOutline" or "HealthTextOutline"))
                .set(part == "HealthText" and 3 or 2)
            Row(prefix .. "Shadow").set(true)
            Row(prefix .. "ShadowOpacity").set(45)
            Row(prefix .. "ShadowDistance").set(2)
            local edited = Styles()[part]
            assert(edited.flags:find("THICKOUTLINE", 1, true) and edited.flags:find("MONOCHROME", 1, true)
                and edited.shadow and edited.shadowAlpha == .45 and edited.shadowX == 2, face .. " ignored its style")
            if part ~= "HealthText" then
                assert(P.SetMany(ID, { [link.outline] = 4, [link.rendering] = 4 }))
                local legacy = Styles()[part]
                assert(Row(link.outline).values[4] and Row(link.rendering).values[4]
                    and legacy.flags == "OUTLINE,SLUG" and legacy.shadow, face .. " hid the saved combined outline")
            end
            Row(gate).set(false)
            local reset = Styles()[part]
            assert(not link:Own() and reset.font == before[part].font and reset.flags == before[part].flags
                and reset.shadow == before[part].shadow, face .. " did not relink")
        end
        local parent = Styles().names
        local mode, max = scope .. "NameFormat", scope .. "NameMaxChars"
        local names = assert(P.LinkedText.Find(ID, mode))
        Row(mode).set(2)
        Row(max).set(17)
        local edited = Styles().names
        assert(edited.enabled and edited.max == 17 and names:Own() and P.NameplateFonts.UsesSharedFont(scope, "Name"),
            scope .. " name shortening changed its font or failed to take effect")
        for alias = 3, 4 do
            assert(P.Set(ID, mode, alias))
            assert(names:Get(mode) == alias - 2 and Row(mode).get() == names:Get(mode) and P.Get(ID, mode) == alias,
                scope .. " lost a saved name format or displayed different choices in the two menus")
        end
        Row(mode).set(1)
        assert(not Styles().names.enabled and not Enabled(max), scope .. " left the width active for full names")
        Row(names.gate).set(false)
        local inherited = Styles().names
        assert(not names:Own() and inherited.enabled == parent.enabled and inherited.max == parent.max,
            scope .. " did not restore the shared name width")
        assert(P.NameplateFonts.UsesSharedNames(scope))
        assert(P.Set(ID, look, Kinds.LOOK_BLIZZARD))
        assert(not P.NameplateFonts.UsesSharedNames(scope), scope .. " left shared shortening active on Blizzard plates")
        assert(P.Set(ID, look, CUSTOM))
    end
    local rendering = assert(P.NameplateFonts.HostRows()[3], "missing shared rendering row")
    assert(rendering.set(2) and rendering.get() == 2, "sharp rendering did not reach the shared nameplate owner")
    assert(rendering.set(3) and rendering.get() == 3, "Slug did not clear sharp rendering")
end
print("PASS nameplate text edits: Candies sizes and fonts reach the plate, an inherited size grows by one step")
