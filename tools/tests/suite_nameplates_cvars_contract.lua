-- Nameplates: the Distance and stacking section and the split unit visibility
-- choices (Catalog/Nameplates.lua, CVars.lua Space and CHOICES). Each setting
-- reaches its Blizzard CVar through the module context, Automatic
-- writes nothing, releasing the context (the module turned off, Runtime.lua)
-- hands every CVar back, the combined minion choices still apply, the target
-- scale and the dimming of other plates stay their own values, and a control
-- whose CVar the client lacks has no place on the page.
function wipe(t) for key in pairs(t) do t[key] = nil end return t end
local root = assert(arg[1])

------------------------------------------------------------------ environment
local live, setCalls, combat = {}, 0, false
C_CVar = {
    GetCVar = function(key) return live[key] end,
    SetCVar = function(key, value) setCalls = setCalls + 1; live[key] = tostring(value) end,
}
local PRD_DISABLED, gameRules = 5, {}
Enum = { GameRule = { PersonalResourceDisplayDisabled = PRD_DISABLED } }
C_GameRules = { IsGameRuleActive = function(rule) return gameRules[rule] == true end }
UnitName = function() return "Tester" end
GetRealmName = function() return "Realm" end

local function Catalog()
    local NS = { Client = { isForever = false, isMainline = true }, Text = function(value) return value end }
    NS.Public = function(value) return value ~= "secret" end
    NS.Finite = function(value) return type(value) == "number" and value == value end
    NS.RGB = function(hex)
        return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
    end
    NS.Safety = { IsForbidden = function(frame) return frame.forbidden == true end }
    NS.InCombat = function() return combat end
    for _, file in ipairs({ "SuiteCatalog", "NameplateStyle", "NameplateDecor", "NameplateExtensions", "NameplateAuraDisplay", "Catalog/Nameplates", "Catalog/NameplateDependencies" }) do
        assert(loadfile(root .. "/MSUF_Suite/Core/" .. file .. ".lua"))("MSUF_Suite", NS)
    end
    return NS, NS.SuiteCatalog.nameplates
end
local NS, spec = Catalog()
local rules = spec.rules

-- The real runtime: its context records, applies and hands back CVars.
NS.Number, NS.PublicText, NS.ReadText, NS.Text = NS.Finite, tostring, tostring, function(value) return value end
NS.Dispatch = function(fn, ...) return fn(...) end
NS.Print, NS.CharacterData, NS.RootDB = function() end, {}, {}
NS.Skin = { Release = function() end }
local S = { catalog = NS.SuiteCatalog, instances = {} }
NS.Suite = S
MSUFSuite = NS
NS.ActionBarTitles = {}
for bar = 1, 12 do NS.ActionBarTitles[bar] = "Action bar " .. bar end
assert(loadfile(root .. "/MSUF_Suite/Core/Bindings.lua"))("MSUF_Suite", NS)
assert(loadfile(root .. "/MSUF_Suite_Modules/Runtime.lua"))("MSUF_Suite_Modules", {})
dofile(root .. "/tools/tests/suite_test_support.lua").NameplateKinds(root, NS)
local private = { NS = NS, Suite = S, Roles = { inInstance = false } }
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Modes.lua"))("MSUF_Suite_Nameplates", private)
assert(loadfile(arg[2] or root .. "/MSUF_Suite_Nameplates/CVars.lua"))("MSUF_Suite_Nameplates", private)
local CVars = private.CVars
local context = S.NewContext("nameplates")
local module = { context = context }

local function Config(overrides)
    local config = {}
    for key, rule in pairs(rules) do config[key] = rule.default end
    for key, value in pairs(overrides or {}) do config[key] = value end
    return config
end
local function Apply(overrides)
    module.config = dofile(root .. "/tools/tests/suite_test_support.lua").NameplateConfig(NS, Config(overrides))
    CVars.Apply(module)
end

-- Blizzard's values of every CVar the new settings write.
local BLIZZARD = {
    nameplateMaxDistance = "60", nameplateOccludedAlphaMult = "0.4", nameplateMinAlpha = "0.6",
    nameplateMinScale = "0.8", nameplateOverlapV = "1.1", nameplateOverlapH = "0.8",
    nameplateOtherTopInset = "0.08", nameplateOtherBottomInset = "0.1", nameplateMotionSpeed = "0.025",
    clampTargetNameplateToScreen = "0", nameplateShowEnemies = "1", nameplateShowFriendlyPlayers = "1",
    nameplateShowSelf = "1", nameplateShowEnemyPets = "1", nameplateShowEnemyGuardians = "0",
    nameplateShowEnemyTotems = "0", nameplateShowFriendlyPlayerPets = "0", nameplateShowFriendlyPlayerGuardians = "0",
    nameplateShowFriendlyPlayerTotems = "0", nameplateShowEnemyMinions = "1", nameplateShowFriendlyPlayerMinions = "0",
    nameplateSelectedScale = "1.1",
    nameplateShowFriendlyNpcs = "1", UnitNameNPC = "0",
}
local function Reset()
    for key in pairs(live) do live[key] = nil end
    for key, value in pairs(BLIZZARD) do live[key] = value end
    for key in pairs(NS.RootDB) do NS.RootDB[key] = nil end
    setCalls = 0
