-- The Nameplates preview is the true plate (DECISIONS.md "True preview",
-- "Outline", "Live animation"; geometry-design.md resize grips and layers),
-- in the real menu world (both MSUF 7.0 flavors when the runner passes them):
--   1. a part switched off is not drawn (no ghost); Sample switches are states
--   2. the default sample is not the target: the plain border shows; the rings
--      (target, focus, aggro, mouseover) are drawn exactly when the game does;
--      hovering the health bar shows the mouseover ring, never a blue outline
--   3. exclusive states resolve from the selected part; new samples
--      (Interrupted, Out of combat, Mouseover); real soft-target art; the
--      cast-target warning outline; Raid mark submenu with tooltips
--   4. motion: armed while the preview shows and something moves, disarmed on
--      hide / combat / idle, zero OnUpdate in the preview while idle
--   5. resize grips write the right keys within min/max as one history step;
--      Escape and combat cancel without a write
--   6. the layer menu orders parts in runtime space
--   7. P.NameplatesPreviewFocusKey selects the element and lights its field;
--      single-axis handles (class resource, threshold percent)
--   8. the compare plates keep their own states (the first is the target)
--   9. a typed 0 keeps "0 = automatic"; only a grip stops above 0
--  10. a custom aura group's edge grips edit its icon height (H%); its
--      duration bar has a size-only handle capped at the icon's height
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
local combat, cursorX, cursorY, mouseDown, altDown = false, 400, 300, false, false
env.C_SpecializationInfo = { GetSpecialization = function() return 1 end,
    GetSpecializationInfo = function() return flavor == "Forever" and 1482 or 71, "Fixture specialization" end }
env.InCombatLockdown, env.UnitAffectingCombat = function() return combat end, function() return false end
env.GetCurrentKeyBoardFocus = function() return nil end
env.IsControlKeyDown, env.IsShiftKeyDown = function() return false end, function() return false end
env.IsAltKeyDown = function() return altDown end
env.GetCursorPosition = function() return cursorX, cursorY end
env.IsMouseButtonDown = function() return mouseDown end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
env.AbbreviateLargeNumbers = function(value) return math.floor((tonumber(value) or 0) / 1000) .. "K" end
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
local ID = "nameplates"

