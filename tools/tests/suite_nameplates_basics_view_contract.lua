-- Real-host Basics view of the Nameplates page (pattern v2; replaces the
-- accordion-era view with its Basics strip, geometry critic A4): the
-- inspector's Basics tab is built from the registry's basics flags
-- (EditorInspector BasicsRules), at most eight rows, never a preview-edited
-- setting (X/Y, size, text size and layer are edited in the preview: one
-- geometry summary line instead), line thickness as a number field without a
-- slider, and no second search identity. The element rules it shares with the
-- editor stay checked: Bars override proxies, elite presence, status texts as
-- element rows, NPC colors and MSUF's nameplate font.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function InstallLineMethods(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallLineMethods })
local env, M, world = mw.env, mw.M, mw.world
local methods = world.widgets.Methods
methods.SetTextHeight = function(self, value) self.textHeight = value end
methods.GetUnboundedStringWidth = methods.GetUnboundedStringWidth or function(self) return self:GetStringWidth() end
methods.SetPointsOffset = function(self, x, y) self.pointsOffset = { x, y } end
methods.ClearTextureSlice = function() end
methods.CreateMaskTexture = function(self) return self:CreateTexture() end
methods.AddMaskTexture = function(self, mask) self.testMask = mask end
methods.RemoveMaskTexture = function(self) self.testMask = nil end
methods.SetVertexOffset = function() end
methods.SetGradient = function(self, axis) self.gradientAxis = axis end
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
env.InCombatLockdown, env.UnitAffectingCombat = function() return false end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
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
            local ok, message = world:LoadFile(root .. "/" .. addon .. "/" .. line:gsub("\\", "/"), addon, namespace)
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
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)
-- The Basics view is the one of a page without homes: Nameplates opens its homes (suite_nameplates_homes_contract.lua),
-- so this checks the Basics engine on the Nameplates registry with its homes turned off.
P.EditorShell.Module("nameplates").spec.homes = nil

local function Walk(frame, visit, depth)
    depth = depth or 0
    if depth > 30 or not frame or not frame.GetChildren then return end
    visit(frame)
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, visit, depth + 1) end
end

local ID, Bridge = "nameplates", P.Suite.HostBridge
local rules = P.catalog[ID].rules
assert(P.SetMany(ID, { enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4, enemy = true, friendly = true }))
assert(M.SelectPage("suite_nameplates"))
mw:RunTimers(1000)
local Nav, Registry, Inspector = P.NameplatesNav, P.NameplatesRegistry, P.NameplatesInspector
local preview = assert(Nav.ui, "the Nameplates page has no editor")
local inspector = assert(preview.inspector, "the editor has no inspector")
inspector:ClearAllPoints()
inspector:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 0, 0)
inspector:SetSize(Inspector.WIDTH, 700)
inspector.clip:SetSize(Inspector.WIDTH - 2, 580)
inspector:Show()
Inspector.Refresh(preview, true)