end
local function Same(expected, message)
    for key, value in pairs(expected) do assert(live[key] == value, message .. ": " .. key .. " is " .. tostring(live[key])) end
end

------------------------------------------------------------------ catalog
-- Every new setting starts on Blizzard's value (a number on Blizzard's own
-- value in its unit) and names the CVar it writes in the module's manifest.
local NEW = {
    plateEnemies = { 1, "nameplateShowEnemies" }, plateFriendlyPlayers = { 1, "nameplateShowFriendlyPlayers" },
    plateEnemyPets = { 1, "nameplateShowEnemyPets" },
    plateEnemyGuardians = { 1, "nameplateShowEnemyGuardians" }, plateEnemyTotems = { 1, "nameplateShowEnemyTotems" },
    plateFriendlyPets = { 1, "nameplateShowFriendlyPlayerPets" },
    plateFriendlyGuardians = { 1, "nameplateShowFriendlyPlayerGuardians" },
    plateFriendlyTotems = { 1, "nameplateShowFriendlyPlayerTotems" },
    plateMaxDistanceMode = { 1, "nameplateMaxDistance" }, plateMaxDistance = { 60, "nameplateMaxDistance" },
    plateOccludedMode = { 1, "nameplateOccludedAlphaMult" }, plateOccludedPercent = { 40, "nameplateOccludedAlphaMult" },
    plateFadeDistance = { 1, "nameplateMinAlpha" }, plateShrinkDistance = { 1, "nameplateMinScale" },
    plateSpacingMode = { 1, "nameplateOverlapV" }, plateOverlapV = { 110, "nameplateOverlapV" },
    plateOverlapH = { 80, "nameplateOverlapH" }, plateMotionSpeed = { 1, "nameplateMotionSpeed" },
    plateInsetMode = { 1, "nameplateOtherTopInset" }, plateTopInset = { 8, "nameplateOtherTopInset" },
    plateBottomInset = { 10, "nameplateOtherBottomInset" }, plateClampTarget = { 1, "clampTargetNameplateToScreen" },
}
local manifestSize = 0
for key, expected in pairs(NEW) do
    local rule = assert(rules[key], key .. " is missing from the catalog")
    assert(rule.default == expected[1], key .. " does not start on Blizzard's value")
    assert(rule.cvar == expected[2] and spec.cvars[expected[2]], key .. " does not declare its CVar (Runtime.lua OwnsCVar)")
    for index = 1, 3 do
        assert(not (spec.look.presets[index] and spec.look.presets[index][key]) and not spec.look.visualKeys[key],
            key .. " is a Blizzard option, not part of a look or Quick Setup")
    end
    assert(rule.section == "distance" or rule.section == "visibility",
        key .. " sits outside the Blizzard options sections")
    manifestSize = manifestSize + 1
end
assert(not spec.look.presets[4].plateEnemies and not spec.look.presets[4].plateMaxDistance,
    "Quick Setup applies a Blizzard option")
assert(rules.plateMaxDistance.requiresChoice.key == "plateMaxDistanceMode" and rules.plateMaxDistance.requiresChoice.values[2],
    "the distance number does not wait for Customize")
assert(rules.plateOverlapH.requiresChoice.key == "plateSpacingMode" and rules.plateBottomInset.requiresChoice.key == "plateInsetMode"
    and rules.plateOccludedPercent.requiresChoice.key == "plateOccludedMode", "a Customize number is not gated")
