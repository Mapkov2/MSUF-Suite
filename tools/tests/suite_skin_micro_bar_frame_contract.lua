-- The Micro Bar frame switch (icons.microMenu.barFrame). Off takes the whole
-- frame around the bar away: the bar's background and border, the rules
-- beside the portrait and, on Forever, Blizzard's own art behind the menu, in
-- Blizzard's layout too. On brings back what the look draws. A look preset
-- keeps the switch as it is. Real OwnedMicroBar*, MicroMenuStates, MicroMenu
-- and MicroMenuSettings over the combat-end contract's menu fixture.
local root = assert(arg[1], "Suite root required")
local flavor = assert(arg[2], "flavor required")
local forever = flavor == "Forever"
local checks = 0
local function Check(value, message)
    assert(value, flavor .. ": " .. message)
    checks = checks + 1
end

local function CheckProfileUpgrade()
    local ns = { Client = { isForever = forever, isMainline = not forever },
        FontFaces = { "friz", "arial", "morpheus", "skurri", "sharedMedia", "custom" } }
    local core = { Suite = {} }
    assert(loadfile(root .. "/MSUF_Suite/Core/WindowGrip.lua"))("MSUF_Suite", core)
    ns.SuiteCore = function() return core end
    for _, name in ipairs({ "Defaults", "DefaultsLooks", "Database" }) do
        assert(loadfile(root .. "/MSUF_Suite_Skin/Core/" .. name .. ".lua"))("MSUF_Suite_Skin", ns)
    end
    assert(loadfile(root .. "/tools/fixtures/appearance_safety.lua"))("MSUF_Suite_Skin", ns)
    local old = ns.CopyValue(ns.Defaults)
    old.revision, old.theme.look = 53, "custom"
    local menu = old.icons.microMenu
    for key, value in pairs(ns.MicroMenuPresetValues.forever) do menu[key] = value end
    menu.preset, menu.visibility, menu.positionPreset = "forever", "always", "custom"
    menu.layoutPoint, menu.layoutRelativePoint, menu.layoutX, menu.layoutY = "BOTTOMRIGHT", "BOTTOMRIGHT", -2, 206
    menu.orientation, menu.growth, menu.buttonsPerLine = "horizontal", "LEFT_UP", 14
    local migrated = ns.Database.SanitizeProfile(old)
    local bar = migrated.icons.microMenu
    if not forever then
        Check(bar.barMaterial == "forever", "Retail profile received the Forever Pre-Midnight change")
        return
    end
    Check(bar.preset == "custom" and bar.barMaterial == "theme" and bar.iconStyle == "line"
        and bar.tint == "monochrome" and bar.buttonSize == 24 and bar.iconSize == 18 and bar.scale == .85,
        "the original Forever Pre-Midnight profile kept the blue and gold bar")
    Check(bar.layoutX == -2 and bar.layoutY == 206 and bar.visibility == "always" and bar.buttonsPerLine == 14,
        "migration changed the position, visibility or count")
    local custom = ns.CopyValue(old)
    custom.icons.microMenu.scale = .9
    Check(ns.Database.SanitizeProfile(custom).icons.microMenu.barMaterial == "forever", "a custom scale was overwritten")
    custom = ns.CopyValue(old)
    custom.theme.look = "foreverGlass"
    Check(ns.Database.SanitizeProfile(custom).icons.microMenu.barMaterial == "forever", "the Forever factory look was overwritten")
    old.revision = migrated.revision
    Check(ns.Database.SanitizeProfile(old).icons.microMenu.barMaterial == "forever", "the one-time migration ran again")
end
CheckProfileUpgrade()

local file = assert(io.open(root .. "/tools/tests/suite_skin_micro_bar_combat_end_contract.lua", "rb"))
local source = file:read("*a")
file:close()
local flavorLine = 'local forever = os.getenv("SUITE_MICRO_FOREVER") == "1"'
Check(source:find(flavorLine, 1, true), "the fixture's flavor line moved")
source = source:gsub(flavorLine:gsub("%p", "%%%0"), "local forever = " .. tostring(forever), 1)
local stop = assert(source:find('Skin.Apply(menu, "combat-end-contract")', 1, true), "fixture end moved")
local fixture = source:sub(1, stop - 1) .. [[
return { NS = NS, menu = menu, settings = settings, Load = Load, Owned = Owned, Skin = Skin }
]]

