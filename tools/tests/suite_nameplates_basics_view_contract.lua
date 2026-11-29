-- Real-host Basics view of the Nameplates page: the inspector's basics hide
-- the sections, the line under the preview switches to All settings, jumps
-- and search reveal the sections, and the inspector's controls show their
-- values at once without a second search identity.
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
Load("MSUF_Suite_Options", P)

local function Walk(frame, visit, depth)
    depth = depth or 0
    if depth > 30 or not frame or not frame.GetChildren then return end
    visit(frame)
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, visit, depth + 1) end
end

-- The page's main action is the green (success) Copy settings to.
local roles = {}
local RoleButton = assert(P.W.RoleButton, "the host has no role buttons")
P.W.RoleButton = function(parent, label, role, ...)
    roles[label] = role
    return RoleButton(parent, label, role, ...)
end
assert(M.SelectPage("suite_nameplates"))
mw:RunTimers(1000)
P.W.RoleButton = RoleButton
assert(roles["Copy settings to"] == "success", "Copy settings to is not the green page action")
local Workspace = P.NameplatesWorkspace
local ui = assert(Workspace.ui, "the Nameplates page has no workspace")
local preview = assert(ui.preview, "the workspace does not know its preview")
local strip = assert(ui.viewStrip, "the Basics / All settings line is missing")
local inspector = preview.inspector
local function Shown(record) return record.entry.outer:IsShown() end
local function AnyShown()
    for _, record in ipairs(ui.sections) do if Shown(record) then return true end end
    return false
end

-- Without the inspector (compact preview, narrow menu) every section shows.
inspector:Hide()
Workspace.Refresh(ui)
assert(Workspace.ShowsAllSettings(ui) and AnyShown() and not strip.frame:IsShown(),
    "sections hide although the inspector cannot show their basics")

-- With the inspector, Basics is the default: only the line under the preview.
-- The fixture's preview is too narrow for it, so the test places it (and
-- places it again after a jump has run the preview layout).
local function ShowInspector()
    inspector:ClearAllPoints()
    inspector:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 0, 0)
    inspector:SetSize(280, 480)
    inspector:Show()
    Workspace.Refresh(ui)
end
ShowInspector()
assert(not Workspace.ShowsAllSettings(ui) and not AnyShown() and strip.frame:IsShown(),
    "Basics still shows the sections")
assert(ui.builder.layoutEntries[1] == strip.entry and #ui.builder.layoutEntries == 1,
    "Basics lays out more than the line under the preview")

-- The line's button switches to All settings and back.
strip.button:GetScript("OnClick")(strip.button)
assert(Workspace.ShowsAllSettings(ui) and AnyShown() and ui.builder.layoutEntries[1] == strip.entry,
    "Show all settings did not show the sections below the line")
strip.button:GetScript("OnClick")(strip.button)
assert(not Workspace.ShowsAllSettings(ui) and not AnyShown(), "Show basics only kept the sections")

-- An exact jump (the inspector's "Open in all settings", the pill's
-- Settings, a search hit) shows the sections for this visit only.
assert(P.OpenNameplateSetting("enemyCastHeight"), "the castbar height jump failed")
mw:RunTimers(1000)
assert(ui.revealAll and AnyShown(), "an exact jump left its section hidden in Basics")
ShowInspector()
assert(AnyShown(), "the visit's reveal ended with the next layout pass")
Workspace.SetAllSettings(ui, false)
assert(not ui.revealAll and not AnyShown(), "Show basics only did not end the visit's reveal")

-- "Open in all settings" also opens a section for the cast shield, which has
-- no basics of its own (the simulator fuzz found it doing nothing).
local Elements = P.NameplatesElements
Elements.Inspect(preview, Elements.BY_KEY.castShield, true)
ShowInspector()
P.NameplatesInspector.Refresh(preview)
inspector.allSettings:GetScript("OnClick")(inspector.allSettings)
mw:RunTimers(1000)
assert(ui.revealAll and AnyShown(), "Open in all settings did nothing for the cast shield")
ShowInspector()
Workspace.SetAllSettings(ui, false)
preview.kit.opts.escape()