for _, key in ipairs({ "plateFadeDistance", "plateShrinkDistance" }) do
    assert(#rules[key].choices == 5 and rules[key].choices[5] == "Normal", key .. " lost its explicit presets")
end
assert(rules.plateEnemies.sectionTitle == "Visibility" and rules.plateMaxDistance.sectionTitle == "Distance and stacking")

-- The combined minion choices stay what they were.
assert(rules.plateEnemyMinions.label == "Enemy minions (pets, guardians, totems)" and rules.plateEnemyMinions.default == 1
    and #rules.plateEnemyMinions.choices == 3 and not rules.plateEnemyMinions.hidden, "the combined enemy minion choice changed")
assert(rules.plateFriendlyMinions.label == "Friendly player minions" and rules.plateFriendlyMinions.default == 1
    and #rules.plateFriendlyMinions.choices == 3 and not rules.plateFriendlyMinions.hidden, "the combined friendly minion choice changed")
assert(spec.cvars.nameplateShowEnemyMinions and spec.cvars.nameplateShowFriendlyPlayerMinions)

------------------------------------------------------------------ keep writes nothing
Reset()
Apply()
assert(setCalls == 0, "Automatic wrote a CVar")
Same(BLIZZARD, "Automatic changed")
assert(S.CVarBaseline("nameplates", "nameplateShowEnemies", live.nameplateShowEnemies) == "1")

-- Styling does not opt the player into Blizzard visibility. This includes a
-- repeated refresh and a new profile with the default skin switches enabled.
Reset()
live.nameplateShowFriendlyPlayers, live.nameplateShowFriendlyNpcs = "0", "0"
Apply()
Apply({ look = private.Mode.LOOK_BLIZZARD })
assert(live.nameplateShowFriendlyPlayers == "0" and live.nameplateShowFriendlyNpcs == "0",
    "default/Blizzard styling forced native friendly Off to On")
NS.RootDB.suiteRecovery = { ["Realm/Tester"] = { nameplates = {
    nameplateShowFriendlyPlayers = { before = "1", applied = "0" },
    nameplateShowFriendlyNpcs = { before = "1", applied = "0" },
} } }
Apply()
context:Release()
assert(live.nameplateShowFriendlyPlayers == "0" and live.nameplateShowFriendlyNpcs == "0",
    "stale visibility recovery resurrected native friendly nameplates")
Reset()

------------------------------------------------------------------ friendly NPC world names
assert(rules.friendlyNamesOnly.default == 2 and rules.friendlyNPCs.default == 5 and #rules.friendlyNPCs.choices == 5 and rules.friendlyNPCs.choices[5] == "Name only"
    and rules.friendlyNPCs.choices[2] == "Show" and rules.friendlyNPCs.choices[3] == "Hide"
    and spec.cvars.UnitNameNPC, "NPC names-only must preserve the old choices and declare its CVar")
Apply({ friendlyNPCs = 4 })
assert(live.nameplateShowFriendlyNpcs == "0" and live.UnitNameNPC == "1",
    "NPC names-only must hide friendly NPC bars and enable native world names")
Apply({ friendlyNPCs = 2 })
assert(live.nameplateShowFriendlyNpcs == "1" and live.UnitNameNPC == "0", "Show did not restore world names")
Apply({ friendlyNPCs = 4 })
Apply({ friendlyNpcSkinEnabled = false, friendlyNPCs = 4 })
assert(live.nameplateShowFriendlyNpcs == "0" and live.UnitNameNPC == "0", "Hide kept the names-only override")
Apply({ friendlyNPCs = 4 })
Apply()
Same(BLIZZARD, "Keep did not restore NPC display")
combat = true
Apply({ friendlyNPCs = 4 })
Same(BLIZZARD, "NPC names-only wrote during combat")
assert(module.cvarsPending, "NPC display did not defer combat writes")
combat = false
CVars.Apply(module)
assert(live.nameplateShowFriendlyNpcs == "0" and live.UnitNameNPC == "1", "NPC display was not replayed after combat")
context:Release()
Same(BLIZZARD, "disable did not restore NPC names")
live.UnitNameNPC = "1"
Apply({ friendlyNPCs = 4 })
Apply()
assert(live.UnitNameNPC == "1", "Keep lost a previously enabled native name setting")
Reset()

live.nameplateDebuffPadding = "7"
Apply({ auraDebuffPadding = 18 })
assert(live.nameplateDebuffPadding == "18")
Apply({ auraDebuffPadding = -1 })
assert(live.nameplateDebuffPadding == "7")

------------------------------------------------------------------ native NPC preview
do
    -- Inspect the real renderer's helpers without constructing the full menu.
    local function Upvalue(fn, name)
        for index = 1, 60 do
            local key, value = debug.getupvalue(fn, index)
            if key == name then return value end
            if not key then break end
        end
        error("missing preview helper: " .. name)
    end
    local values = Config({ friendlyNPCs = 4, friendlyNamesOnly = 2, friendlyTextEnabled = true })
    local preview = { M = {}, NameplatesPreviewExtras = { SoftTarget = function() end }, Tr = NS.Text, Get = function(_, key) return values[key] end,
        S = { Config = function() return dofile(root .. "/tools/tests/suite_test_support.lua").NameplateConfig(NS, values) end },
        Suite = NS, catalog = NS.SuiteCatalog,
        NameplatesRegistry = { Stored = function(scope, key)
            return NS.NameplateKinds.BitsOf[key] and NS.NameplateKinds.Key(scope, key) or key
        end } }
    preview.PreviewConfig = preview.S.Config
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesEditorLayers.lua"))("Options", preview)
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewState.lua"))("Options", preview)
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewLayout.lua"))("Options", preview)
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreviewDecor.lua"))("Options", preview)
    assert(loadfile(arg[3] or root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesPreview.lua"))("Options", preview)
    local render = Upvalue(Upvalue(preview.BuildNameplatesPreview, "Sample"), "Render")
    local measure, visibility = Upvalue(render, "Metrics"), Upvalue(render, "RenderVisibility")
    local function metrics(editor, sample, previous)
        local state = preview.NameplatesPreviewState
        editor.sceneBars = editor.sceneBars or {}
        state.BeginPaint(editor)
        local result = measure(editor, sample, previous)
        result.view, result.barSettings = state.View(result.scope), state.Bars(editor, result.scope)
        return result
    end
    local raid, details = Upvalue(render, "RenderRaid"), Upvalue(render, "RenderCastAndAuras")
    NamePlateSetupOptions = {}
    NamePlateConstants = { DEBUFF_PADDING_CVAR = "debuffPadding" }
    GetCVarNumberOrDefault = function() return 0 end
    local editor = { scope = "friendlyNpc", friendlyElite = true, LayerOn = function() return true end }
    local function Region()
        local function Noop() end
        return { SetShown = function(self, shown) self.shown = shown end, SetScale = Noop, SetAlpha = Noop, SetFrameLevel = Noop,
            ClearAllPoints = Noop, SetPoint = Noop, SetWidth = Noop, SetSize = Noop, SetTexture = Noop, SetAtlas = Noop,
            SetText = Noop, Hide = Noop, GetHeight = function() return 14 end, GetStringHeight = function() return 14 end }
    end
    local sample = { prefix = "friendly", state = { cast = true }, cell = { GetFrameLevel = function() return 1 end }, bar = Region(), cast = Region(),
        auras = Region(), buffs = Region(), control = Region() }
    for _, key in ipairs({ "raid", "raidTexture", "classificationBase", "classification", "nativeElite",
        "castName", "castTime", "castTimeText", "name", "softTarget", "power" }) do sample[key] = Region() end
    sample.powerBorder = function() end
    for _, forever in ipairs({ false, true }) do
        NS.Client.isForever = forever
        for _, look in ipairs({ 2, 4 }) do
            values.look = look
            editor.scope = "friendlyNpc"
            sample.metrics = {}
            local m = metrics(editor, sample, sample.metrics)
            assert(m.npcWorldName and m.namesOnly and not m.nativeLevel, "NPC world-name preview kept its level or bars")
            visibility(editor, sample, m)
            assert(not sample.bar.shown and not sample.cast.shown and not sample.auras.shown
                and not sample.buffs.shown and not sample.control.shown, "NPC world-name preview kept a plate component")
            for _, marked in ipairs({ false, true }) do
                editor.raidMarked = marked
                raid(editor, sample, m)
                assert(not sample.raid.shown and not sample.classification.shown, "NPC world-name preview kept a native marker")
            end
            editor.softTargetSample = true
            values.softTargetFriend, values.softTargetIconGate = 2, 2
            details(editor, sample, m)
            assert(not sample.softTarget.shown, "NPC world-name preview kept a soft-target icon")
            values.friendlyNPCs = 2
            assert(not metrics(editor, sample, {}).namesOnly, "NPC Show still previews names-only")
            values.friendlyNPCs, sample.prefix = 4, "enemy"
            assert(not metrics(editor, sample, {}).namesOnly, "NPC world names changed the enemy preview")
            sample.prefix, editor.friendlyElite, editor.scope = "friendly", false, "friendly"
            local player = metrics(editor, sample, {})
            assert(player.namesOnly and not player.npcWorldName, "NPC choice changed the friendly player preview")
            editor.friendlyElite = true
        end
    end
    NS.Client.isForever = false

    -- The shared preview uses three independent switches on the same sample.
    values = Config({ look = 4, enemyNpcAuraMode = 2, enemyNpcBuffs = false,
        enemyNpcDebuffs = true, enemyNpcControl = true })
    sample.prefix, editor.friendlyElite = "enemy", false
    visibility(editor, sample, metrics(editor, sample, {}))
    assert(not sample.buffs.shown and sample.auras.shown and sample.control.shown,
        "Buffs hid an unrelated aura row in the shared preview")
    values.enemyNpcBuffs, values.enemyNpcDebuffs, values.enemyNpcControl = true, false, false
    visibility(editor, sample, metrics(editor, sample, {}))
    assert(sample.buffs.shown and not sample.auras.shown and not sample.control.shown,
        "Debuffs or Control effects changed the Buffs row")
    values.friendlyNPCs, values.friendlyNpcDebuffs = 2, 2
    sample.prefix, editor.friendlyElite, editor.scope = "friendly", true, "friendlyNpc"
    visibility(editor, sample, metrics(editor, sample, {}))
    assert(not sample.buffs.shown and sample.auras.shown and not sample.control.shown,
        "Friendly NPCs should only have the native Debuffs row")

    -- Disabling any skin scope keeps Blizzard's native font sizes in the
    -- preview. RenderFonts must return numeric sizes for the edit handles.
    local fonts = Upvalue(render, "RenderFonts")
    preview.StylePreviewFont = function(region, path, size) region.fontSize, region.nativeFont = size, true end
    local originalText = NS.NameplateText
    assert(loadfile(root .. "/MSUF_Suite/Core/NameplateText.lua"))("MSUF_Suite", NS)
    NS.NameplateText.PaintFont = function(region, _, _, size)
        region.fontSize, region.nativeFont = size + 6, false
        return region.fontSize
    end
    NS.NameplateText.Shared = function() end
    local function FontRegion()
        return { GetStringHeight = function(self) return self.fontSize or 14 end, SetShadowColor = function(self, ...) self.shadow = { ... } end,
            SetShadowOffset = function(self, ...) self.shadowOffset = { ... } end,
            SetTextColor = function() end,
            SetHeight = function(self, height) self.height = height end }
    end
    for _, key in ipairs({ "nameText", "castText", "castTimeText", "castTargetText", "value",
        "castName", "castTime", "castTarget", "healthText" }) do sample[key] = FontRegion() end
    for _, forever in ipairs({ false, true }) do
        NS.Client.isForever = forever
        for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
            values = Config({ look = 4 })
            values[NS.NameplateExtensions.SkinKeys[scope]] = false
            editor.scope, editor.friendlyElite = scope, scope == "friendlyNpc"
            local selectedSide = NS.NameplateKinds.Side[scope]
            local otherSide = selectedSide == "enemy" and "friendly" or "enemy"
            sample.prefix = otherSide
            assert(not metrics(editor, sample, {}).skinDisabled, "disabling one type affected the other sample")
            do
                local prefix = selectedSide
                sample.prefix = prefix
                local m = metrics(editor, sample, sample.metrics)
                assert(m.skinDisabled, "disabled scope kept Suite styling in the sample")
                for _ = 1, 5 do fonts(sample, metrics(editor, sample, m)) end
                assert(sample.castTarget.height >= 14 and sample.castTime.height >= 14
                    and sample.healthText.height >= 18, "native font preview lost numeric handle sizes")
                assert(sample.castText.fontSize == 10 * m.vertical,
                    "disabled skin did not use the native cast font size")
                local key = NS.NameplateExtensions.SkinKeys[scope]
                values[key] = true
                fonts(sample, metrics(editor, sample, m))
                assert(not m.skinDisabled and sample.castText.nativeFont == false
                    and sample.castText.fontSize == 10 * m.vertical + 6,
                    "re-enabling a scope retained the native font branch")
                values[key] = false
            end
        end
        values = Config({ enabled = false })
        fonts(sample, metrics(editor, sample, {}))
        assert(sample.castTarget.height >= 14 and sample.healthText.height >= 18,
            "disabled module lost native font preview geometry")
        values = Config({ friendlyNPCs = 4 })
        editor.scope, editor.friendlyElite, sample.prefix = "friendlyNpc", true, "friendly"
        local m = metrics(editor, sample, sample.metrics)
        fonts(sample, m)
        assert(m.npcWorldName and sample.nameText.nativeFont == true and sample.castText.nativeFont == false,
            "native NPC names-only preview lost its native name font or custom cast font")
    end
    NS.Client.isForever = false
    NS.NameplateText = originalText
end

------------------------------------------------------------------ values reach their CVars
local ALL = {
    plateMaxDistanceMode = 2, plateMaxDistance = 80, plateOccludedMode = 2, plateOccludedPercent = 25,
    plateFadeDistance = 4, plateShrinkDistance = 3, plateSpacingMode = 2, plateOverlapV = 150, plateOverlapH = 60,
    plateMotionSpeed = 3, plateInsetMode = 2, plateTopInset = 5, plateBottomInset = 12, plateClampTarget = 2,
    enemySkinEnabled = false, neutralSkinEnabled = false,
    plateEnemyPets = 3, plateEnemyGuardians = 2, plateEnemyTotems = 2,
    plateFriendlyPets = 2, plateFriendlyGuardians = 3, plateFriendlyTotems = 2,
}
local WRITTEN = {
    nameplateMaxDistance = "80", nameplateOccludedAlphaMult = "0.25", nameplateMinAlpha = "0.3", nameplateMinScale = "0.9",
    nameplateOverlapV = "1.5", nameplateOverlapH = "0.6", nameplateMotionSpeed = "0.1",
    nameplateOtherTopInset = "0.05", nameplateOtherBottomInset = "0.12", clampTargetNameplateToScreen = "1",
    nameplateShowEnemies = "0", nameplateShowFriendlyPlayers = "1", nameplateShowSelf = "1",
    nameplateShowEnemyPets = "0", nameplateShowEnemyGuardians = "1", nameplateShowEnemyTotems = "1",
    nameplateShowFriendlyPlayerPets = "1", nameplateShowFriendlyPlayerGuardians = "0", nameplateShowFriendlyPlayerTotems = "1",
}
Reset()
Apply(ALL)
Same(WRITTEN, "a setting did not reach its CVar")
-- Every CVar the new settings write is covered by the table above.
local covered = {}
for key in pairs(WRITTEN) do covered[key] = true end
for _, expected in pairs(NEW) do assert(covered[expected[2]], expected[2] .. " is written by no case of this test") end

-- Customize alone does nothing for a number that stays on Keep, and each
-- preset writes the far-end value of its own CVar.
Reset()
Apply({ plateMaxDistance = 90, plateOccludedPercent = 10, plateOverlapV = 200, plateTopInset = 30 })
assert(setCalls == 0, "a number wrote while its choice stayed on Automatic")
for choice, expected in pairs({ [2] = "1", [3] = "0.8", [4] = "0.3" }) do
    Apply({ plateFadeDistance = choice })
    assert(live.nameplateMinAlpha == expected, "fade preset " .. choice .. " wrote " .. tostring(live.nameplateMinAlpha))
end
for choice, expected in pairs({ [2] = "1", [3] = "0.9", [4] = "0.6" }) do
    Apply({ plateShrinkDistance = choice })
    assert(live.nameplateMinScale == expected, "shrink preset " .. choice .. " wrote " .. tostring(live.nameplateMinScale))
end
for choice, expected in pairs({ [2] = "0.01", [3] = "0.1", [4] = "1" }) do
    Apply({ plateMotionSpeed = choice })
    assert(live.nameplateMotionSpeed == expected, "motion preset " .. choice .. " wrote " .. tostring(live.nameplateMotionSpeed))
end
Apply({ plateClampTarget = 3 })
assert(live.clampTargetNameplateToScreen == "0" and live.nameplateMinAlpha == BLIZZARD.nameplateMinAlpha,
    "off wrote the wrong value, or a setting moved back to Keep kept its old CVar value")

-- A setting moved back to Keep hands its CVar back; the others stay.
Reset()
Apply(ALL)
local moved = {}
for key, value in pairs(ALL) do moved[key] = value end
moved.plateMaxDistanceMode, moved.neutralSkinEnabled = 1, true
Apply(moved)
assert(live.nameplateMaxDistance == "60" and live.nameplateShowEnemies == "1", "enabled neutral plates lost the native hostile lane")
assert(live.nameplateOccludedAlphaMult == "0.25" and live.nameplateShowSelf == "1", "Keep on one setting moved another")

------------------------------------------------------------------ turning the module off
-- Context:Release is what Disable ends with (and Suite.lua Stop repeats it).
Reset()
Apply(ALL)
assert(setCalls > 0)
context:Release()
Same(BLIZZARD, "turning the module off left a CVar changed")
assert(next(NS.RootDB.suiteRecovery or {}) == nil, "a recovery record survived the release")
-- A value the player changed meanwhile is theirs: not overwritten.
Reset()
Apply(ALL)
live.nameplateMaxDistance = "100"
context:Release()
assert(live.nameplateMaxDistance == "100" and live.nameplateMinAlpha == BLIZZARD.nameplateMinAlpha,
    "the release overwrote a CVar the player changed")

------------------------------------------------------------------ the combined minion choices
Reset()
Apply({ plateEnemyMinions = 3 })
assert(live.nameplateShowEnemyMinions == "0" and live.nameplateShowEnemyPets == "1"
    and live.nameplateShowEnemyGuardians == "0" and live.nameplateShowEnemyTotems == "0",
    "the combined enemy minion choice stopped applying, or wrote the separate CVars")
Apply({ plateFriendlyMinions = 2 })
assert(live.nameplateShowFriendlyPlayerMinions == "1" and live.nameplateShowEnemyMinions == "1"
    and live.nameplateShowFriendlyPlayerPets == "0", "the combined friendly minion choice stopped applying")
Apply({ plateEnemyMinions = 3, plateEnemyTotems = 2 })
assert(live.nameplateShowEnemyMinions == "0" and live.nameplateShowEnemyTotems == "1",
    "the combined and the separate choice must both apply")

------------------------------------------------------------------ target scale, dimming and combat
-- The target's own scale and the dimming of other plates are separate values:
-- shrink and fade never write the target scale or the far-end maximums.
Reset()
Apply({ targetScaleEnabled = true, targetScalePercent = 130, plateShrinkDistance = 4, plateFadeDistance = 4,
    selectionDim = 2, selectionDimPercent = 30 })
assert(live.nameplateSelectedScale == "1.3" and live.nameplateMinScale == "0.6" and live.nameplateMinAlpha == "0.3",
    "target scale and shrink fought over a value")
assert(not spec.cvars.nameplateMaxScale and not spec.cvars.nameplateMaxAlpha and not spec.cvars.nameplateSelectedAlpha,
    "the module owns a CVar of the target or the far-end maximum")
Apply({ plateShrinkDistance = 4, plateFadeDistance = 4 })
assert(live.nameplateSelectedScale == BLIZZARD.nameplateSelectedScale, "the target scale stayed after it was switched off")
local overlay = { alpha = 1 }
function overlay:GetAlpha() return self.alpha end
function overlay:SetAlpha(alpha) self.alpha = alpha end
function overlay:CanBeAccessedInContext() return true end
NamePlateHealthBarMixin = { UpdateSelectionBorder = function() end }
hooksecurefunc = function() end
assert(loadfile(root .. "/MSUF_Suite_Nameplates/Selection.lua"))("MSUF_Suite_Nameplates", private)
local calls = setCalls
private.Textures = { HasHealthBackground = function() return false end }
private.Selection.Configure(dofile(root .. "/tools/tests/suite_test_support.lua").NameplateViews(NS,
    Config({ selectionDim = 2, selectionDimPercent = 30, plateFadeDistance = 4, plateShrinkDistance = 4 })))
private.Selection.Apply({ selectedBorder = { SetAlpha = function() end, SetVertexColor = function() end,
        CanBeAccessedInContext = function() return true end },
    deselectedOverlay = overlay, UpdateSelectionBorder = function() end }, true, nil, "enemy")
assert(math.abs(overlay.alpha - 0.3) < 1e-9 and setCalls == calls, "dimming other plates changed or wrote a CVar")

Reset()
combat = true
Apply({ plateMaxDistanceMode = 2 })
assert(setCalls == 0 and module.cvarsPending, "a distance CVar was written in combat")
combat = false
CVars.Apply(module)
assert(live.nameplateMaxDistance == "60" and not module.cvarsPending, "the held-back distance write failed after combat")
Apply({ plateMaxDistanceMode = 2, plateMaxDistance = 70 })
assert(live.nameplateMaxDistance == "70")

------------------------------------------------------------------ a CVar the client lacks
Reset()
live.nameplateMotionSpeed, live.nameplateOverlapH, live.clampTargetNameplateToScreen = nil, nil, nil
Apply(ALL)
assert(live.nameplateMotionSpeed == nil and live.nameplateOverlapH == nil and live.clampTargetNameplateToScreen == nil
    and live.nameplateMaxDistance == "80", "a missing CVar was written, or it stopped the others")
local records = NS.RootDB.suiteRecovery["Realm/Tester"].nameplates
assert(records.nameplateMaxDistance and not records.nameplateMotionSpeed and not records.nameplateOverlapH,
    "a CVar the client lacks left a recovery record")
local limitedNS, lacking = Catalog()
assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/NameplateExtensions.lua"))("MSUF_Suite", limitedNS)
local controls, kept = lacking.getControls(), {}
for _, rule in ipairs(controls) do kept[rule.key] = true end
assert(not kept.plateMotionSpeed and not kept.plateOverlapH and not kept.plateClampTarget,
    "a control for a CVar the client lacks stayed")
assert(kept.plateMaxDistance and kept.enemySkinEnabled and kept.plateFadeDistance and kept.look and kept.enemyNameSize,
    "available controls were dropped")
assert(lacking.controlAvailable(lacking.rules.plateMotionSpeed) == false and lacking.controlAvailable(lacking.rules.look) == true)
assert(not kept.personalResource and not lacking.cvars.nameplateShowSelf,
    "Suite still exposes or claims the personal resource display")

------------------------------------------------------------------ the page
local P, menu = dofile(root .. "/tools/tests/suite_test_support.lua").MenuOptions(root)
local registry = P.NameplatesRegistry
local spec = P.catalog.nameplates
menu.env.C_CVar.GetCVar = function(key) return live[key] end
P.ForgetAvailability()
for _, key in ipairs({ "plateMotionSpeed", "plateOverlapH", "plateClampTarget" }) do
    assert(not spec.controlAvailable(spec.rules[key]), "a missing client CVar was offered: " .. key)
end
for _, key in ipairs({ "plateMaxDistance", "plateFadeDistance", "plateTopInset" }) do
    local setting, rule = assert(registry.Setting(key)), assert(spec.rules[key])
    assert(spec.controlAvailable(rule) and setting.editor == "overlay:stackingDistance", key .. " lacks its distance editor")
end
for _, key in ipairs({ "plateEnemyPets", "plateFriendlyTotems", "plateEnemyMinions", "plateFriendlyMinions",
    "enemyNpcWorldVisible", "enemyPlayerCastVisibility", "friendlyPlayerPvPVisible", "enemyHideInCombat", "enemyShowWhenInjured" }) do
    local setting = assert(registry.Setting(key))
    assert(setting.editor == "overlay:visibilityRules", key .. " is absent from the editable visibility rules")
end
assert(registry.Setting("plateShowAll").basics and not spec.controlAvailable(spec.rules.plateEnemies)
    and not spec.controlAvailable(spec.rules.plateFriendlyPlayers), "native display choices were duplicated")
for key in pairs(NEW) do
    local rule = spec.rules[key]
    if rule and spec.controlAvailable(rule) then
        local part, group = registry.HomeOf(key)
        assert(part and group and P.NameplateSearchTarget(rule) == registry.SectionId(part, group),
            key .. " has no unique editor and search destination")
    end
end

-- The health text and the rarity icon share one array CVar. After a reload it still holds the Suite's flags while the
-- module starts new: Keep means the flag under them, for either control.
do
    local before = module
    local function Reloaded(native, chosen, kept)
        Reset()
        live.nameplateInfoDisplay = string.char(1, 64 + native)
        for _ = 1, 2 do
            module = { context = S.NewContext("nameplates") }
            Apply(chosen)
        end
        if kept.offline then module = { context = S.NewContext("nameplates") } end
        Apply(kept)
        return live.nameplateInfoDisplay:byte(2) - 64
    end
    assert(Reloaded(4, { enemyTextMode = 4, enemyRarityIcon = 3 }, { enemyTextMode = 4, enemyRarityIcon = 1 }) == 7,
        "Keep after a reload left Blizzard's rarity icon hidden")
    assert(Reloaded(0, { enemyTextMode = 4, enemyRarityIcon = 2 }, { enemyTextMode = 4, enemyRarityIcon = 1 }) == 3,
        "Keep after a reload left Blizzard's rarity icon shown")
    assert(Reloaded(2, { enemyTextMode = 4, enemyRarityIcon = 3 }, { enemyTextMode = 1, enemyRarityIcon = 3, offline = true }) == 2,
        "a profile that keeps Blizzard's health text got the text of the profile before it")
    module = before
end

-- Stacking and the simplified plates are flags of one array CVar each. A flag left on Keep is the player's: ticking it
-- in Blizzard's options while the Suite sets another flag stays, also after a reload and once every flag is on Keep.
do
    local before = module
    local QUIET = { enemyTextMode = 1, friendlyNamesOnly = 1, friendlyNPCs = 1 }
    local function Check(key, chosen, native, ticked)
        local function Mask() return (live[key]:byte(2) or 64) - 64 end
        local function Pass(values, size)
            local settings = { enemyNameSize = size }
            for _, source in ipairs({ QUIET, values }) do for name, value in pairs(source) do settings[name] = value end end
            Apply(settings)
            return Mask()
        end
        Reset()
        live[key] = string.char(1, 64 + native)
        module = { context = S.NewContext("nameplates") }
        assert(Pass(chosen) == native + 1 and Pass({}) == native, key .. " did not hand its flags back without an edit")
        Pass(chosen)
        live[key] = string.char(1, 64 + ticked)
        assert(Pass(chosen, 14) == ticked, key .. " lost the flags the player ticked in Blizzard's options")
        assert(Pass(chosen, 15) == ticked, key .. " lost the ticked flags at the refresh after it")
        module = { context = S.NewContext("nameplates") }
        assert(Pass(chosen) == ticked, key .. " lost the ticked flags after a reload")
        assert(Pass({}) == ticked, key .. " did not leave Blizzard's options alone on Keep")
    end
    Check("nameplateStackingTypes", { plateStackEnemy = 2 }, 0, 3)
    Check("nameplateStackingTypes", { plateStackEnemy = 2 }, 2, 1)
    Check("nameplateSimplifiedTypes", { plateSimpleMinion = 2 }, 8, 7)
    module = before
end

-- The control left on Keep belongs to the player here too: a change in Blizzard's options outlasts every later refresh,
-- a reload and the way back to Keep.
do
    local before = module
    local function Now() return live.nameplateInfoDisplay:byte(2) - 64 end
    local function Check(chosen, native, applied, edited, message)
        Reset()
        live.nameplateInfoDisplay = string.char(1, 64 + native)
        module = { context = S.NewContext("nameplates") }
        Apply(chosen)
        assert(Now() == applied, "the fixture did not start on the Suite's flags")
        live.nameplateInfoDisplay = string.char(1, 64 + edited)
        for pass = 1, 2 do
            Apply(chosen)
            assert(Now() == edited, message .. " was undone by refresh " .. pass)
        end
        module = { context = S.NewContext("nameplates") }
        Apply(chosen)
        assert(Now() == edited, message .. " was undone after a reload")
        Apply({ enemyTextMode = 1, enemyRarityIcon = 1 })
        assert(Now() == edited, message .. " was undone by Keep")
    end
    Check({ enemyTextMode = 4, enemyRarityIcon = 1 }, 4, 7, 3, "hiding the rarity icon in Blizzard's options")
    Check({ enemyTextMode = 4, enemyRarityIcon = 1 }, 0, 3, 7, "showing the rarity icon in Blizzard's options")
    Check({ enemyTextMode = 1, enemyRarityIcon = 3 }, 5, 1, 3, "changing the health text in Blizzard's options")
    module = before
end

print("Suite nameplates: distance, fade, stacking and unit visibility CVars, Keep, release, combined minions and missing CVars passed")