-- Every legacy name and stored key must agree with the runtime while the
-- preview and look cards leave the live plates completely alone.
do
    local state, kinds, config = P.NameplatesPreviewState, P.Suite.NameplateKinds, P.S.Config(ID)
    kinds.Resolve(config)
    local resolve, calls = kinds.Resolve, 0
    kinds.Resolve = function(...) calls = calls + 1 return resolve(...) end
    state.BeginPaint(preview)
    for scope, reference in pairs(kinds.Views) do
        local view = state.View(scope)
        for key, value in pairs(reference) do assert(view[key] == value, scope .. " preview differs at " .. key) end
    end
    local enemy = state.View("enemy")
    local saved, card, nested
    saved = enemy.look
    config.enemyLook = 2
    assert(enemy.look == saved, "an unpainted edit changed the visible sample")
    config.enemyLook = saved
    state.PaintWith({ enemyLook = 2, enemy = false }, function()
        card = enemy.look == 2 and enemy.enemy == false and enemy.neutralLook == nil and kinds.Views.enemy.look == saved
        state.PaintWith({ enemyLook = 1 }, function() nested = enemy.look == 1 and enemy.enemy == nil end)
        card = card and enemy.look == 2
    end)
    state.EndPaint()
    kinds.Resolve = resolve
    assert(calls == 0, "a preview repaint rebuilt the live plate views")
    assert(card and nested and enemy.look == saved, "look card leaked settings or lost a sparse override")
    local previewConfig = P.PreviewConfig
    P.PreviewConfig = function(id, stage)
        assert(id == ID and stage == preview.stage)
        return { enemyLook = 2, enemy = false }
    end
    state.BeginPaint(preview)
    assert(enemy.look == 2 and enemy.enemy == false and kinds.Views.enemy.look == saved, "dropdown preview reached live plates")
    state.EndPaint()
    P.PreviewConfig = previewConfig
    assert(enemy.look == saved and config.enemyLook == saved, "dropdown preview escaped its paint")

    -- The inspector refreshes its gates before the preview paints again.
    local previous, override = config.enemyHighlightAggro, config.enemyHighlightAggroOverride
    for _, on in ipairs({ true, false }) do
        assert(P.SetMany(ID, { enemyHighlightAggro = on, enemyHighlightAggroOverride = true }))
        assert(P.Suite.NameplateStyle.AggroHighlightEnabled(enemy) == on, "Aggro color gate used the previous edit")
    end
    assert(P.SetMany(ID, { enemyHighlightAggro = previous, enemyHighlightAggroOverride = override }))
    mw:RunTimers(1000)
end

-- 8.0 supplies the split threshold. Older hosts use the 12-row default.
local basicLimit = P.HM.EditorShell and P.HM.EditorShell.BasicLimit or 12
local AllSettings, mod = P.NameplatesAllSettings, P.EditorShell.Module(ID)
local function Page(partKey, kind)
    Nav.SelectPart(partKey, { kind = kind, tab = "basics" })
    if inspector.basicsTab:IsShown() then return inspector.current, true end
    local panel = AllSettings.Current(preview)
    return panel and panel.frame, false, panel
end
local function Rows(panel)
    local count = 0
    for _, group in ipairs(panel.order) do
        for _, row in ipairs(group.shown or {}) do if not row.spec.note then count = count + 1 end end
    end
    return count
end