-- Context menus record their entries (text -> action, checked, tooltip).
local menus = {}
local function Menu(entries)
    local menu = {}
    local function Add(_, text, a, b)
        local entry = { text = text, checked = b and a or nil, action = b or a }
        entries[#entries + 1] = entry
        local child = Menu(entries)
        function child:SetTooltip(fn) entry.tooltip = fn end
        function child:SetEnabled(on) entry.disabled = on == false end
        return child
    end
    menu.CreateButton, menu.CreateCheckbox, menu.CreateRadio = Add, Add, Add
    menu.CreateDivider, menu.CreateTitle = function() end, function() end
    return menu
end
P.AnchoredContextMenu = function(owner, populate)
    local entries = {}
    populate(owner, Menu(entries))
    menus[owner] = entries
end
local function Entry(owner, text)
    for _, entry in ipairs(menus[owner] or {}) do
        if entry.text == text or tostring(entry.text):find(text, 1, true) then return entry end
    end
end

-- The owner's live outline (polish1/preview.md): Suite bars, a 1 px #262626 border.
assert(P.SetMany(ID, { enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4, enemy = true, friendly = true, enemyBarsOverride = true, neutralBarsOverride = true, friendlyBarsOverride = true, friendlyNpcBarsOverride = true, enemyOutlineMode = 1, enemyBorderEnabled = true,
    enemyBorderSize = 1, enemyBorderColor = "262626", enemyHighlightTarget = true, neutralHighlightTarget = true, friendlyHighlightTarget = true, friendlyNpcHighlightTarget = true, enemyHighlightMouseover = true, neutralHighlightMouseover = true, friendlyHighlightMouseover = true, friendlyNpcHighlightMouseover = true,
    enemyHighlightFocus = true, neutralHighlightFocus = true, friendlyHighlightFocus = true, friendlyNpcHighlightFocus = true, enemySelectionTargetColor = "ffffff", neutralSelectionTargetColor = "ffffff", friendlySelectionTargetColor = "ffffff", friendlyNpcSelectionTargetColor = "ffffff", enemyHighlightMouseoverColor = "88ccff", neutralHighlightMouseoverColor = "88ccff", friendlyHighlightMouseoverColor = "88ccff", friendlyNpcHighlightMouseoverColor = "88ccff", enemyHighlightBorderSize = 2, neutralHighlightBorderSize = 2, friendlyHighlightBorderSize = 2, friendlyNpcHighlightBorderSize = 2,
    enemyRaidIcon = true, enemyTargetMarker = true, enemyCastEnabled = 2 }))
assert(M.SelectPage("suite_nameplates"))
mw:RunTimers(1000)
local Workspace, Elements = P.NameplatesWorkspace, P.NameplatesElements
-- The first visit opens All nameplates; this check is about one kind's editor.
assert(Workspace.Open("enemy"))
mw:RunTimers(1000)
local preview = assert(Workspace.ui and Workspace.ui.preview, "the Nameplates page has no editor")
local State, Extras, Tools = P.NameplatesPreviewState, P.NameplatesPreviewExtras, P.NameplatesEditorTools
local s = assert(preview.samplesByPrefix and preview.samplesByPrefix.enemy, "the editor does not keep its samples")
preview:Paint()

-- The active background is the native texture when a bar texture is selected.
do
    local changes = { enemyFadeHealth = 40, enemyFadeHealthBackground = 25, enemyFadePower = 30,
        enemyFadePowerBackground = 15, enemyPowerEnabled = true, enemyContextEnabled = true, enemyNpcOpacity = 80,
        enemyFadeOutOfCombat = true, enemyFadeOutOfCombatAlpha = 50, enemyNativeHealthBackgroundTexture = "Solid",
        enemySelectionDim = 2, enemySelectionDimPercent = 60, enemyMouseoverHighlight = true,
        enemyHoverPatternTexture = "Solid", enemyHoverPatternAlpha = 50 }
    local saved = {}
    for key in pairs(changes) do saved[key] = P.Get(ID, key) end
    assert(P.SetMany(ID, changes))
    assert(Tools.SetSample(preview, "oocSample", true))
    assert(s.cell:GetAlpha() == .4 and s.progress:GetAlpha() == .4, "unit opacity and combat fade did not compose")
    assert(s.nativeBorder:IsShown() and s.nativeBorder:GetAlpha() == .25, "visible health background ignored opacity")
    assert(s.enemyPower:GetStatusBarTexture():GetAlpha() == .3 and s.enemyPower.enemyPowerBackground:GetAlpha() == .15,
        "resource layer opacity")
    assert(s.deselectedOverlay:IsShown() and s.deselectedOverlay:GetAlpha() == .15, "missing non-target dim preview")
    assert(Tools.SetSample(preview, "mouseoverSample", true))
    assert(s.pattern:GetAlpha() == .2 and s.highlight:GetAlpha() == .4, "hover paint covered faded health")
    assert(Tools.SetSample(preview, "targetSample", true) and not s.deselectedOverlay:IsShown(), "selected plate was dimmed")
    assert(Tools.SetSample(preview, "targetSample", false) and Tools.SetSample(preview, "mouseoverSample", false))
    assert(Tools.SetSample(preview, "oocSample", false))
    assert(P.SetMany(ID, saved))
    mw:RunTimers(1000)
    assert(s.nativeBorder:GetAlpha() == 1 and s.cell:GetAlpha() == 1, "reset kept the preview faded")
end

-- The editor owns the plate shape even with square unit frames. Let the normal refresh paint each change.
do
    local bars = env.MSUF_DB.bars
    local original, strength, slanted = bars.roundedFramesEnabled, bars.roundedCornerStrength, bars.slantedBarsEnabled
    local function Toggle(key, on)
        local rule = P.NameplatesSettingRows.Proxy(P.catalog[ID].rules[key])
        P.RuleRow("suite_nameplates", ID, rule, nil, "shape").set(on)
        mw:RunTimers(1000)
        assert(P.Get(ID, key) == on)
    end
    bars.slantedBarsEnabled = false
    bars.roundedFramesEnabled, bars.roundedCornerStrength = false, 4
    local mask, edge = Suite.HostBridge.Namespace().RoundedSurface.ResolveMedia()
    Toggle("enemyRoundedHealth", true)
    assert(s.progress.testMask and s.progress.testMask:GetTexture() == mask and s.back.testMask:GetTexture() == mask,
        "Rounded health did not clip the preview with the unit-frame switch off")
    assert(s.border.slantRim:IsShown() and s.border.slantRim:GetTexture() == edge, "the preview kept a square outline")
    assert(not P.Get(ID, "neutralRoundedHealth") and not bars.roundedFramesEnabled, "a local change spread to other frames")
    Toggle("enemySlantedHealth", true)
    assert(not P.Get(ID, "enemyRoundedHealth") and s.progress.testMask and s.progress.testMask:GetTexture() ~= mask,
        "choosing Slanted left the plate rounded")
    Toggle("enemySlantedDirection", 5)
    assert(s.progress.testMask:GetTexture():find("mask_left_up", 1, true)
        and s.border.slantRim:GetTexture():find("edge_left_up", 1, true), "cut direction did not repaint the preview")
    assert(not bars.slantedBarsEnabled and not P.Get(ID, "neutralSlantedHealth"), "Slanted changed another scope")
    Toggle("enemySlantedDirection", 1)
    Toggle("enemyRoundedHealth", true)
    assert(not P.Get(ID, "enemySlantedHealth") and s.progress.testMask:GetTexture() == mask,
        "choosing Rounded left the plate slanted")
    Toggle("enemyRoundedHealth", false)
    assert(not s.progress.testMask and not s.back.testMask and not s.border.slantRim:IsShown(), "the preview kept rounded corners")
    bars.roundedFramesEnabled, bars.roundedCornerStrength, bars.slantedBarsEnabled = original, strength, slanted
end

-- 1. Off is not drawn; the Sample switches are states ("~= false").
local raid = assert(preview.kit.entries["enemy.RaidIcon"]).region
assert(raid:IsShown(), "the default sample hid the raid mark that is on")
assert(P.SetMany(ID, { enemyRaidIcon = false }))
preview:Paint()
assert(not raid:IsShown() and not raid.previewGhost, "a raid mark switched off was drawn")
assert(P.SetMany(ID, { enemyRaidIcon = true }))
preview:Paint()
assert(raid:IsShown(), "the raid mark did not come back")
assert(not preview.ghostButton and not preview.guidesButton and not preview.raidPalette and not s.title,
    "the preview kept Ghost, Guides, the raid strip or a caption")

-- 2. Not the target: the plain border (#262626, 1 px); rings as the game draws them.
assert(not State.Get(preview, "target") and not s.state.target, "the default sample is the target")
assert(s.border.borderSize == 1 and s.border.borderColor == "262626", "the plain border does not show by default")
Tools.ToggleSample(preview, "targetSample")
assert(s.border.borderSize == 2 and s.border.borderColor == "ffffff", "the target ring does not show on the target")
do
    local marker = assert(s.targetVisual.targetHost._msufBossTargetIndicator)
    local left, right = marker._suiteAtlas, marker.mirror._suiteAtlas
    local function record(texture, r, g, b) texture.testArrowTint = { r, g, b } end
    local oldLeft, oldRight = left.SetVertexColor, right.SetVertexColor
    left.SetVertexColor, right.SetVertexColor = record, record
    assert(P.SetMany(ID, { enemyTargetColor = "2080ff" }))
    preview:Paint()
    for _, texture in ipairs({ left, right }) do
        local tint = assert(texture.testArrowTint, "the preview missed a target arrow color change")
        assert(tint[1] == 32 / 255 and tint[2] == 128 / 255 and tint[3] == 1)
    end
    assert(s.border.borderColor == "ffffff", "the arrow tint changed the target border")
    left.SetVertexColor, right.SetVertexColor = oldLeft, oldRight
end
Tools.ToggleSample(preview, "targetSample")
assert(s.border.borderColor == "262626" and preview.targetSample == false, "Target off did not bring the plain border back")
preview.targetSample = nil
preview:Paint()
-- Resolve the same status bar media on both hosts.
local resolveTexture = Suite.ResolveTexture
Suite.ResolveTexture = function(key, fallback)
    if key == "Solid" then return [[Interface\Buttons\WHITE8X8]] end
    return resolveTexture(key, fallback)
end
assert(P.SetMany(ID, { enemyHoverPatternTexture = "Solid", enemyHoverPatternAlpha = 65 }))
preview:Paint()
assert(not s.pattern:IsShown(), "an idle bar showed the hover pattern")
-- Count the full plate render separately from the toolbar's Normal chip.
local function PaintPlate()
    State.BeginPaint(preview)
    P.NameplatesPreview.Render(preview, s)
    State.EndPaint()
end
local function MouseoverReads(action, ...)
    local get, reads = State.Get, 0
    State.Get = function(ui, key)
        if ui == preview and key == "mouseover" then reads = reads + 1 end
        return get(ui, key)
    end
    action(...)
    State.Get = get
    return reads
end
-- Hovering the health bar: the mouseover ring, and no blue edit outline on it.
local outlined, outline = 0, s.bar.outline
s.bar.outline = function(...) outlined = outlined + 1 return outline(...) end
local entered = MouseoverReads(preview.kit.opts.tip, s.bar, true)
assert(s.border.borderColor == "88ccff" and outlined == 0, "hovering the health bar did not show the mouseover ring only")
assert(s.pattern:IsShown() and s.pattern:GetAlpha() == .65, "enter missed the mouseover pattern")
assert(entered == 1, "enter did not share the mouseover state")
assert(MouseoverReads(PaintPlate) == 1 and s.border.borderColor == "88ccff", "paint did not share the active mouseover state")
assert(s.pattern:IsShown() and s.pattern:GetAlpha() == .65, "render lost the mouseover pattern")
preview:Paint()
assert(s.pattern:IsShown() and s.pattern:GetAlpha() == .65, "paint lost the mouseover pattern")
assert(MouseoverReads(preview.kit.opts.tip, s.bar, false) == 1, "leave did not share the false mouseover state")
assert(not s.pattern:IsShown(), "leave kept the mouseover pattern")
assert(s.border.borderColor == "262626", "leaving the health bar kept the mouseover ring")
assert(MouseoverReads(PaintPlate) == 1, "idle paint did not share the false mouseover state")
assert(not s.pattern:IsShown() and s.border.borderColor == "262626", "idle paint restored the mouseover pattern or ring")
s.bar.outline = outline
-- Layers.Active for a ring is the ring's own test: on while its setting is on.
assert(preview:LayerActive("targetBorder") and preview:LayerActive("mouseoverBorder"), "an eligible ring reads as not active")
assert(P.SetMany(ID, { enemyHighlightTarget = false, neutralHighlightTarget = false, friendlyHighlightTarget = false, friendlyNpcHighlightTarget = false }))
preview:Paint()
assert(not preview:LayerActive("targetBorder"), "a ring switched off reads as active")
assert(P.SetMany(ID, { enemyHighlightTarget = true, neutralHighlightTarget = true, friendlyHighlightTarget = true, friendlyNpcHighlightTarget = true }))

-- 3. Exclusive states from the selected part; new samples; art.
Elements.Inspect(preview, Elements.BY_KEY.targetBorder, true)
assert(State.Get(preview, "target") and s.border.borderColor == "ffffff", "selecting the target border did not show its ring")
Elements.Inspect(preview, Elements.BY_KEY.border, true)
assert(not State.Get(preview, "target") and s.border.borderColor == "262626", "selecting the border did not show it plain")
Elements.Inspect(preview, Elements.BY_KEY.castShield, true)
assert(State.Get(preview, "uninterruptible") and s.shield:IsShown(), "selecting the cast shield did not show the guarded cast")
P.NameplatesElements.SelectGlobal(preview)
preview.castSample = nil
preview:Paint()
assert(not State.Get(preview, "uninterruptible") and not s.shield:IsShown(), "the guarded cast outlived its selection")
-- The spanning icon follows the selected bar and restores the regular dimensions when turned off.
do
    local saved, icon = {}, s.castIcon
    local settings = { enemyCastDisplay = 2, enemyCastSpellIcon = true, enemyCastIconSize = 15,
        enemyCastIconRelativeAnchor = 1, enemyCastIconCombinedHeight = false, enemyCastHeight = 12, enemyHealthHeightDelta = 3,
        enemyCastIconOffsetX = 0, enemyCastIconOffsetY = 0, enemyCastIconBorder = true, enemyCastIconBorderSize = 2, enemyCastIconZoom = 200 }
    for key in pairs(settings) do saved[key] = P.Get(ID, key) end
    assert(P.SetMany(ID, settings))
    preview:Paint()
    assert(icon:IsShown() and icon:GetWidth() == 15 and icon:GetHeight() == 15 and icon:GetNumPoints() == 1)
    local function CheckSpan()
        preview:Paint()
        local top, health, from, x, y = icon:GetPoint(1)
        local bottom, cast, to, dx, dy = icon:GetPoint(2)
        assert(icon:IsShown() and icon:GetNumPoints() == 2 and top == "TOPRIGHT" and health == s.bar
            and from == "TOPLEFT" and x == -2 and y == 0 and bottom == "BOTTOMRIGHT" and cast == s.cast
            and to == "BOTTOMLEFT" and dx == -2 and dy == 0, "the spell icon does not span both bars")
        assert(icon:GetWidth() == s.bar:GetHeight() + s.cast:GetHeight() + s.metrics.castSpacing, "wrong spanning icon width")
    end
    assert(P.SetMany(ID, { enemyCastIconCombinedHeight = true }))
    CheckSpan()
    assert(P.SetMany(ID, { enemyHealthHeightDelta = 6 }))
    CheckSpan()
    assert(s.castIconBorder.borderSize == 2, "combined preview lost its border")
    assert(P.SetMany(ID, { enemyCastIconRelativeAnchor = 3, enemyCastIconSize = 27, enemyCastSpellIcon = false,
        enemyCastIconOffsetX = 4, enemyCastIconOffsetY = -3 }))
    preview:Paint()
    assert(not icon:IsShown(), "spanning icon ignored the spell icon toggle")
    assert(P.SetMany(ID, { enemyCastSpellIcon = true }))
    preview:Paint()
    local corner, bar, side, dx, dy = icon:GetPoint(1)
    local extent = s.bar:GetHeight() + s.cast:GetHeight() + s.metrics.castSpacing
    assert(icon:IsShown() and icon:GetNumPoints() == 1 and corner == "BOTTOMLEFT" and bar == s.cast and side == "BOTTOMRIGHT"
        and dx == 7 and dy == -3 and icon:GetWidth() == extent and icon:GetHeight() == extent, "spanning icon ignored the right cast anchor")
    assert(P.SetMany(ID, { enemyCastIconRelativeAnchor = 5 }))
    preview:Paint()
    corner, bar, side, dx, dy = icon:GetPoint(1)
    assert(corner == "TOPLEFT" and bar == s.bar and side == "TOPRIGHT" and dx == 7 and dy == -3, "spanning icon missed the health anchor")
    assert(P.SetMany(ID, { enemyCastIconCombinedHeight = false, enemyCastIconRelativeAnchor = 3 }))
    preview:Paint()
    local point, parent, relative = icon:GetPoint(1)
    assert(icon:GetNumPoints() == 1 and point == "LEFT" and parent == s.cast and relative == "RIGHT"
        and icon:GetWidth() == 27 and icon:GetHeight() == 27, "ordinary spell icon placement was not restored")
    assert(P.SetMany(ID, saved))
    preview:Paint()
end
assert(s.softIcon and s.softIcon:GetTexture() == "Interface\\Cursor\\Attack", "the soft target is not the game's art")
Tools.ToggleSample(preview, "oocSample")
assert(preview.opacitySample == true, "Out of combat did not change the sample")
Tools.ToggleSample(preview, "oocSample")
do
    local oldTarget, oldFocus, oldPlayer = preview.targetSample, preview.focusSample, preview.enemyPlayer
    local initial = s.cell:GetAlpha()
    assert(P.SetMany(ID, { enemyFadeNotInPull = true, enemyFadeNotInPullAlpha = 35 }))
    assert(Tools.ToggleSample(preview, "pullSample") and Tools.SampleActive(preview, "pullSample"))
    assert(not State.Get(preview, "ooc") and math.abs(s.cell:GetAlpha() - initial * .35) < .00001,
        "Not in pull must preview the configured NPC opacity separately from Out of combat")
    for _, key in ipairs({ "targetSample", "focusSample" }) do
        assert(Tools.SetSample(preview, key, true) and s.cell:GetAlpha() == initial, "pull preview dimmed the selected " .. key)
        assert(Tools.SetSample(preview, key, false))
    end
    assert(Tools.ToggleSample(preview, "pullSample") and s.cell:GetAlpha() == initial)
    preview.targetSample, preview.focusSample, preview.enemyPlayer = oldTarget, oldFocus, oldPlayer
    assert(P.SetMany(ID, { enemyFadeNotInPull = false }))
    preview:Paint()
end
assert(preview.previewToolbar:OpenSample())
local mouseover = assert(Entry(preview.previewToolbar.sample, "Mouseover"))
mouseover.action()
assert(mouseover.checked() and s.border.borderColor == "88ccff", "the Mouseover sample did not show the mouseover ring")
assert(s.pattern:IsShown() and s.pattern:GetAlpha() == .65, "the Mouseover sample missed its pattern")
mouseover.action()
assert(not mouseover.checked() and not s.pattern:IsShown(), "turning off the Mouseover sample kept its pattern")
assert(P.SetMany(ID, { enemyHoverPatternTexture = "", enemyHoverPatternAlpha = 35 }))
Suite.ResolveTexture = resolveTexture
assert(not Tools.SampleShown(preview, "interruptedSample"), "Interrupted is offered without interrupt feedback")
assert(P.SetMany(ID, { enemyInterruptFeedbackEnabled = true, neutralInterruptFeedbackEnabled = true, friendlyInterruptFeedbackEnabled = true, friendlyNpcInterruptFeedbackEnabled = true, enemyInterruptFeedbackFlash = true, neutralInterruptFeedbackFlash = true, friendlyInterruptFeedbackFlash = true, friendlyNpcInterruptFeedbackFlash = true }))
preview:Paint()
assert(Tools.ToggleSample(preview, "interruptedSample") and State.Get(preview, "interrupted"), "Interrupted did not change the sample")
assert(s.interruptPreview and s.interruptPreview.frame:IsShown() and not s.animateCast,
    "the Interrupted sample shows no feedback or kept casting")
assert(preview.motion.groups.interruptFlash and preview.motion.groups.interruptFlash:IsPlaying(), "the interrupt flash does not play")
do
    local read = Suite.HostBridge.SharedCastbarStyle
    local style = assert(read())
    Suite.HostBridge.SharedCastbarStyle = function() return style end
    local function CheckFill(g, b, message)
        preview:Paint()
        local rgb = s.interruptPreview.fill.colorTexture
        assert(s.interruptPreview.frame:IsShown() and rgb[1] == 1 and rgb[2] == g and rgb[3] == b, message)
    end
    style.interruptR, style.interruptG, style.interruptB = 1, 1, 0
    assert(P.SetMany(ID, { enemyInterruptFeedbackShared = false, enemyInterruptFeedbackColor = "ff00ff" }))
    CheckFill(0, 1, "Interrupted ignored the local color")
    assert(P.Set(ID, "enemyInterruptFeedbackShared", true))
    CheckFill(1, 0, "Interrupted covered the shared color with the local color")
    style.interruptR, style.interruptG, style.interruptB = nil, nil, nil
    CheckFill(0, 1, "Interrupted lost the local fallback without a shared color")
    style.interruptR, style.interruptG, style.interruptB = 1, 1, 0
    assert(P.Set(ID, "enemyInterruptFeedbackShared", false))
    CheckFill(0, 1, "Interrupted lost the saved local color after sharing")
    Suite.HostBridge.SharedCastbarStyle = read
end
Tools.ToggleSample(preview, "interruptedSample")
assert(s.animateCast and not preview.motion.groups.interruptFlash, "the cast did not resume after Interrupted")
do
    assert(P.SetMany(ID, { enemyFocusScaleEnabled = true, enemyFocusScalePercent = 150,
        enemyCastingScaleEnabled = true, enemyCastingScalePercent = 120, targetScaleEnabled = true, targetScalePercent = 125 }))
    local function Sample(key, on, expected)
        assert(Tools.SetSample(preview, key, on))
        assert(math.abs(s.cell:GetScale() - expected) < .00001, key .. " scale should be " .. expected)
    end
    Sample("castingSample", false, 1)
    local all = preview.showAll
    preview.showAll, preview.focusSample = true, nil
    preview:Paint()
    assert(State.Shown(preview, "focus") and not s.state.focus and s.cell:GetScale() == 1, "the focus marker scaled the plate")
    preview.showAll = all
    Sample("focusSample", true, 1.5)
    Sample("castingSample", true, 1.8)
    Sample("targetSample", true, 2.25)
    Sample("targetSample", false, 1.8)
    Sample("focusSample", false, 1.2)
    Sample("interruptedSample", true, 1)
    Sample("interruptedSample", false, 1.2)
    local cast = preview.layers.cast
    preview.layers.cast = false
    preview:Paint()
    assert(s.cell:GetScale() == 1, "hidden cast still scaled the plate")
    preview.layers.cast = cast
    assert(P.SetMany(ID, { enemyFocusScaleEnabled = false, enemyCastingScaleEnabled = false, targetScaleEnabled = false }))
    Sample("focusSample", true, 1)
    preview.focusSample, preview.targetSample, preview.castingSample = nil, nil, nil
    preview:Paint()
end
-- Exercise both client capabilities independently of the host fixture's current build.
local hostCaps = Suite.Client.SecretCaps
Suite.Client.SecretCaps = nil
assert(P.SetMany(ID, { enemyCastTargetHighlightStyle = 1, neutralCastTargetHighlightStyle = 1, friendlyCastTargetHighlightStyle = 1, friendlyNpcCastTargetHighlightStyle = 1, enemyCastDisplay = 1 }))
preview:Paint()
local edges = assert(s.castOutline, "no cast outline was drawn").edges
assert(edges[1]:IsShown() and s.castOutline.r == 1 and math.abs(s.castOutline.g - .22) < .001,
    "the cast-target warning outline does not show")
-- The cast seam is independent of the warning outline and follows the cast layer.
do
    local saved, layer = P.Get(ID, "enemyCastSeamLine"), preview.layers.cast
    local function Seam(enabled)
        assert(P.SetMany(ID, { enemyCastSeamLine = enabled }))
        preview:Paint()
        assert(s.metrics.view.castSeamLine == enabled and s.cast:IsShown() and s.metrics.styled)
        assert((s.castSeam and s.castSeam:IsShown() or false) == enabled, "wrong cast seam visibility")
    end
    Seam(false)
    Seam(true)
    local seam = s.castSeam
    local r, g, b, a = seam:GetVertexColor()
    assert(seam:GetParent() == s.castProgress and seam:GetHeight() == 1 and r == 0 and g == 0 and b == 0 and a == 1
        and seam:GetPointByName("TOPLEFT") and seam:GetPointByName("TOPRIGHT"), "wrong cast seam geometry or color")
    preview.layers.cast = false
    preview:Paint()
    assert(not seam:IsShown(), "hidden cast kept its seam")
    preview.layers.cast = layer
    preview:Paint()
    assert(seam:IsShown(), "restored cast lost its seam")
    Seam(false)
    Seam(true)
    assert(s.castSeam == seam and edges[1]:IsShown(), "cast seam rebuilt or warning outline lost")
    Seam(saved)
end
do
    assert(P.SetMany(ID, { enemyCastDisplay = 2, enemyCastImportant = true, enemyCastTargetHighlight = true,
        enemyCastImportantMarker = 2, enemyCastOnYouMarker = 4, enemyCastOnYouMarkerSize = 17 }))
    preview:Paint()
    assert(s.importantMarker and s.importantMarker:IsShown() and s.onYouMarker and s.onYouMarker:IsShown(),
        "the cast sample is missing independent important and player-targeted signals")
    assert(s.onYouMarker:GetWidth() == 17, "cast marker size did not reach the preview")
    Suite.Client.SecretCaps = { Toggle = 1 }
    preview:Paint()
    assert(s.nativeTargetMarker:IsShown() and not s.onYouMarker:IsShown() and s.importantMarker:IsShown(),
        "protected cast target needs the native warning and independent important marker")
    assert(not edges[1]:IsShown() or s.castOutline.r ~= 1 or math.abs(s.castOutline.g - .22) > .001,
        "protected cast target drew a second Suite warning")
    assert(P.SetMany(ID, { enemyCastTargetHighlightStyle = 2, enemyCastOnYouMarker = 1 }))
    preview:Paint()
    assert(s.nativeTargetMarker:IsShown(), "Blizzard's warning depends on the native highlight, not the extra marker")
    assert(P.SetMany(ID, { enemyCastTargetHighlight = false }))
    preview:Paint()
    assert(not s.nativeTargetMarker:IsShown(), "disabled native cast target highlight remained visible")
    assert(P.SetMany(ID, { enemyCastTargetHighlightStyle = 1, enemyCastOnYouMarker = 4, enemyCastTargetHighlight = true }))
    Suite.Client.SecretCaps = nil
    preview:Paint()
    assert(not s.nativeTargetMarker:IsShown() and s.onYouMarker:IsShown(), "native warning persisted after restoring a public target")
    assert(P.SetMany(ID, { enemyCastImportant = false, enemyCastOnYouMarker = 1 }))
    preview:Paint()
    assert(not s.importantMarker:IsShown() and not s.onYouMarker:IsShown(), "disabled cast markers were left visible")
    assert(P.SetMany(ID, { enemyCastImportant = true, enemyCastImportantMarker = 1, enemyCastDisplay = 1 }))
    preview:Paint()
end
Suite.Client.SecretCaps = hostCaps
-- The Raid mark submenu: none or one of eight, each with a tooltip.
local sampleButton = preview.previewToolbar.sample
assert(preview.previewToolbar:OpenSample(), "the toolbar's Sample menu did not open")
local skull = assert(Entry(sampleButton, "UI-RaidTargetingIcon_8"), "the Sample menu has no raid marks")
assert(skull.tooltip and skull.checked and skull.checked(), "the raid mark entries have no tooltip or the skull is not current")
Entry(sampleButton, "UI-RaidTargetingIcon_2").action()
assert(preview.raidIndex == 2 and raid:IsShown(), "a raid mark from the submenu did not show")
assert(Tools.SetRaidMark(preview, 0) and not raid:IsShown(), "No raid mark kept the mark")
preview.raidMarked = nil
preview:Paint()

-- 4. Motion: armed while shown and casting; nothing per frame while idle.
local motion = assert(preview.motion, "the editor has no motion driver")
-- Every OnUpdate of the preview itself: the canvas (samples, handles, grips),
-- its tools and the motion driver (the inspector beside it has its own tests).
local function PreviewUpdates()
    local count = 0
    for _, frame in ipairs(world.widgets.frames) do
        local parent = frame
        while parent and parent ~= preview.canvas and parent ~= preview.tools and parent ~= motion.frame do
            parent = parent:GetParent()
        end
        if parent and frame:GetScript("OnUpdate") then count = count + 1 end
    end
    return count + (preview.body:GetScript("OnUpdate") and 1 or 0)
end
assert(s.animateCast and motion.armed and motion.frame:GetScript("OnUpdate"), "the cast does not animate")
local value = s.castProgress:GetValue()
motion.frame:GetScript("OnUpdate")(motion.frame, 0.5)
assert(s.castProgress:GetValue() ~= value and not s.castProgress:GetScript("OnUpdate"), "the driver did not move the cast")
motion.frame:GetScript("OnEvent")(motion.frame, "PLAYER_REGEN_DISABLED")
assert(not motion.armed and PreviewUpdates() == 0, "combat did not stop the motion")
motion.frame:GetScript("OnEvent")(motion.frame, "PLAYER_REGEN_ENABLED")
assert(motion.armed, "leaving combat did not resume the motion")
preview.body:Hide()
motion.frame:GetScript("OnHide")(motion.frame)
assert(not motion.armed and PreviewUpdates() == 0 and not motion.frame:IsEventRegistered("PLAYER_REGEN_DISABLED"),
    "a hidden preview kept its motion or combat event")
preview.body:Show()
motion.frame:GetScript("OnShow")(motion.frame)
assert(motion.armed, "a shown preview did not resume its motion")
Tools.ToggleSample(preview, "castingSample")
assert(preview.castingSample == false and not motion.armed and PreviewUpdates() == 0, "the idle preview runs per frame")

-- 5. Resize: the left edge of the health bar at 200% writes the width delta once.
local Size, Geometry = P.NameplatesSize, P.NameplatesEditorGeometry
preview:Select(s.bar)
local grips = assert(preview.grips and preview.grips.grips, "selecting the health bar built no grips")
local shown = 0
for _, grip in ipairs(grips) do if grip:IsShown() then shown = shown + 1 end end
local _, _, _, screenHeight = P.PreviewResize.ScreenRect(s.bar)
assert(screenHeight >= 18 or shown == 1, "a part under 18 screen px keeps more than one grip")
-- The stub world draws no layout: give the bar its rectangle (200% zoom).
s.bar.left, s.bar.bottom, s.bar.width, s.bar.height, s.bar.scale = 100, 100, 120, 10, 2
s.bar:GetParent().left, s.bar:GetParent().bottom = 0, 0
s.bar:SetScale(2 / s.bar:GetParent():GetEffectiveScale())
preview.grips:Attach(s.bar)
local left, right
for _, grip in ipairs(grips) do
    if grip.point == "LEFT" then left = grip elseif grip.point == "RIGHT" then right = grip end
end
assert(left:IsShown() and not right:IsShown(), "the health bar does not grow from the left (its right edge is fixed)")
local widthKey = Size.Keys(s.bar)
do
    local drawn, old = P.Get(ID, widthKey), s.bar._npNativeWidth
    for _, native in ipairs({ 154.5, 257.5 }) do
        s.bar._npNativeWidth = native
        local field = Size.Value(s.bar, widthKey, true)
        assert(field == math.ceil(native) + drawn and Size.Value(s.bar, widthKey) == native + drawn)
        assert(Size.Snap(s.bar, widthKey, field - 1) == drawn - 1 and Size.Snap(s.bar, widthKey, field + 1) == drawn + 1)
        assert(Size.Snap(s.bar, widthKey, native + drawn, true) == drawn)
    end
    s.bar._npNativeWidth = old
end
do
    local refresh, track, value = nil, M.TrackRefresh, 52
    local row = { frame = env.CreateFrame("Frame", nil, preview.body), widgets = {} }
    M.TrackRefresh = function(_, fn) refresh = fn end
    P.EditorSettingRows.NumberField({ controlWidth = 210 }, row, { min = 0, max = 100, step = 5,
        get = function() return value end, set = function(v) value = v end })
    M.TrackRefresh = track
    refresh()
    MenuWorld.FireScript(row.box, "OnEditFocusGained")
    MenuWorld.FireScript(row.box, "OnEditFocusLost")
    assert(value == 52, "unchanged focus wrote the rounded gloss strength")
    MenuWorld.FireScript(row.box, "OnEditFocusGained")
    row.box:SetText("75")
    MenuWorld.FireScript(row.box, "OnEditFocusLost")
    assert(value == 75, "a real gloss strength edit did not commit")
    row.frame:Hide()
end
local before = P.Get(ID, widthKey)
local calls, setMany = {}, P.SetMany
P.SetMany = function(id, values) calls[#calls + 1] = values return setMany(id, values) end
local gripScale = s.bar:GetEffectiveScale()
cursorX, cursorY, mouseDown = 400, 300, true
left:GetScript("OnMouseDown")(left, "LeftButton")
assert(preview.grips.active and preview.dragging, "a grip press did not start a resize")
cursorX = 380
left:GetScript("OnUpdate")(left)
assert(preview.grips.tag:IsShown(), "the value tag does not show while resizing")
mouseDown = false
left:GetScript("OnMouseUp")(left, "LeftButton")
-- The release may refit the canvas. Drag distance is measured at the scale when the grip was pressed.
local grown = before + math.floor(20 / gripScale + .5)
assert(#calls == 1 and calls[1][widthKey] == grown and not left:GetScript("OnUpdate"),
    "the resize did not write the width once (got " .. tostring(calls[1] and calls[1][widthKey]) .. ")")
calls = {}
local rule = P.catalog[ID].rules[widthKey]
cursorX, mouseDown = 400, true
left:GetScript("OnMouseDown")(left, "LeftButton")
cursorX = -40000
left:GetScript("OnUpdate")(left)
left:GetScript("OnMouseUp")(left, "LeftButton")
assert(#calls == 1 and calls[1][widthKey] == rule.max, "the resize left the setting's range")
calls = {}
left:GetScript("OnMouseDown")(left, "LeftButton")
cursorX = 300
left:GetScript("OnUpdate")(left)
preview.kit.opts.escape()
assert(#calls == 0 and not preview.grips.active and not preview.dragging, "Escape wrote or kept the resize")
preview:Select(s.bar)
left:GetScript("OnMouseDown")(left, "LeftButton")
combat = true
left:GetScript("OnUpdate")(left)
combat, mouseDown = false, false
assert(#calls == 0 and not preview.grips.active and not left:GetScript("OnUpdate"), "combat did not cancel the resize")
P.SetMany = setMany
assert(P.SetMany(ID, { [widthKey] = before }))

-- 6. The layer menu orders in runtime space (critic B4): a custom aura group
-- at layer 3 (uf + 5 + 3) is in front of a status icon at layer 5 (uf + 5).
local function Region(l, b)
    local frame = env.CreateFrame("Frame", nil, preview.canvas)
    frame.left, frame.bottom, frame.width, frame.height = l, b, 20, 20
    return frame
end
local status, aura, apart, fixed = Region(0, 0), Region(5, 5), Region(500, 500), Region(8, 8)
local infos = { [status] = { value = 5, base = 0 }, [aura] = { value = 3, base = 5 }, [apart] = { value = 9, base = 0 } }
local plan = P.PreviewLayerMenu.Plan({ selected = status, candidates = function() return { status, aura, apart, fixed } end,
    layer = function(handle) return infos[handle] end })
assert(#plan.rows == 3 and plan.rows[1].handle == aura and plan.rows[2].handle == status and plan.rows[3].fixed,
    "the layer list is not front first in runtime space")
-- Nothing overlapping behind it: Send backward / to back are off (with the reason).
assert(plan.front == 9 and plan.forward == 9 and plan.backward == nil and plan.back == nil and plan.reasons.back,
    "the layer moves miss the runtime order")
infos[status].value = 30
plan = P.PreviewLayerMenu.Plan({ selected = status, candidates = function() return { status } end,
    layer = function(handle) return infos[handle] end })
assert(plan.front == nil and plan.backward == 29 and plan.reasons.front, "the top layer is not clamped")
plan = P.PreviewLayerMenu.Plan({ selected = fixed, candidates = function() return { fixed } end, layer = function() end })
assert(plan.front == nil and plan.back == nil and plan.reason, "a fixed part offered a move")
plan = P.PreviewLayerMenu.Plan({ selected = status, candidates = function() return { status } end,
    layer = function() return { toggle = true, value = false, base = 0 } end })
assert(plan.front == true and plan.backward == nil, "the castbar foreground switch did not toggle")
assert(Geometry.LayerInfo(s.cast) and Geometry.LayerInfo(s.cast).toggle and not Geometry.LayerInfo(s.name),
    "the castbar foreground or a fixed part has the wrong layer")

-- 7. FocusKey: the element is selected and its field lights up.
local axisX = P.NameplatesPreviewFocusKey("enemyRaidIconOffsetX")
assert(axisX and axisX == preview.selection.axisX and preview.body._selectedHandle == raid, "FocusKey did not land on raid X")
local sizeField = P.NameplatesPreviewFocusKey("enemyRaidIconSize")
assert(sizeField and sizeField == preview.sizeBar:BoxFor("enemyRaidIconSize"), "FocusKey did not light the size field")
local pairY = P.NameplatesPreviewFocusKey("enemyTargetOffsetY")
assert(pairY == preview.selection.axisY and preview.statusOffsetSample == "targetPair"
    and preview.body._selectedHandle == preview.kit.entries["enemy.targetPair"].region, "FocusKey did not open Both arrows")
Geometry.ToggleArrowPair(preview)
assert(preview.statusOffsetSample == nil, "Both arrows did not switch back to single arrows")
assert(P.NameplatesPreviewFocusKey("enemyCastForeground") == preview.selectedTools.layer, "FocusKey did not light the Layer button")
-- Single axis: the threshold moves on X (percent), the class resource on Y.
assert(P.SetMany(ID, { enemyThresholdEnabled = true, enemyTargetClassResource = true, neutralTargetClassResource = true, friendlyTargetClassResource = true, friendlyNpcTargetClassResource = true }))
preview:Paint()
local threshold = assert(P.NameplatesPreviewFocusKey("enemyThresholdPercent"), "the threshold has no X handle")
local handle = preview.body._selectedHandle
assert(threshold == preview.selection.axisX and handle.keyX == "enemyThresholdPercent" and handle.keyY == nil,
    "the threshold handle is not X only")
local percent = P.Get(ID, "enemyThresholdPercent")
preview.kit:Nudge(3, 7)
assert(P.Get(ID, "enemyThresholdPercent") == percent + 3, "the threshold did not move by percent")
assert(P.NameplatesPreviewFocusKey("enemyTargetClassResourceY"), "the class resource has no Y handle")
handle = preview.body._selectedHandle
local resourceY = P.Get(ID, "enemyTargetClassResourceY")
preview.kit:Nudge(5, 2)
assert(handle.keyX == nil and P.Get(ID, "enemyTargetClassResourceY") == resourceY + 2, "the class resource is not Y only")
assert(Size.Keys(handle) == "enemyTargetClassResourceWidth", "the class resource has no size keys")

-- 8. The compare plates keep their own facts: the first (Enemy) is the target.
P.NameplatesMultiPreview.Set(preview, true)
mw:RunTimers(1000)
local compare = assert(preview.groupPreview, "Compare built no plates").samples
assert(State.Get(compare[1].editor, "target") and compare[1].sample.state.target
    and compare[1].sample.border.borderColor == "ffffff", "the first compare plate is not the target")
assert(not State.Get(compare[2].editor, "target") and not compare[2].sample.state.target, "a second compare plate is the target")
P.NameplatesMultiPreview.Set(preview, false)

-- 9. A typed 0 keeps "0 = automatic"; only a grip gesture stops above 0.
preview.castingSample = nil
preview:Paint()
local castHeight = P.Get(ID, "enemyCastHeight")
assert(Size.Snap(s.cast, "enemyCastHeight", 0) == 0 and Size.Snap(s.cast, "enemyCastHeight", 0, true) > 0,
    "the floor above 0 is not a grip-only rule")
assert(s.cast:IsShown() and Size.Write(preview, s.cast, "enemyCastHeight", 0) and P.Get(ID, "enemyCastHeight") == 0,
    "typing 0 did not write 0 (automatic)")
assert(P.SetMany(ID, { enemyCastHeight = castHeight }))

-- 10. A custom aura group: the corners change its size, the top / bottom edge
-- its icon height (H%); its duration bar has a size-only handle that stops at
-- the icon's height.
local Auras = P.Suite.NameplateAuraDisplay
assert(P.SetMany(ID, { auraEnemyCustom1Visible = true,
    [Auras.ListKey(Auras.Scope("enemy"), Auras.Container("custom1"))] = "589", auraEnemyCustom1DurationBar = true,
    auraEnemyCustom1Size = 12, auraEnemyCustom1HeightPercent = 100, auraEnemyCustom1Gap = 2, auraEnemyCustom1Padding = 0, auraEnemyCustom1Anchor = 2 }))
preview:Paint()
local group = assert(preview.kit.entries["enemy.CustomOne"], "the custom aura group has no handle").region
assert(group:IsVisible() and Size.Keys(group) == "auraEnemyCustom1Size", "the custom aura group is not drawn")
-- Use the registered mover so the static timer example cannot hide a lost threshold.
do
    local saved = { enemyAuraTimeText = P.Get(ID, "enemyAuraTimeText"),
        auraEnemyCustom1TimeText = P.Get(ID, "auraEnemyCustom1TimeText"),
        auraEnemyCustom1TimeDecimals = P.Get(ID, "auraEnemyCustom1TimeDecimals") }
    local clock = s.timerClock
    local function Countdown(threshold, first, last)
        assert(P.SetMany(ID, { enemyAuraTimeText = true, auraEnemyCustom1TimeText = true,
            auraEnemyCustom1TimeDecimals = threshold }))
        preview:Paint()
        local record = s.auraPreviewState.containers.custom1
        local timer = record.icons[1].Time
        assert(record.c.timeDecimals == threshold and timer:IsShown(), "timer setting did not reach the sample")
        local tick = assert(motion.movers.auraTimers, "custom timer did not arm")
        s.timerClock = 0
        tick(2.6)
        assert(tostring(timer:GetText()) == "5", "timer above the threshold lost integer rounding")
        tick(2)
        assert(tostring(timer:GetText()) == first, "wrong animated precision at 2.4 seconds")
        tick(2)
        assert(tostring(timer:GetText()) == last, "wrong animated precision at 0.4 seconds")
        tick(0.5)
        assert(tostring(timer:GetText()) == "7", "timer did not wrap to seven seconds")
    end
    Countdown(0, "3", "1")
    Countdown(4, "2.4", "0.4")
    Countdown(2, "3", "0.4")
    Countdown(0, "3", "1")
    s.timerClock = clock
    assert(P.SetMany(ID, saved))
    preview:Paint()
end
-- The stub world draws no layout: the group's rectangle (one 12 px icon at 200%).
group.left, group.bottom, group.width, group.height, group.scale = 200, 200, 12, 12, 2
group:GetParent().left, group:GetParent().bottom = 0, 0
group:SetScale(2 / group:GetParent():GetEffectiveScale())
preview:Select(group)
local spec = assert(Geometry.Spec(preview, group), "the custom aura group has no resize spec")
assert(spec.mode == "uniform" and spec.edges and spec.edges.axes == "y", "the group's edges do not edit its height")
local edgeGrip, cornerGrip
for _, grip in ipairs(grips) do
    if grip:IsShown() and (grip.point == "TOP" or grip.point == "BOTTOM") then edgeGrip = grip end
    if grip:IsShown() and grip.gx ~= .5 and grip.gy ~= .5 then cornerGrip = grip end
    assert(not (grip:IsShown() and grip.gy == .5), "a custom aura group shows a left or right grip")
end
assert(edgeGrip and cornerGrip, "the custom aura group misses its corner or edge grips")
calls = {}
P.SetMany = function(id, values) calls[#calls + 1] = values return setMany(id, values) end
local _, fy = P.PreviewResize.Fraction(group:GetPoint(1))
cursorX, cursorY, mouseDown = 400, 300, true
edgeGrip:GetScript("OnMouseDown")(edgeGrip, "LeftButton")
cursorY = 300 + (edgeGrip.gy > fy and 12 or -12)
edgeGrip:GetScript("OnUpdate")(edgeGrip)
-- The group's icons follow the grip live, before the release writes.
local record = assert(group._npAuraRecord, "the custom aura group keeps no preview record")
local firstIcon = assert(record.icons[1], "the custom aura group has no sample icon").frame
assert(firstIcon:GetHeight() > 12 and firstIcon:GetWidth() == 12, "the group's icons do not follow its edge grip live")
mouseDown = false
edgeGrip:GetScript("OnMouseUp")(edgeGrip, "LeftButton")
P.SetMany = setMany
local icon = 12 + 12 / group:GetEffectiveScale() / math.abs(edgeGrip.gy - fy)
local expected = math.min(200, math.floor(icon / 12 * 100 / 5 + .5) * 5)
assert(#calls == 1 and calls[1].auraEnemyCustom1HeightPercent == expected and calls[1].auraEnemyCustom1Size == nil,
    "the edge grip did not write the icon height percent once (got "
    .. tostring(calls[1] and calls[1].auraEnemyCustom1HeightPercent) .. ", wanted " .. expected .. ")")
assert(P.SetMany(ID, { auraEnemyCustom1HeightPercent = 100 }))
preview:Paint()
assert(firstIcon:GetHeight() == 12, "the release did not paint the written icon height")
-- At 12 px both 105% and 110% draw 13 px. The tag must still match the one write on release.
do
    local wrong = {}
    local function PercentDrag(route, steps)
        preview:Paint()
        group.left, group.bottom, group.width, group.height = 200, 200, 12, 12
        group:SetScale(2 / group:GetParent():GetEffectiveScale())
        assert(preview.grips:Attach(group) and edgeGrip:IsShown() and edgeGrip.point == "TOP")
        calls = {}
        P.SetMany = function(id, values) calls[#calls + 1] = values return setMany(id, values) end
        cursorX, cursorY, mouseDown, altDown = 400, 300, true, true
        edgeGrip:GetScript("OnMouseDown")(edgeGrip, "LeftButton")
        for step = 1, steps do
            cursorY = 300 + step
            edgeGrip:GetScript("OnUpdate")(edgeGrip)
            local tag = preview.grips.tag
            assert(tag:IsShown() and group:GetHeight() == 13 and firstIcon:GetHeight() == 13 and #calls == 0)
            local wanted = P.Tr("H %d%%"):format(100 + 5 * step)
            if tag.text:GetText() ~= wanted then
                wrong[#wrong + 1] = route .. " shows " .. tostring(tag.text:GetText()) .. " instead of " .. wanted
            end
        end
        mouseDown = false
        edgeGrip:GetScript(route)(edgeGrip, "LeftButton")
        P.SetMany, altDown = setMany, false
        local percent = 100 + 5 * steps
        assert(#calls == 1 and calls[1].auraEnemyCustom1HeightPercent == percent and calls[1].auraEnemyCustom1Size == nil
            and P.Get(ID, "auraEnemyCustom1HeightPercent") == percent and not edgeGrip:GetScript("OnUpdate"), route .. " percent write")
        assert(P.SetMany(ID, { auraEnemyCustom1HeightPercent = 100 }))
    end
    for _, route in ipairs({ "OnMouseUp", "OnUpdate" }) do
        PercentDrag(route, 1)
        PercentDrag(route, 2)
    end
    preview:Paint()
    assert(#wrong == 0, table.concat(wrong, ", "))
end
-- The corners: the icons grow live with the size (PreviewResize calls the
-- spec's step after each new value); the next paint draws the stored size again.
local cornerSpec = assert(Geometry.Spec(preview, group), "the custom aura group lost its resize spec")
local liveSize = cornerSpec.clamp(18, nil, true, 0)
assert(liveSize == 18 and firstIcon:GetWidth() == 12, "the corner spec's clamp drew the icons (a clamp only rounds)")
cornerSpec.step(liveSize)
assert(firstIcon:GetWidth() == 18 and firstIcon:GetHeight() == 18, "the group's icons do not follow its corner grip live")
preview:Paint()
assert(firstIcon:GetWidth() == 12 and P.Get(ID, "auraEnemyCustom1Size") == 12, "a live icon size outlived the paint")
local bar = assert(preview.kit.entries["enemy.CustomOneDurationBar"], "the duration bar has no handle").region
assert(not bar.keyX and not bar.keyY and Size.Keys(bar) == "auraEnemyCustom1DurationBarHeight",
    "the duration bar handle is not size only")
assert(P.NameplatesPreviewFocusKey("auraEnemyCustom1DurationBarHeight") == assert(preview.sizeBar:BoxFor("auraEnemyCustom1DurationBarHeight"))
    and preview.body._selectedHandle == bar, "FocusKey did not land on the duration bar height")
local barSpec = assert(Geometry.Spec(preview, bar), "the duration bar has no resize spec")
local _, capped, atLimit = barSpec.clamp(nil, 40, true, 0)
assert(barSpec.axes == "y" and capped == 12 and atLimit, "the duration bar grew past its icon")
assert(barSpec.write(nil, 5) and P.Get(ID, "auraEnemyCustom1DurationBarHeight") == 5, "the duration bar height was not written")
-- The selected neutral uses the hostile sample frame but owns its settings.
do
    assert(Workspace.Open("neutral"))
    mw:RunTimers(1000)
    local editor = assert(Workspace.ui.preview)
    editor.showAll, editor.targetSample = false, false
    assert(P.Set(ID, "neutralTargetMarker", false))
    P.NameplatesNav.SelectPart("classResource", { kind = "neutral", tab = "all" })
    mw:RunTimers(1000)
    local function Toggle(on)
        local group = assert(P.NameplatesAllSettings.Current(editor).groups["Class resource"])
        local switch = assert(group.header.homeSwitch)
        assert(group.header.homeKey == "neutralTargetClassResource" and switch:IsShown() and switch.enabled,
            "Neutral is missing its own class resource option")
        if switch.on ~= on then switch:Click("LeftButton") end
        mw:RunTimers(1000)
        assert(P.Get(ID, "neutralTargetClassResource") == on and P.Get(ID, "enemyTargetClassResource"),
            "Neutral class resource switch changed Enemy or failed to apply")
    end
    Toggle(false)
    Toggle(true)
    editor:Paint()
    assert(State.Get(editor, "target") and editor.samplesByPrefix.enemy.classResource:IsShown(),
        "selecting Class resource on Neutral did not preview the target with arrows disabled")
    assert(P.SetMany(ID, { neutralTargetClassResourceWidth = 94, neutralTargetClassResourceHeight = 8,
        neutralTargetClassResourceY = -10 }))
    editor:Paint()
    assert(P.NameplatesPreviewFocusKey("neutralTargetClassResourceY"), "Neutral has no class resource handle")
    local row = editor.body._selectedHandle
    local w, h = Size.Keys(row)
    assert(row:IsShown() and w == "neutralTargetClassResourceWidth" and h == "neutralTargetClassResourceHeight"
        and row:GetWidth() == 94 and row:GetHeight() == 8, "Neutral class resource size did not reach its preview")
    editor.kit:Nudge(0, 3)
    assert(P.Get(ID, "neutralTargetClassResourceY") == -7 and P.Get(ID, "enemyTargetClassResourceY") == resourceY + 2,
        "moving Neutral changed the Enemy row")
    Toggle(false)
    editor:Paint()
    assert(not row:IsShown(), "Neutral left a ghost row after disabling class resources")
    local section
    for _, spec in ipairs(P.NameplateSections) do if spec.key == "classResources" then section = spec end end
    assert(section and section.scopes.enemy and section.scopes.neutral, "Class resources missing from the Neutral options")
end
-- DoT sample buttons follow the active tab's DoT-color switch immediately on
-- scope changes (Enemy <-> Neutral <-> Friendly), before any setting refresh.
do
    local ui = Workspace.ui.preview
    local dotBar
    for _, child in ipairs({ ui.canvas:GetChildren() }) do
        if child:GetWidth() == 234 and child:GetHeight() == 26 then dotBar = child break end
    end
    assert(dotBar, "DoT sample bar missing from Nameplates preview canvas")
    Workspace.PickTab("enemy")
    assert(P.SetMany(ID, { enemyAuraColorsEnabled = true, neutralAuraColorsEnabled = false }))
    mw:RunTimers(1000)
    assert(dotBar:IsShown(), "DoT sample bar stayed hidden on Enemy with Enemy DoT colors enabled")
    Workspace.PickTab("neutral")
    assert(not dotBar:IsShown(), "DoT sample bar stayed visible on Neutral with Neutral DoT colors off")
    P.Refresh()
    mw:RunTimers(1000)
    Workspace.PickTab("enemy")
    assert(dotBar:IsShown(), "DoT sample bar stayed hidden returning to Enemy after Neutral refresh")
    Workspace.PickTab("friendly")
    assert(not dotBar:IsShown(), "DoT sample bar showed on Friendly which has no DoT health colors")
    Workspace.PickTab("enemy")
    assert(P.Set(ID, "enemyAuraColorsEnabled", false))
    mw:RunTimers(1000)
    assert(not dotBar:IsShown(), "DoT sample bar stayed visible after disabling Enemy DoT colors")
end
-- Friendly and Friendly NPC health bars share nameplateInfoDisplay with hostile styling:
-- value only (3), value+percent (4), Name only (5, hiding the handle), and native CVar flags in Keep mode (1).
do
    local ui = Workspace.ui.preview
    local savedNamesOnly, savedNPCs, savedMode = P.Get(ID, "friendlyNamesOnly"), P.Get(ID, "friendlyNPCs"), P.Get(ID, "enemyTextMode")
    local origGetCVar = env.C_CVar.GetCVar
    local nativeInfo = "1B" -- Blizzard array CVar byte 2 = 64 + 2 (value only, no percent)
    env.C_CVar.GetCVar = function(name)
        if name == "nameplateInfoDisplay" then return nativeInfo end
        return origGetCVar(name)
    end
    assert(P.SetMany(ID, { friendlyNamesOnly = 4, friendlyNPCs = 2 }))
    for _, scope in ipairs({ "friendly", "friendlyNpc" }) do
        Workspace.PickTab(scope)
        local sample = ui.samplesByPrefix.friendly
        assert(P.Set(ID, "enemyTextMode", 3))
        ui:Paint()
        local text3 = sample.value:GetText()
        assert(sample.healthText:IsShown() and text3 ~= "" and not text3:find("%", 1, true),
            scope .. " mode 3 still showed percent: " .. tostring(text3))
        assert(P.Set(ID, "enemyTextMode", 4))
        ui:Paint()
        local text4 = sample.value:GetText()
        assert(sample.healthText:IsShown() and text4:find("%%", 1) and text4 ~= "100%",
            scope .. " mode 4 omitted health value: " .. tostring(text4))
        assert(P.Set(ID, "enemyTextMode", 5))
        ui:Paint()
        assert(not sample.healthText:IsShown(), scope .. " mode 5 (Name only) still offered a healthText handle")
        assert(P.NameplatesEditorLayers.Blocked(ui, "healthText") == "enemyTextMode",
            scope .. " mode 5 did not report enemyTextMode as the healthText disabled reason")
        assert(P.Set(ID, "enemyTextMode", 1))
        ui:Paint()
        local text1 = sample.value:GetText()
        assert(sample.healthText:IsShown() and text1 ~= "" and not text1:find("%", 1, true),
            scope .. " Keep mode ignored native nameplateInfoDisplay flags: " .. tostring(text1))
    end
    env.C_CVar.GetCVar = origGetCVar
    assert(P.SetMany(ID, { friendlyNamesOnly = savedNamesOnly, friendlyNPCs = savedNPCs, enemyTextMode = savedMode }))
    Workspace.PickTab("enemy")
    ui:Paint()
end
-- PvP/group marker handle follows the active player scope only: group pointer on
-- Friendly, arena options on Enemy, per-side objectives on their player scope, never NPCs.
do
    local ui = Workspace.ui.preview
    local savedNamesOnly, savedNPCs = P.Get(ID, "friendlyNamesOnly"), P.Get(ID, "friendlyNPCs")
    assert(P.SetMany(ID, { friendlyNamesOnly = 4, friendlyNPCs = 2 }))
    local function ShownOn(scope)
        Workspace.PickTab(scope)
        ui:Paint()
        local sample = ui.samplesByPrefix[(scope == "enemy" or scope == "neutral") and "enemy" or "friendly"]
        return sample.pvpMarker ~= nil and sample.pvpMarker:IsShown() == true
    end
    local function AssertOnly(label, expected)
        for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
            local got = ShownOn(scope)
            assert(got == (scope == expected), label .. ": scope " .. scope .. " pvpMarker=" .. tostring(got))
        end
    end
    assert(P.SetMany(ID, {
        nameplateGroupPointer = true, nameplateArenaNumbers = false, nameplateArenaSpecs = false,
        enemyNameplateObjectives = false, friendlyNameplateObjectives = false,
    }))
    AssertOnly("group pointer only", "friendly")
    assert(P.SetMany(ID, { friendlyNamesOnly = 2 }))
    AssertOnly("native names only", nil)
    assert(P.SetMany(ID, { friendlyNamesOnly = 4 }))
    assert(P.SetMany(ID, { nameplateGroupPointer = false, nameplateArenaNumbers = true }))
    AssertOnly("arena numbers only", "enemy")
    assert(P.SetMany(ID, { nameplateArenaNumbers = false, enemyNameplateObjectives = true }))
    AssertOnly("enemy objectives only", "enemy")
    assert(P.SetMany(ID, { enemyNameplateObjectives = false, friendlyNameplateObjectives = true }))
    AssertOnly("friendly objectives only", "friendly")
    assert(P.SetMany(ID, {
        friendlyNameplateObjectives = false, friendlyNamesOnly = savedNamesOnly, friendlyNPCs = savedNPCs,
    }))
    Workspace.PickTab("enemy")
    ui:Paint()
end
do
    local ui = Workspace.ui.preview
    local sample = ui.samplesByPrefix.enemy
    local shared = Suite.NameplateText.Shared
    local baseline = 0
    Suite.NameplateText.Shared = function(view)
        local font = Suite.CopyValue(shared(view) or {})
        font.fontBaselineOffset = baseline
        return font
    end
    assert(P.SetMany(ID, { enemyLook = 4, enemyPlateNameOnly = true, enemyNameRelativeAnchor = 6, enemyCenterName = false,
        enemyNameOffsetY = 0, enemyMirrorHeader = false }))
    ui:Paint()
    local point, _, rel, _, y = sample.name:GetPoint()
    assert(sample.metrics.nameOnlyScope and point == Suite.AnchorPoints[5] and rel == point, "custom name-only anchor lost")
    baseline = 4
    ui:Paint()
    assert(select(5, sample.name:GetPoint()) == y + baseline, "shared baseline lost")
    Suite.NameplateText.Shared = shared
    assert(P.SetMany(ID, { enemyPlateNameOnly = false, enemyNameRelativeAnchor = 1 }))
    ui:Paint()
end
-- A selected handle and the canvas receive the same press before the window.
-- A preview that consumes it leaves the whole settings window stuck open.
do
    local ui = Workspace.ui.preview
    local body = ui.kit.owner
    local function PassEscape(frame)
        local propagate, original = nil, frame.SetPropagateKeyboardInput
        frame.SetPropagateKeyboardInput = function(_, value) propagate = value end
        MenuWorld.FireScript(frame, "OnKeyDown", "ESCAPE")
        frame.SetPropagateKeyboardInput = original
        assert(propagate == true, "Nameplates swallowed Escape before it reached the settings window")
    end
    local function CloseMenu(handle)
        assert(M.frame:IsShown() and M.activeKey == "suite_nameplates")
        if handle then PassEscape(handle) end
        PassEscape(body)
        assert(not ui.kit:Selected(), "Escape kept a preview selection")
        MenuWorld.FireScript(M.frame, "OnKeyDown", "ESCAPE")
        -- Older hosts leave the final close to Blizzard's CloseSpecialWindows.
        if M.frame:IsShown() then
            local registered = false
            for _, name in ipairs(env.UISpecialFrames) do registered = registered or name == "MSUF2_Window" end
            assert(registered, "settings missing from the native close pass")
            M.frame:Hide()
        end
        mw:RunTimers(1000)
        assert(not M.frame:IsShown(), "Escape reopened the settings window")
    end
    ui:Select(nil)
    CloseMenu()
    M.Open("suite_nameplates")
    assert(Workspace.Open("enemy"))
    mw:RunTimers(1000)
    ui = Workspace.ui.preview
    body = ui.kit.owner
    local handle = assert(ui.samplesByPrefix.enemy.bar)
    ui:Select(handle)
    assert(ui.kit:Selected() == handle)
    CloseMenu(handle)
end
-- The Blizzard card preserves the user's layout for switching back. Only a
-- styled plate uses it. The Forever badge sits outside the native bar.
do
    assert(Workspace.Open("enemy"))
    local ui = Workspace.ui.preview
    local sample = ui.samplesByPrefix.enemy
    local savedSetup, setup = env.NamePlateSetupOptions, {}
    env.NamePlateSetupOptions = setup
    setup.horizontalScale, setup.verticalScale, setup.insetWidth = 1, 1, 12
    setup.useClassicHealthBar, setup.useClassicCastBar = false, false
    setup.unitNameAnchorStyle, setup.playerLevelDiffWidth = 1, 28
    assert(P.SetMany(ID, { enemyLook = 3, enemy = true, enemyBarGeometry = 1, enemyPlateSize = 1,
        enemyPlateNameOnly = false, enemyHealthOffsetY = 9, enemyHealthWidthDelta = 8, enemyHealthHeightDelta = 6,
        enemyAurasOffsetX = 7, enemyRaidIconOffsetX = -15, enemyRaidRelativeAnchor = 1 }))
    local function Check(styled)
        ui:Paint()
        local native = flavor == "Forever" and 166 or 206
        assert(sample.bar:GetWidth() == native + (styled and 8 or 0), "the external badge consumed health width")
        assert(select(5, sample.bar:GetPoint()) == (styled and 8 or -4), "preview applied the wrong health displacement")
        assert(select(4, sample.auras:GetPoint()) == (styled and 7 or 0), "preview applied a stale debuff offset")
        assert(select(4, sample.raid:GetPoint()) == (styled and -15 or 0), "preview applied a stale raid offset")
    end
    Check(true)
    assert(P.SetMany(ID, P.NameplatesLooks.Values(2), "Blizzard"))
    Check(false)
    setup.unitNameAnchorStyle, setup.healthTextInsideBarWhenNameAboveHealthBar = 2, flavor == "Forever"
    setup.nameJustificationWhenAboveHealthBar = flavor == "Forever" and "CENTER" or "LEFT"
    ui:Paint()
    local point, parent, relative, x = sample.name:GetPoint()
    assert(point == "BOTTOMLEFT" and parent == sample.bar and relative == "TOPLEFT" and x == 0,
        "an above-bar label inherited the inside-bar inset")
    if flavor == "Forever" then
        assert(sample.nameText:GetWidth() == sample.bar:GetWidth() and sample.name:GetWidth() == sample.bar:GetWidth(),
            "a centered name above the bar still reserved space for the external badge or the health text")
    end
    -- A short percent and a longer localized health value leave different room.
    local measure = sample.value.GetStringWidth
    setup.healthTextInsideBarWhenNameAboveHealthBar = false
    for _, width in ipairs({ 17, 61 }) do
        sample.value.GetStringWidth = function() return width end
        for anchor = 1, 2 do
            setup.unitNameAnchorStyle = anchor
            ui:Paint()
            local span = sample.bar:GetWidth() - (anchor == 1 and 10 or 6) - width
            assert(sample.nameText:GetWidth() == span and sample.name:GetWidth() == span,
                "a native name reserved a fixed estimate for the sample's health value")
        end
    end
    sample.value.GetStringWidth = measure
    setup.unitNameAnchorStyle, setup.healthTextInsideBarWhenNameAboveHealthBar = 1, flavor == "Forever"
    assert(P.Get(ID, "enemyHealthOffsetY") == 9 and P.Get(ID, "enemyRaidIconOffsetX") == -15)
    assert(P.SetMany(ID, { enemyLook = 3 }))
    Check(true)
    if flavor == "Forever" then
        assert(P.SetMany(ID, { enemyLevelEnabled = true, enemyLevelAppearance = 2,
            enemyLevelOffsetX = 12, enemyLevelOffsetY = -7, enemyControlAuraOffsetX = 9, enemyControlAuraOffsetY = 4 }))
        ui:Paint()
        local _, owner, _, x, y = sample.control:GetPoint()
        assert(sample.level:IsShown() and owner == sample.level and x == 14 and y == 4,
            "control row did not follow the displaced native badge")
    end
    env.NamePlateSetupOptions = savedSetup
end
-- Both tabs share a sample, but each cast uses the active type's own health colors.
for _, scope in ipairs({ "enemy", "neutral" }) do
    Workspace.PickTab(scope)
    local ui = Workspace.ui.preview
    local sample = ui.samplesByPrefix.enemy
    local normal, locked = scope == "enemy" and "ff00ff" or "12abcd", scope == "enemy" and "00ff00" or "ef3412"
    assert(P.SetMany(ID, { [scope .. "CastHealthColors"] = true, [scope .. "CastHealthInterruptible"] = normal,
        [scope .. "CastHealthLocked"] = locked, [scope .. "InterruptFeedbackEnabled"] = true }))
    assert(Tools.SetSample(ui, "castingSample", false))
    local base = sample.healthFillColor
    assert(Tools.SetSample(ui, "castingSample", true) and sample.cast:IsShown() and sample.healthFillColor == normal, scope .. " cast")
    assert(Tools.SetSample(ui, "interruptedSample", true) and sample.healthFillColor == base, scope .. " interrupted")
    assert(Tools.SetSample(ui, "interruptedSample", false) and sample.healthFillColor == normal, scope .. " resumed")
    assert(Tools.SetSample(ui, "uninterruptibleSample", true) and sample.healthFillColor == locked, scope .. " locked")
    assert(Tools.SetSample(ui, "castingSample", false) and sample.healthFillColor == base, scope .. " ended")
end
print("ok Nameplates true preview (" .. flavor .. ")")