-- Textures each frame created, in order (the owned bar's portrait rules).
local textures = setmetatable({}, { __mode = "k" })
local H = assert(loadstring(fixture, "@micro_bar_frame_fixture"))()
local NS, menu, settings, Owned, Skin = H.NS, H.menu, H.settings, H.Owned, H.Skin
-- The host bridge's getters read MSUF's globals at call time, as in the client.
local suiteCore = {}
dofile(root .. "/tools/tests/suite_test_support.lua").HostBridgeGetters(root, suiteCore)
NS.SuiteCore = NS.SuiteCore or function() return suiteCore end
local createFrame = CreateFrame
CreateFrame = function(...)
    local frame = createFrame(...)
    local createTexture, list = frame.CreateTexture, {}
    textures[frame] = list
    function frame:CreateTexture(...)
        local texture = createTexture(self, ...)
        list[#list + 1] = texture
        return texture
    end
    return frame
end
-- Surfaces as the Registry sees them: the last spec and its visibility.
NS.Surface.Attach = function(target, spec)
    local state = { spec = spec, visible = true }
    NS.Registry.surfaces[target] = state
    return state
end
NS.Surface.SetVisible = function(target, visible)
    local state = NS.Registry.surfaces[target]
    if state then state.visible = visible end
    return true
end
-- A seeded button surface is reused; its late native text is tracked.
NS.BlizzardYellow = { TrackFrame = function() end }
NS.MicroMenuPresetValues = { framed = { barBackground = true, barBorder = 1, barMaterial = "modern" } }
-- Picking a bar style ends the bar's class colors; none is on here.
NS.MicroColorSources = { microIcon = "text" }
local priorPreset
NS.Theme.NotifyColor = function(_, _, previous) priorPreset = previous end
NS.Theme.SetClassColor = function(key, on) return NS.MicroColorSources[key] ~= nil and on == false end
NS.IsRetailPanelMicroBar = function() return false end
NS.AlignRetailPanelMicroBar = function() return false end
H.Load("Adapters/MicroMenuSettings.lua")

local function Surface(target)
    local state = NS.Registry.surfaces[target]
    return state and state.visible ~= false and state.spec or nil
end

-- A saved profile from before the switch has no barFrame: the frame shows.
settings.preset, settings.barBackground, settings.barBorder = "modern", true, 1
settings.barFrame = nil
Check(Skin.Apply(menu, "frame-contract"), "the Micro Bar did not apply")
local bar = Owned.GetFrames()
local made = textures[bar]
-- CreatePortrait's order: portrait, ring, top rule, bottom rule.
Check(made and made[1] == bar._msufForeverPortrait and made[2] == bar._msufForeverPortraitRing,
    "the owned bar no longer creates its portrait first")
local topRule, bottomRule = made[3], made[4]
local spec = Surface(bar)
Check(spec and spec.fillVisible == true and spec.border == 1, "the framed bar lost its background or border")
Check(topRule:IsShown() and bottomRule:IsShown(), "the framed bar lost its rules")
Check(menu.BorderArt:GetAlpha() == (forever and 0 or 1), "the owned bar changed the wrong client's native frame")

Check(NS.MicroMenuSkin.SetOption("barFrame", "off") == false, "the frame switch took a value that is not true or false")
Check(NS.MicroMenuSkin.SetOption("barFrame", false), "the frame switch was refused")
Check(settings.barFrame == false and settings.preset == "modern", "turning the frame off changed the look's preset")
Check(not Surface(bar), "the bar kept its background or border without its frame")
Check(not topRule:IsShown() and not bottomRule:IsShown(), "the bar kept its rules without its frame")
Check(bar._msufForeverPortrait:IsShown() and bar._msufForeverPortraitRing:IsShown(),
    "turning the frame off took the portrait away")
Check(menu.BorderArt:GetAlpha() == (forever and 0 or 1) and menu.BackgroundArt:GetAlpha() == (forever and 0 or 1),
    "the frameless owned bar changed the wrong client's native frame")

-- A look preset keeps the switch.
Check(NS.MicroMenuSkin.ApplyPreset("framed") and settings.barFrame == false and not Surface(bar),
    "a look preset brought the frame back")
Check(priorPreset == "modern", "changing a preset lost the previous color source")

-- Blizzard's layout with Blizzard's icons: the frameless bar takes Blizzard's
-- own art behind the menu away on Forever, and gives it back with the frame.
settings.layoutMode, settings.iconStyle, settings.barBackground, settings.barBorder = "blizzard", "blizzard", false, 0
Check(Skin.RefreshActive(), "Blizzard's layout did not apply")
Check(menu:GetParent() == MicroMenuContainer and not Owned.active, "Blizzard's layout kept the owned bar")
Check(not Surface(menu), "Blizzard's layout drew a frame the look has not")
Check(menu.BorderArt:GetAlpha() == (forever and 0 or 1) and menu.BackgroundArt:GetAlpha() == (forever and 0 or 1),
    "the frameless Blizzard layout kept Forever's frame art or faded Retail's")
Check(NS.MicroMenuSkin.SetOption("barFrame", true), "turning the frame on was refused")
Check(menu.BorderArt:GetAlpha() == 1 and menu.BackgroundArt:GetAlpha() == 1,
    "turning the frame on did not give Blizzard's frame art back")
Check(NS.MicroMenuSkin.SetOption("barFrame", false) and menu.BorderArt:GetAlpha() == (forever and 0 or 1),
    "turning the frame off again missed Forever's frame art")

-- The owned bar with its frame again: background, border and rules return.
settings.layoutMode, settings.iconStyle, settings.barBackground, settings.barBorder = "owned", "bold", true, 2
Check(NS.MicroMenuSkin.SetOption("barFrame", true), "turning the owned bar's frame on was refused")
spec = Surface(bar)
Check(menu:GetParent() == bar and spec and spec.fillVisible == true and spec.border == 2,
    "the owned bar's frame did not come back as the look draws it")
Check(topRule:IsShown() and bottomRule:IsShown(), "the owned bar's rules did not come back")
Check(menu.BorderArt:GetAlpha() == (forever and 0 or 1), "the framed owned bar changed the wrong client's frame art")

-- While Blizzard holds the menu elsewhere (a vehicle or pet battle bar), the
-- skin stands back: Blizzard's art shows there even without the frame.
Check(NS.MicroMenuSkin.SetOption("barFrame", false), "turning the owned bar's frame off again was refused")
local holder = CreateFrame("Frame", "OverrideActionBar", UIParent)
menu:OverrideMicroMenuPosition(holder)
Skin.RefreshActive()
Check(menu:GetParent() == holder and menu.BorderArt:GetAlpha() == 1 and menu.BackgroundArt:GetAlpha() == 1,
    "the frame switch faded Blizzard's art while Blizzard held the menu")
menu:ResetMicroMenuPosition()
Skin.RefreshActive()
Check(menu:GetParent() == bar and menu.BorderArt:GetAlpha() == (forever and 0 or 1),
    "the frameless owned bar did not take Forever's art away again after Blizzard's hold")

-- A preset can share its chat panel's outside width with the menu. Fit the
-- live grid, then return to its preferred scale once the grid gets narrower.
settings.barMaterial, settings.orientation, settings.padding, settings.scale = "theme", "horizontal", 3, 1
local span = 400
local button = menu:GetLayoutChildren()[1]
function button:GetScaledRect()
    local scale = menu:GetEffectiveScale()
    return 0, 0, span * scale, 30 * scale
end
Check(NS.MicroMenuSkin.SetOption("layoutWidth", 272), "the owned width was refused")
Check(math.abs(bar:GetWidth() - 272) < .01 and math.abs(menu:GetScale() - .665) < .001,
    "a wide live micro grid overflowed its shared chat width")
-- Blizzard's own scale pass (Edit Mode's Micro Menu size) keeps that fit, a
-- changed game rule factor and, while Blizzard overrides the menu, its scale.
local function NativeScale(expected, label)
    menu:UpdateScale()
    Check(math.abs(menu:GetScale() - expected) < .001, label .. ": " .. menu:GetScale())
end
NativeScale(.665, "a native scale pass overflowed the shared chat width")
local rule = C_GameRules.GetGameRuleAsFloat
for factor, expected in pairs({ [.5] = .5, [2] = .665 }) do
    C_GameRules.GetGameRuleAsFloat = function() return factor end
    NativeScale(expected, "the fit hid a changed game rule factor")
end
C_GameRules.GetGameRuleAsFloat = rule
menu.normalScale, menu.overrideScale = .9, .9
NativeScale(.9, "the fit replaced Blizzard's override scale")
menu.normalScale, menu.overrideScale = 1, nil
settings.barMaterial = "modern"
Check(Skin.RefreshActive() and math.abs(menu:GetScale() - .545) < .001, "the fit ignored the portrait's space")
NativeScale(.545, "a native scale pass took the portrait's space")
settings.orientation = "vertical"
Check(Skin.RefreshActive(), "the vertical bar did not apply")
NativeScale(1, "a vertical bar kept the horizontal fit")
settings.barMaterial, settings.orientation = "theme", "horizontal"
Check(Skin.RefreshActive() and Skin.Disable(), "the fitted bar did not disable")
NativeScale(1, "the released menu kept the bar's scale")
settings.layoutWidth = 0
Check(Skin.Apply(menu, "frame-contract"), "the Micro Bar did not come back")
NativeScale(1, "an automatic width kept the old fit")
Check(NS.MicroMenuSkin.SetOption("layoutWidth", 272), "the owned width was refused again")
span = 200
Check(Owned.Relayout(menu) and bar:GetWidth() == 272 and menu:GetScale() == 1,
    "a narrower grid changed the outside width or kept stale scaling")
Check(NS.MicroMenuSkin.SetOption("layoutWidth", 0) and bar:GetWidth() == 206,
    "clearing the preset width did not restore the automatic width")

if forever then
    settings.preset, settings.barMaterial, settings.iconStyle, settings.tint = "custom", "theme", "line", "monochrome"
    settings.scale, settings.padding, settings.radius = .85, 3, 4
    settings.barFrame, settings.barBackground = true, true
    settings.buttonSize, settings.iconSize, settings.barBorder = 24, 18, 1
    settings.layoutPoint, settings.layoutRelativePoint, settings.layoutX, settings.layoutY = "BOTTOMRIGHT", "BOTTOMRIGHT", -2, 206
    local position, setPoint = nil, bar.SetPoint
    bar.SetPoint = function(self, ...)
        position = { ... }
        setPoint(self, ...)
    end
    Check(Skin.RefreshActive(), "the compact Pre-Midnight bar did not apply")
    bar.SetPoint = setPoint
    local point, parent, relative, x, y = unpack(assert(position))
    Check(point == "BOTTOMRIGHT" and parent == UIParent and relative == point and x == -2 and y == 206,
        "the compact bar moved from its HUD anchor")
    spec = Surface(bar)
    Check(spec and spec.role == "microBar" and spec.fillVisible and spec.border == 1 and spec.radius == 4,
        "the compact bar did not use the profile material")
    Check(not bar._msufForeverPortrait:IsShown() and not bar._msufForeverPortraitRing:IsShown()
        and not topRule:IsShown() and not bottomRule:IsShown(), "the compact bar retained the stock ornamentation")
    Check(menu.BorderArt:GetAlpha() == 0 and menu.BackgroundArt:GetAlpha() == 0
        and math.abs(menu:GetScale() - .85) < .01, "the compact bar kept native chrome or full scale")
end

-- The Skinning preview's sample has the live bar's size, or its width grip
-- would start from another width: the buttons the game shows now in their
-- native hit boxes, the portrait and a fixed width.
local P = { Tr = function(text) return text end, Get = function() return nil end, SkinningStore = { Loaded = function() return NS end },
    PreviewCanvas = { Button = function(parent) return CreateFrame("Button", nil, parent) end } }
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Appearance/SkinningPreviewSamples.lua"))("MSUF_Suite_Options", P)
local function Noop() end
NS.DB.skins.microMenu, NS.MicroMenuVisual.ApplyIcon, NS.MicroMenuVisual.PaintPreviewPlate = true, Noop, Noop
local Samples, preview = P.SkinningPreviewSamples, { canvas = CreateFrame("Frame"), stage = "micro", AddHandle = Noop, Layout = Noop }
menu:GetLayoutChildren()[3].shown = false
local shownButtons = menu:GetLayoutChildren()
for index, native in ipairs(shownButtons) do
    function native:GetScaledRect()
        local scale, vertical = menu:GetEffectiveScale(), settings.orientation == "vertical"
        local line, slot = math.floor((index - 1) / settings.buttonsPerLine), (index - 1) % settings.buttonsPerLine
        return (vertical and line or slot) * 30 * scale, (vertical and slot or line) * 38 * scale, 32 * scale, 40 * scale
    end
end
settings.spacing, settings.padding, settings.scale, settings.buttonSize, settings.barFrame = -2, 6, 1, 28, true
Samples.Build(preview, NS)
for _, case in ipairs({ { "theme", "line", "horizontal", 0 }, { "theme", "line", "horizontal", 300 }, { "theme", "line", "horizontal", 700 },
    { "forever", "bold", "horizontal", 0 }, { "midnightDark", "bold", "horizontal", 300 }, { "forever", "bold", "vertical", 300 },
    { "forever", "bold", "horizontal", 0, 5 } }) do
    settings.barMaterial, settings.iconStyle, settings.orientation, settings.layoutWidth = unpack(case)
    settings.buttonsPerLine = case[5] or NS.MicroMenuMaxButtonsPerLine
    Check(Skin.RefreshActive(), "the live bar did not apply")
    for _, room in ipairs({ 1200, 120 }) do Samples.Layout(preview, 0, room) end
    Samples.Paint(preview, NS)
    local sample, label, drawn = preview.micro, table.concat(case, " "), 0
    for _, button in ipairs(sample.buttons) do if button.frame:IsShown() then drawn = drawn + 1 end end
    Check(drawn == #shownButtons, label .. ": the sample draws " .. drawn .. " of " .. #shownButtons .. " buttons")
    Check(math.abs(sample.bar:GetWidth() - bar:GetWidth()) < .01 and math.abs(sample.bar:GetHeight() - bar:GetHeight()) < .01
        and math.abs(sample.root:GetScale() - menu:GetScale()) < .001, ("%s: the sample is %.1f x %.1f, the bar %.1f x %.1f")
        :format(label, sample.bar:GetWidth(), sample.bar:GetHeight(), bar:GetWidth(), bar:GetHeight()))
    Check(math.abs(Samples.NaturalWidth(preview) - bar:GetWidth()) < .01, label .. ": the preview fits another width into its column")
    Check(sample.portrait[1]:IsShown() == bar._msufForeverPortrait:IsShown(), label .. ": the sample missed the bar's portrait")
end

-- A fit only samples native buttons while enabled. Standalone placement must sample them afresh.
local read, reads = NS.Safety.Read, 0
NS.Safety.Read = function(frame, key, ...)
    if key == "GetParent" or key == "IsShown" then reads = reads + 1 end
    return read(frame, key, ...)
end
NS.DB.skins.microMenu = false
local width, height = Samples.NaturalWidth(preview)
Samples.Layout(preview, 0, 120, height)
Check(reads == 0 and not width and not preview.micro.bar:IsShown(), "disabled preview read native buttons " .. reads .. " times")
local first = preview.micro.buttons[1]
NS.DB.skins.microMenu, _G[first.name].shown, reads = true, false, 0
width, height = Samples.NaturalWidth(preview)
local bottom = Samples.Layout(preview, 7, 120, height)
Check(reads == 2 * #preview.micro.buttons and not first.frame:IsShown(), "fit and placement read native buttons " .. reads .. " times")
Check(width == preview.micro.bar:GetWidth() and bottom == 7 + preview.micro.bar:GetHeight(), "placement lost the measured size")
_G[first.name].shown = true
Samples.Layout(preview, 0, 120)
Check(first.frame:IsShown(), "standalone placement kept the previous fit's hidden button")
NS.Safety.Read = read

Skin.Disable()
Check(menu.BorderArt:GetAlpha() == 1 and menu.BackgroundArt:GetAlpha() == 1, "disabling the skin kept Blizzard's art faded")
print(("Suite Micro Bar frame (%s): %d checks passed"):format(flavor, checks))