-- The part's settings the preview alone edits (X/Y, size, layer, without a column slider) on a plate kind.
local function PreviewKeys(part, kind)
    local keys = {}
    for _, group in ipairs(Registry.GroupsFor(part, kind)) do
        for _, key in ipairs(Registry.SettingsFor(part, group, kind)) do
            local record = Registry.Setting(key)
            if Registry.PreviewEdited(record) and not record.slider and not Registry.Dropped(key) then
                keys[#keys + 1] = key
            end
        end
    end
    return keys
end

-- No "Select in preview" anywhere in the inspector (owner, 2026-12-01: the part is selected there already).
local function NoSelectButton(frame, where)
    Walk(frame, function(widget)
        local text = widget.GetText and widget:GetText()
        assert(text ~= P.Tr("Select in preview"), where .. ": a Select in preview button is back")
    end)
end

-- Every part on every plate kind: Basics (a big part's) holds only registry
-- basics, at most eight, no preview-edited setting and no slider for a
-- number setting. Neither Basics nor All settings has a row for the part's
-- X/Y, size and layer settings (the preview and its selection bar edit them;
-- a hint stays as a note).
local checked, split = 0, 0
for _, kind in ipairs(Registry.KINDS) do
    for _, part in ipairs(Registry.PartsFor(kind)) do
        local frame, basics, all = Page(part.key, kind)
        -- The cast shield opens the castbar settings. Checklist members open their parent.
        local owner = part.key == "castShield" and Registry.Part("cast") or part.checklistParent or part
        assert(inspector.part == owner, kind .. " " .. part.key .. ": opened the wrong inspector")
        local geometry = PreviewKeys(owner, kind)
        if basics then
            split = split + 1
            local panel = assert(frame, "no Basics for " .. part.key .. " " .. kind)
            assert(Registry.Count(owner, kind, P.NameplatesSettingRows.SuiteFont()) > basicLimit, kind .. " " .. part.key .. ": tabs on a small part")
            assert((panel.rowCount or 0) <= 8, ("%s %s: %d basics rows"):format(kind, part.key, panel.rowCount or 0))
            for _, rule in ipairs(inspector.rules or {}) do
                local record = Registry.Setting(rule.key)
                assert(record and record.basics, kind .. " " .. part.key .. ": " .. rule.key .. " is not a registry basic")
                assert(not Registry.PreviewEdited(record), kind .. " " .. part.key .. ": " .. rule.key .. " is a preview setting")
                assert(not record.number, kind .. " " .. part.key .. ": the number setting " .. rule.key .. " is a slider row")
            end
            NoSelectButton(panel, kind .. " " .. part.key .. " Basics")
            Walk(panel, function(widget)
                local kindName = widget._msuf2ControlKind
                assert(not kindName or widget._msuf2ControlPartOf == inspector or widget._msuf2ControlPartOf == nil,
                    kind .. " " .. part.key .. ": a Basics control belongs elsewhere")
                assert(not (M.RuntimeControlCatalog.FindByWidget and kindName and M.RuntimeControlCatalog.FindByWidget(widget)),
                    kind .. " " .. part.key .. ": a Basics copy owns a search record")
            end)
        else
            assert(all and all.part == owner and inspector.allHolder:IsShown(), kind .. " " .. part.key .. ": no one-page settings")
            assert(Rows(all) == Registry.Count(part, kind, P.NameplatesSettingRows.SuiteFont()),
                kind .. " " .. part.key .. ": the one page does not show every row")
            for _, key in ipairs(geometry) do
                local row = all.rowByKey[key]
                assert(not row or row.spec.note, kind .. " " .. part.key .. ": " .. key .. " has a row in the inspector")
            end
            NoSelectButton(all.frame, kind .. " " .. part.key)
        end
        checked = checked + 1
    end
end
assert(checked > 100 and split > 0, "only " .. checked .. " parts, " .. split .. " with Basics")

-- The health bar: its width, height and offsets are preview geometry now.
do
    local frame, basics, all = Page("health", "enemy")
    local sizes, names = {}, {}
    for _, key in ipairs(PreviewKeys(Registry.Part("health"), "enemy")) do sizes[key] = true end
    assert(sizes.enemyHealthWidthDelta and sizes.enemyHealthHeightDelta and sizes.enemyHealthOffsetX,
        "the health bar's size or position is not edited in the preview")
    if basics then
        for _, rule in ipairs(inspector.rules or {}) do names[rule.key] = true end
    else
        for key in pairs(all.rowByKey) do names[key] = not all.rowByKey[key].spec.note or nil end
    end
    assert(not names.enemyHealthWidthDelta and not names.enemyHealthHeightDelta, "a health size slider is back")
    Nav.SelectPart("health", { kind = "enemy", tab = "all" })
    local rows = assert(AllSettings.Current(preview)).rowByKey
    assert(rows.enemyNativeHealthFillTexture and rows.enemyNativeHealthBackgroundTexture, "the health bar lost its bar textures")
end

-- Line thickness is a number field (a value box, no slider) on the border's page.
do
    local frame, basics, all = Page("border", "enemy")
    local boxes = 0
    Walk(frame, function(widget) if widget:GetObjectType() == "EditBox" then boxes = boxes + 1 end end)
    assert(boxes > 0, "the border thickness is not a number field")
    local row = not basics and all.rowByKey.enemyBorderSize
    for _, widget in ipairs(row and row.widgets or {}) do
        assert(widget._msuf2ControlKind ~= "slider", "the border thickness is a slider")
    end
end

-- Bars page settings in the inspector turn "Use custom settings for this
-- scope" on themselves; the Bars page keeps its explicit switch.
local shared, sharedBars = Bridge.SharedNameplateBars, { nativeHealthFillTexture = "Shared Fill" }
Bridge.SharedNameplateBars = function() return sharedBars end
assert(P.SetMany(ID, { enemyBarsOverride = false, neutralBarsOverride = false, friendlyBarsOverride = false, friendlyNpcBarsOverride = false, enemyBarsOverrideSaved = false, neutralBarsOverrideSaved = false, friendlyBarsOverrideSaved = false, friendlyNpcBarsOverrideSaved = false }))
do
    local rows, mod = P.NameplatesSettingRows, P.EditorRegistry.Module(ID)
    local field, original, bind, meta = mod.rows.NumberField, mod.rows.NumberField, P.EditorChips.BindNumberReason, M.RegisterControlMetadata
    mod.rows.NumberField = function(_, _, data) field = data end
    P.EditorChips.BindNumberReason, M.RegisterControlMetadata = function() end, nil
    for _, kind in ipairs({ "health", "power" }) do
        local prefix = "enemy" .. kind:sub(1, 1):upper() .. kind:sub(2) .. "Gloss"
        sharedBars[kind .. "GlossEnabled"], sharedBars[kind .. "GlossStrength"] = false, 60
        rows.EDITORS.numberOff({ ui = { mod = mod } }, {}, { keys = { prefix .. "Enabled", prefix .. "Strength" }, record = {} })
        field.set(75)
        local kinds, style = P.Suite.NameplateKinds, P.Suite.NameplateStyle
        kinds.Resolve(P.S.Config(ID))
        local plan = style.Gradient.Plan(style.BarSettings(kinds.Views.enemy, sharedBars), kind)
        assert(P.Get(ID, "enemyBarsOverride") and P.Get(ID, "enemyBarsOverrideSaved") and plan and plan.gloss == 75
            and not P.Get(ID, "neutralBarsOverride"), "the first gloss edit did not reach the active bar look")
        assert(P.SetMany(ID, { enemyBarsOverride = false, enemyBarsOverrideSaved = false }))
        sharedBars[kind .. "GlossEnabled"] = true
        assert(field.get() == 60 and not field.isOff(), "inherited gloss field ignored the shared strength")
        field.set(0)
        assert(P.Get(ID, "enemyBarsOverride") and not P.Get(ID, prefix .. "Enabled"), "Off did not override shared gloss")
        assert(P.SetMany(ID, { enemyBarsOverride = false, enemyBarsOverrideSaved = false }))
    end
    mod.rows.NumberField, P.EditorChips.BindNumberReason, M.RegisterControlMetadata = original, bind, meta
end
local texture = rules.enemyNativeHealthFillTexture
local proxy = setmetatable({ autoOverride = true }, { __index = texture })
assert(not P.RuleEnabled(ID, texture) and P.RuleEnabled(ID, proxy),
    "the inspector's texture is held back by the Bars override switch")
local row = assert(P.RuleRow("suite_nameplates", ID, proxy))
row.set("Inspector Fill")
assert(P.Get(ID, "enemyBarsOverride") == true and P.Get(ID, "enemyNativeHealthFillTexture") == "Inspector Fill",
    "picking a texture in the inspector did not turn the Bars override on")
Bridge.SharedNameplateBars = shared

-- An element is on the plate only when it shows: "Keep Blizzard setting"
-- follows Blizzard's own setting (the fixture's CVars keep the elite icon off),
-- and putting it on writes an explicit "Show".
do
    local Elements = P.NameplatesElements
    local elite = Elements.BY_KEY.classification
    assert(P.SetMany(ID, { enemyRarityIcon = 1 }))
    local _, on = Elements.Presence(preview, elite)
    assert(on == false, "an elite icon Blizzard hides counts as on the plate")
    assert(Elements.SetPresence(preview, elite, true), "the elite icon could not be put on the plate")
    _, on = Elements.Presence(preview, elite)
    assert(P.Get(ID, "enemyRarityIcon") == 2 and on, "putting the elite icon on kept Blizzard's hidden setting")
end

-- The Status icons section's texts and icons and the custom aura groups are
-- element rows (no Position menus): their own switch turns them on, a click
-- selects them, and Basics lists their switch and anchor (their size and
-- position are preview geometry).
do
    local Elements = P.NameplatesElements
    local list = preview.elementPanel
    assert(not list.positions.icons and not list.positions.auras, "a Position menu is back in the element list")
    local guild = Elements.BY_KEY.ExtraTextGuild
    assert(guild and Elements.Applies(preview, guild), "the guild name text is not an element of enemy plates")
    local key, on = Elements.Presence(preview, guild)
    assert(key == "enemyExtraTextGuild" and on == false, "the guild name text does not use its own switch")
    assert(P.NameplatesElementPanel.SetPresence(preview, guild, true) and P.Get(ID, key) == true,
        "the switch did not put the guild name text on the plate")
    local frame, basics, all = Page("ExtraTextGuild", "enemy")
    local names, geometry = {}, {}
    if basics then
        for _, rule in ipairs(inspector.rules or {}) do names[rule.key] = true end
    else
        for rowKey, row in pairs(all.rowByKey) do names[rowKey] = not row.spec.note or nil end
    end
    assert(names[key .. "Anchor"] and not names[key .. "Size"], "the guild name page is not its anchor without its size")
    for _, geometryKey in ipairs(PreviewKeys(Registry.Part("ExtraTextGuild"), "enemy")) do geometry[geometryKey] = true end
    assert(geometry[key .. "Size"] and geometry[key .. "X"], "the guild name's size and position are not preview geometry")
    local custom = Elements.BY_KEY.CustomOne
    assert(custom and Elements.Presence(preview, custom) == "auraEnemyCustom1Visible",
        "the first custom aura group has no row with its own switch")
end

-- Enemy plates share the MSUF unit frames' NPC colors (Colors > NPC colors):
-- the same kind (tagged, type in type mode, else reaction) and palette for the
-- health fill, the preview's role fill and the NPC name.
do
    local Bridge = P.Suite.HostBridge
    local general = assert(env.MSUF_DB and env.MSUF_DB.general, "the fixture has no host profile")
    local saved = { general.npcColorMode, general.npcTypeColorBar, general.npcTypeColorText, general.npcNameRed,
        general.tapDeniedGray }
    local api = { "UnitIsPlayer", "UnitReaction", "UnitClassification", "UnitIsTapDenied", "UnitPlayerControlled",
        "UnitHasPowerType", "UnitEffectiveLevel", "UnitIsDeadOrGhost", "UnitSelectionType", "UnitIsBossMob", "UnitIsLieutenant" }
    local real = {}
    for _, name in ipairs(api) do real[name] = env[name] end
    local mob = { player = false, reaction = 2, classification = "elite", tapped = false, mana = true, level = 60 }
    env.UnitIsPlayer = function(unit) return unit == "player" or mob.player end
    env.UnitReaction = function() return mob.reaction end
    env.UnitClassification = function() return mob.classification end
    env.UnitIsTapDenied = function() return mob.tapped end
    env.UnitPlayerControlled = function() return false end
    env.UnitHasPowerType = function() return mob.mana end
    env.UnitEffectiveLevel = function(unit) return unit == "player" and 60 or mob.level end
    env.UnitIsDeadOrGhost = function() return false end
    env.UnitSelectionType = function() return mob.reaction == 4 and 2 or 0 end
    env.UnitIsBossMob, env.UnitIsLieutenant = function() return false end, function() return false end
    general.npcColorMode, general.npcTypeColorBar, general.npcTypeColorText = "reaction", true, true
    general.npcNameRed, general.tapDeniedGray = false, true
    assert(Bridge.UnitNPCKind("nameplate1") == "enemy", "reaction mode did not color a hostile NPC as an enemy")
    assert(Bridge.UnitNPCKind("nameplate1", true) == nil, "an NPC name was colored without Red NPC names")
    general.npcNameRed = true
    assert(Bridge.UnitNPCKind("nameplate1", true) == "enemy", "Red NPC names did not reach the nameplate name")
    general.npcColorMode = "type"
    assert(Bridge.UnitNPCKind("nameplate1") == "npcCaster", "type mode missed an elite caster")
    mob.mana, mob.classification = false, "normal"
    assert(Bridge.UnitNPCKind("nameplate1") == "npcRegular", "type mode missed a regular NPC")
    mob.reaction = 4
    assert(Bridge.UnitNPCKind("nameplate1") == "neutral", "a neutral NPC took a type color")
    mob.reaction, mob.tapped = 2, true
    local host = Bridge.Namespace()
    local tapping = not (host and host.Client and host.Client.SupportsTapDenied == false)
    assert(Bridge.UnitNPCKind("nameplate1") == (tapping and "tapped" or "npcRegular"), "a tagged mob did not read gray")
    mob.tapped, mob.player = false, true
    assert(Bridge.UnitNPCKind("nameplate1") == nil, "a player plate took an NPC color")
    mob.player = false
    -- The preview's role fill and the plates' fill read the same palette.
    local config = { enemyUnitFrameColors = true, enemyCasterColor = "123456" }
    assert(Bridge.NameplateRoleHex(config, "Caster") == Bridge.NPCKindHex("npcCaster"),
        "the preview's caster fill is not the unit frames' caster color")
    general.npcColorMode = "reaction"
    assert(Bridge.NameplateRoleHex(config, "Caster") == Bridge.NPCKindHex("enemy"),
        "reaction mode kept a type color in the preview")
    config.enemyUnitFrameColors = false
    assert(Bridge.NameplateRoleHex(config, "Caster") == "123456", "the plates' own caster color no longer applies")
    local r, g, b = P.Suite.NameplateText.NPCNameColor({}, "nameplate1")
    local er, eg, eb = Bridge.NPCKindColor("enemy")
    assert(r == er and g == eg and b == eb, "the nameplate name did not take the unit frames' enemy color")
    for _, name in ipairs(api) do env[name] = real[name] end
    general.npcColorMode, general.npcTypeColorBar, general.npcTypeColorText, general.npcNameRed, general.tapDeniedGray =
        unpack(saved, 1, 5)
end

-- MSUF's nameplate font: on the plate and its text elements, edited through
-- the host's portable settings, which turns that scope's font override on.
local Fonts = P.NameplateFonts
if Fonts.HostTypography() then
    -- The whole nameplate's Basics carry MSUF's font rows (registry editor hostNameplateFont).
    Nav.SelectPart("plate", { kind = "enemy", tab = "basics" })
    local fontRows = 0
    Walk(inspector.current, function(frame) if frame._msuf2ControlKind == "dropdown" then fontRows = fontRows + 1 end end)
    assert(fontRows > 0, "the whole nameplate's Basics lost MSUF's nameplate font")
    local get = Bridge.NameplateSettingsGetter()
    local settings = get()
    local hostRows = Fonts.HostRows()
    local face = hostRows[1]
    local current = face.get()
    local other
    for _, value in ipairs(face.values()) do if value.value ~= current then other = value.value break end end
    assert(other, "the font list offers no other face")
    if P.supportsDropdownPreview then
        local sample = assert(preview.samplesByPrefix.enemy)
        local function Hover(row)
            assert(row.previewModule == ID, "host nameplate choice is missing a preview mapping")
            local owner = env.CreateFrame("Button", nil, preview.stage)
            P.BindDropdownPreview(owner, row)
            return owner._msuf2DropdownPaint
        end
        local before, undo = sample.nameText:GetFont(), #M.historyUndo
        local hover = Hover(face)
        for _, path in ipairs({ "Fonts/First.ttf", "Fonts/Second.ttf" }) do
            hover(path)
            assert(sample.nameText:GetFont() == path, "host face not visible in nameplate sample")
            assert(face.get() == current and #M.historyUndo == undo, "host font hover wrote profile or history")
        end
        hover(nil)
        assert(sample.nameText:GetFont() == before, "host face not restored")
        local outline, saved = Hover(hostRows[2]), hostRows[2].get()
        for _, choice in ipairs({ 3, 1 }) do
            outline(choice)
            local flags = select(3, sample.nameText:GetFont())
            assert((flags:find("OUTLINE", 1, true) ~= nil) == (choice == 1), "host outline not previewed")
            assert(hostRows[2].get() == saved and #M.historyUndo == undo, "host outline hover wrote profile or history")
        end
        outline(nil)
    end
    face.set(other)
    local payload, _, stored = settings.Capture()
    assert(stored.nameplates and stored.nameplates.fontOverride == true and payload.nameplates.fontKey == other,
        "picking a font in the inspector did not turn the nameplate font override on")
    hostRows[2].set(3)
    payload = settings.Capture()
    assert(payload.nameplates.noOutline == true and hostRows[2].get() == 3, "the outline choice did not reach MSUF")

    -- The player and NPC name colors (registry editors hostPlayerNameColor and hostNpcNameColor; the custom color is a
    -- host color of the name part's :::): MSUF's Fonts page and this editor write and read the same keys, both ways.
    local colors = assert(Fonts.NameColorRows(), "a host with a nameplate font scope has no name color rows")
    assert(colors[1].id == "hostPlayerNameColor" and colors[2].id == "hostNpcNameColor")
    for _, key in ipairs({ "nameColorMode", "nameClassColor", "npcNameRed", "nameNpcClassColor" }) do
        local record = assert(P.NameplatesRegistry.Setting("nameplates." .. key), key .. " is not in the registry")
        assert(P.NameplatesSettingRows.EDITORS[record.editor], key .. " has no editor row")
    end
    local GP, db = M.GlobalPage, M.EnsureDB()
    do
        local saved = db.nameplates
        db.nameplates = { fontColorG = .75 }
        local target = assert(Fonts.DefaultColorTarget())
        local before = target.captureState()
        assert(target.set(.125, .375, .625))
        local red, green, blue = target.get()
        assert(db.nameplates.fontOverride and red == .125 and green == .375 and blue == .625,
            "default font color still inherited after editing RGB")
        assert(target.restoreState(before))
        assert(db.nameplates.fontColorG == .75 and next(db.nameplates) == "fontColorG" and not next(db.nameplates, "fontColorG"),
            "Cancel left seeded nameplate typography behind")
        db.nameplates = saved
    end
    GP.ScopeSetOverride("nameplates", "fontOverride", true)
    local KEYS = { "nameColorMode", "nameClassColor", "npcNameRed", "nameNpcClassColor" }
    local function Stored()
        local values = {}
        for _, key in ipairs(KEYS) do values[key] = db.nameplates[key] end
        return values
    end
    local function Clear() for _, key in ipairs(KEYS) do db.nameplates[key] = nil end end
    local function SampleName(sampleNPC)
        local look = P.Suite.NameplateText.Compile(P.NameplatesPreviewState.View("enemy"), "enemy", "enemy")
        local label = { SetTextColor = function(self, r, g, b) self.color = { r, g, b } end }
        P.Suite.NameplateText.PaintColor(label, { sampleNPC = sampleNPC }, look)
        return label.color
    end
    for index, kind in ipairs({ "player", "npc" }) do
        for _, mode in ipairs(kind == "player" and { "CLASS", "CUSTOM", "DEFAULT" } or { "NPC", "CLASS", "DEFAULT" }) do
            -- This editor to MSUF's Fonts page: the same keys with the same values as the Fonts page writes ...
            Clear()
            assert(colors[index].set(mode), kind .. " name color " .. mode .. " did not reach MSUF")
            local fromSuite = Stored()
            assert(GP.FontTextColorModeGetFor("nameplates", kind) == mode,
                "MSUF's Fonts page does not show the " .. kind .. " name color " .. mode .. " set in the editor")
            Clear()
            GP.FontTextColorModeSetFor("nameplates", kind, mode)
            for _, key in ipairs(KEYS) do
                assert(fromSuite[key] == db.nameplates[key], kind .. " " .. mode .. " wrote another " .. key .. " than the Fonts page")
            end
            -- ... and the other way: a Fonts page change shows in the editor's row after its refresh.
            P.Refresh()
            assert(colors[index].get() == mode, "the editor's " .. kind .. " name color did not follow the Fonts page")
        end
    end
    colors[1].set("CLASS")
    assert(not Fonts.NameColorTarget(), "the custom name color is offered while the player name color is not Custom")
    GP.FontTextColorModeSetFor("nameplates", "player", "CUSTOM")
    local target = assert(Fonts.NameColorTarget(), "no custom name color while the player name color is Custom")
    do
        local S, counts, paints = P.S, {}, 0
        local apply, started, instance, open = S.Apply, S.started, S.instances.nameplates, P.W.OpenContextColors
        local active, done = {}
        for _, id in ipairs({ "nameplates", "bags", "characterPanel" }) do
            active[id], S.states[id].active = S.states[id].active, true
        end
        S.started = true
        S.instances.nameplates = { active = true, RefreshTextColors = function(_, paint) if paint then paints = paints + 1 end end }
        S.Apply = function(id) counts[id] = (counts[id] or 0) + 1 end
        P.W.OpenContextColors = function(_, _, _, finish) done = finish return true end
        for _, owner in ipairs({ target, Fonts.DefaultColorTarget(), (Fonts.FriendlyNPCColorTarget()) }) do
            local restore = owner.captureState and owner.captureState()
            local r, g, b = owner.get()
            counts, paints = {}, 0
            P.OpenRuleColors(nil, "Colors", ID, {}, nil, function() return { { label = "Other" }, owner } end)
            for i = 1, 10 do assert(owner.set(i / 20, .2, .1)) end
            assert(not counts.bags and not counts.characterPanel and not counts.nameplates and paints == 10,
                "palette drag reapplied modules instead of repainting active nameplates")
            if restore then assert(owner.restoreState(restore)) else assert(owner.set(r, g, b)) end
            done(true)
            assert(counts.nameplates == 1 and not counts.bags and not counts.characterPanel, "picker finish did not settle once")
        end
        counts = {}
        S.ApplyGlobalFont(true)
        assert(counts.bags == 1 and counts.characterPanel == 1, "full font recovery was suppressed")
        for _, id in ipairs({ "nameplates", "bags", "characterPanel" }) do S.states[id].active = active[id] end
        S.Apply, S.started, S.instances.nameplates, P.W.OpenContextColors = apply, started, instance, open
    end
    local before = target.captureState()
    assert(target.set(.2, .4, .6), "the custom name color did not reach MSUF")
    assert(GP.FontScopeGetFor("nameplates", "nameColorR", 1) == .2 and GP.FontScopeGetFor("nameplates", "nameColorG", 1) == .4
        and GP.FontScopeGetFor("nameplates", "nameColorB", 1) == .6 and GP.FontTextColorModeGetFor("nameplates", "player") == "CUSTOM",
        "the custom name color is not what MSUF's Fonts page reads")
    GP.FontScopeSetFor("nameplates", "nameColorR", .9, nil, nil, true)
    assert(target.get() == .9, "the editor did not follow a custom color set on the Fonts page")
    P.Refresh()
    local painted = SampleName(false)
    assert(math.abs(painted[1] - .9) < 1e-6 and math.abs(painted[2] - .4) < 1e-6 and math.abs(painted[3] - .6) < 1e-6,
        "the preview's name sample did not follow the custom color")
    assert(target.restoreState(before))
    assert(GP.FontScopeGetFor("nameplates", "nameColorR", 1) == 1, "cancelling the picker kept the custom name color")
else
    local proxyFont = setmetatable({ autoOverride = true, enableKey = false }, { __index = rules.enemyNameFont })
    P.RuleRow("suite_nameplates", ID, proxyFont).set("Interface\AddOns\Fixture.ttf")
    assert(P.Get(ID, "enemyCustomFont") and P.Get(ID, "enemyTextEnabled"),
        "picking a font in the inspector did not turn its overrides on")
end
print("ok Nameplates Basics view (" .. flavor .. ", " .. (Fonts.HostTypography() and "MSUF nameplate font" or "Suite fonts") .. ")")