-- The inspector: whole-plate basics without a selection, an element's own
-- basics with it, values shown at once, no search identity of their own.
P.NameplatesInspector.Refresh(preview)
assert(inspector.title:GetText() == P.Tr("Whole plate"), "an empty selection does not show the whole plate")
P.NameplatesElements.Inspect(preview, P.NameplatesElements.BY_KEY.health, true)
ShowInspector()
P.NameplatesInspector.Refresh(preview)
local panel = assert(inspector.current, "the health bar has no basics")
local sliders, controls = 0, {}
Walk(panel, function(frame)
    local kind = frame._msuf2ControlKind
    if kind == "slider" or kind == "toggle" or kind == "dropdown" then controls[#controls + 1] = frame end
    if kind == "slider" and frame.editBox then
        sliders = sliders + 1
        assert((frame.editBox:GetText() or "") ~= "", "an inspector slider shows no value until the next refresh")
    end
end)
assert(sliders >= 2, "the health bar basics lost their size sliders")
local records = 0
for _, control in ipairs(controls) do
    if M.RuntimeControlCatalog.FindByWidget and M.RuntimeControlCatalog.FindByWidget(control) then records = records + 1 end
    assert(control._msuf2ControlPartOf == inspector, "an inspector control joined the search catalog")
end
assert(records == 0, "inspector controls own catalog records")
local _, widget = M.RuntimeControlCatalog.FindBySettingKey("msufsuite.nameplates.enemyHealthWidthDelta", "suite_nameplates")
if widget then
    local owner = widget
    while owner and owner ~= inspector do owner = owner:GetParent() end
    assert(owner == nil, "search finds the inspector's copy instead of the section's control")
end

-- Bars page settings in the inspector turn "Use custom settings for this
-- scope" on themselves; the Bars page keeps its explicit switch.
local ID, Bridge = "nameplates", P.Suite.HostBridge
local rules = P.catalog[ID].rules
local basics = {}
for _, rule in ipairs(P.NameplatesBasics.Rules(preview, P.NameplatesElements.BY_KEY.health)) do basics[rule.key] = true end
assert(basics.nativeHealthFillTexture and basics.nativeHealthBackgroundTexture, "the health bar lost its bar textures")
local shared, sharedBars = Bridge.SharedNameplateBars, { nativeHealthFillTexture = "Shared Fill" }
Bridge.SharedNameplateBars = function() return sharedBars end
assert(P.SetMany(ID, { barsOverride = false, barsOverrideSaved = false }))
local texture = rules.nativeHealthFillTexture
local proxy = setmetatable({ autoOverride = true }, { __index = texture })
assert(not P.RuleEnabled(ID, texture) and P.RuleEnabled(ID, proxy),
    "the inspector's texture is held back by the Bars override switch")
local row = assert(P.RuleRow("suite_nameplates", ID, proxy))
row.set("Inspector Fill")
assert(P.Get(ID, "barsOverride") == true and P.Get(ID, "nativeHealthFillTexture") == "Inspector Fill",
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
-- element rows (no Position menus): + turns their own switch on, a click
-- selects them, and the inspector lists their settings.
do
    local Elements = P.NameplatesElements
    local panel = preview.elementPanel
    assert(not panel.positions.icons and not panel.positions.auras, "a Position menu is back in the element list")
    local guild = Elements.BY_KEY.ExtraTextGuild
    assert(guild and Elements.Applies(preview, guild), "the guild name text is not an element of enemy plates")
    local key, on = Elements.Presence(preview, guild)
    assert(key == "enemyExtraTextGuild" and on == false, "the guild name text does not use its own switch")
    assert(P.NameplatesElementPanel.SetPresence(preview, guild, true) and P.Get(ID, key) == true,
        "+ did not put the guild name text on the plate")
    Elements.Inspect(preview, guild, true)
    assert(Elements.Current(preview) == guild, "a click on the guild name row did not select it")
    local names = {}
    for _, rule in ipairs(P.NameplatesBasics.Rules(preview, guild)) do names[rule.key] = true end
    assert(names[key] and names[key .. "Size"] and names[key .. "Anchor"], "the inspector lacks the guild name settings")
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
    assert(P.NameplatesBasics.HostFontRows(nil) and P.NameplatesBasics.HostFontRows(P.NameplatesElements.BY_KEY.name)
        and not P.NameplatesBasics.HostFontRows(P.NameplatesElements.BY_KEY.health),
        "the nameplate font is not on the plate and text elements only")
    local get = Bridge.NameplateSettingsGetter()
    local settings = get()
    local hostRows = Fonts.HostRows()
    local face = hostRows[1]
    local current = face.get()
    local other
    for _, value in ipairs(face.values()) do if value.value ~= current then other = value.value break end end
    assert(other, "the font list offers no other face")
    face.set(other)
    local payload, _, stored = settings.Capture()
    assert(stored.nameplates and stored.nameplates.fontOverride == true and payload.nameplates.fontKey == other,
        "picking a font in the inspector did not turn the nameplate font override on")
    hostRows[2].set(3)
    payload = settings.Capture()
    assert(payload.nameplates.noOutline == true and hostRows[2].get() == 3, "the outline choice did not reach MSUF")
else
    local proxyFont = setmetatable({ autoOverride = true, enableKey = false }, { __index = rules.enemyNameFont })
    P.RuleRow("suite_nameplates", ID, proxyFont).set("Interface\AddOns\Fixture.ttf")
    assert(P.Get(ID, "enemyCustomFont") and P.Get(ID, "enemyTextEnabled"),
        "picking a font in the inspector did not turn its overrides on")
end
print("ok Nameplates Basics view (" .. flavor .. ", " .. (Fonts.HostTypography() and "MSUF nameplate font" or "Suite fonts") .. ")")
