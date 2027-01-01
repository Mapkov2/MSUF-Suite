-- All nameplates on the real host (NameplatesLooks.lua, NameplatesWorkspace.lua, NameplatesMultiPreview.lua, NameplatesTopBar.lua).
-- Check tabs and controls, setup presets, card and tile selection, undo, Classic placement and Current look.
-- Check preview navigation, both Layout orders and card wrapping in a narrow column.
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local Emulator = assert(loadfile(host .. "/tools/tests/encoding_util_emulator.lua"))()
local function RealEnums(env)
    if rawget(env.Enum, "CompressionMethod") == Emulator.CompressionMethod then return end
    env.Enum = setmetatable({ CompressionMethod = Emulator.CompressionMethod, CompressionLevel = Emulator.CompressionLevel },
        { __index = env.Enum })
end
local function InstallLineMethods(world)
    -- Flushing the real menu callbacks after Undo also refreshes the host's class power.
    world.env.UnitPowerMax = function() return 5 end
    world.env.UnitPower = function() return 3 end
    world.env.C_EncodingUtil = Emulator.New()
    RealEnums(world.env)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, beforeCore = InstallLineMethods })
local env, M, world = mw.env, mw.M, mw.world
RealEnums(env)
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
env.GetCursorPosition, env.IsMouseButtonDown = function() return 400, 300 end, function() return false end
env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = function() end }
local Load
env.C_AddOns = {
    GetAddOnMetadata = function() end,
    IsAddOnLoaded = function(name)
        local loaded = (name:find("^MSUF") ~= nil or name:find("^MidnightSimpleUnitFrames") ~= nil)
            and name ~= "MSUF_Suite_Presets"
        return loaded, loaded
    end,
    DoesAddOnExist = function(name) return name:find("^MSUF_Suite") ~= nil end,
    GetAddOnEnableState = function() return 2 end,
    -- The setup presets load on demand, as in the client.
    LoadAddOn = function(name)
        if name == "MSUF_Suite_Presets" then Load(name, {}) return true end
        return false, "MISSING"
    end,
    GetNumAddOns = function() return 0 end,
}
function Load(addon, namespace)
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

local ID, Tr = "nameplates", P.Tr
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
end
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
local function X(frame) return select(4, frame:GetPoint(1)) end

-- Count work during each gallery read only. Menu history and the explicit reference below can prepare profiles.
local layoutReads, preparations = 0, 0
local readLayout = Suite.Presets.LayoutModules
Suite.Presets.LayoutModules = function(...)
    layoutReads = layoutReads + 1
    local prepare = Suite.ProfileIO.PrepareTable
    Suite.ProfileIO.PrepareTable = function(...)
        preparations = preparations + 1
        return prepare(...)
    end
    local modules = readLayout(...)
    Suite.ProfileIO.PrepareTable = prepare
    return modules
end
-- Class Style on: a card's color batch clears it (Suite.lua StoreValues), Current look must bring it back.
assert(P.SetMany(ID, { enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4, enemy = true, friendly = true,
    classStyle = true, enemyCenterName = true, enemyCastIconRelativeAnchor = 5 }))
-- A host may install the background crop as the canvas size script before the editor binds input.
local hostChrome, resized = M.PreviewHelpers.ApplyPreviewChrome, {}
M.PreviewHelpers.ApplyPreviewChrome = function(frame, kind, ...)
    if kind == "canvas" then
        local previous = frame:GetScript("OnSizeChanged")
        frame:SetScript("OnSizeChanged", function(self, ...)
            if previous then previous(self, ...) end
            resized[self] = true
        end)
    end
    return hostChrome(frame, kind, ...)
end
Check(M.SelectPage("suite_nameplates"), "the Nameplates page did not open")
M.PreviewHelpers.ApplyPreviewChrome = hostChrome
mw:RunTimers(1000)
local opening = P.NameplatesWorkspace.ui.preview
Check(P.NameplatesWorkspace.Tab() == "enemy" and not opening.groupPreviewEnabled, "direct click must open Enemy")
Check(opening.samplesByPrefix and opening.samplesByPrefix.enemy and not opening.samplesByPrefix.friendly,
    "the first visit must construct only the interactive enemy sample")
Check(not opening.groupPreview and not opening.looksPage and layoutReads == 0, "direct click loaded the overview")
-- A retained page can be wider than the visible scroll area. Deliver the resize notifications
-- after each setter returns, including the host's sticky header hook before the editor fits.
do
    local section = opening.body:GetParent()
    local fixed, header = opening.expander.fixedHeaderRecord, P.NameplatesWorkspace.ui
    -- A dock can flatten the levels of siblings even when their dimensions stay unchanged.
    opening.tools:SetFrameLevel(opening.canvas:GetFrameLevel())
    opening:Layout(true)
    Check(opening.tools:GetFrameLevel() == opening.canvas:GetFrameLevel() + 30, "the preview can intercept Fit after docking")
    local scroll, getWidth = M.scrollFrame, M.scrollFrame.GetWidth
    local setSize, setWidth, changes = section.SetSize, section.SetWidth, 0
    local function Count(set)
        return function(self, ...)
            local before = self:GetWidth()
            set(self, ...)
            if self:GetWidth() ~= before then changes = changes + 1 end
        end
    end
    section.SetSize, section.SetWidth = Count(setSize), Count(setWidth)
    local initial = fixed.originalWidth + 2 * header.builder.x
    for _, visible in ipairs({ initial - .2, 1049.5, 1472, initial }) do
        scroll.GetWidth = function() return visible end
        local function Resize()
            MenuWorld.FireScript(section, "OnSizeChanged", section:GetWidth(), section:GetHeight())
        end
        Resize()
        changes = 0
        Resize()
        Check(changes == 0, "the preview and the host keep undoing each other's width")
        local wanted = math.floor(visible - 2 * header.builder.x)
        Check(section:GetWidth() == wanted and fixed.originalWidth == wanted and header.head:GetWidth() == wanted,
            "the pinned preview and the tabs must both fit the viewport")
    end
    scroll.GetWidth, section.SetSize, section.SetWidth = getWidth, setSize, setWidth
end
local paint, singlePaints = P.NameplatesEditor.Paint, 0
P.NameplatesEditor.Paint = function(editor)
    if not editor.groupPreviewEnabled then singlePaints = singlePaints + 1 end
    return paint(editor)
end
Click(P.NameplatesWorkspace.ui.selector.buttons[1])
Check(P.NameplatesWorkspace.Tab() == "all" and opening.groupPreviewEnabled, "All jumped back to Enemy on click")
P.NameplatesEditor.Paint = paint
Check(singlePaints == 0, "opening All rendered an outgoing single plate")
Check(layoutReads == 0, "opening All decoded setup profiles during the click")
local pending = assert(opening.looksPage)
Check(not opening.groupPreview or #opening.groupPreview.samples == 0, "building the page created plates during the click")
Check(not pending.built, "overview finished before its setup profiles")
Check(M.SelectPage("home"), "cannot leave before the next frame")
mw:RunTimers(1000)
Check(not pending.built and layoutReads == 0, "the hidden overview decoded setup profiles")
Check(not opening.groupPreview or #opening.groupPreview.samples == 0, "leaving the page kept building plates")
Check(M.SelectPage("suite_nameplates"), "cannot reopen an interrupted overview")
mw:RunTimers(1000)
-- The menu takes the Suite's undo baseline when it opens; this world opens no window.
assert(M.SyncExternalHistoryState(), "no undo baseline")
local Workspace, Looks, Multi = P.NameplatesWorkspace, P.NameplatesLooks, P.NameplatesMultiPreview
local ui = assert(Workspace.ui, "the Nameplates page has no workspace")
local preview = assert(ui.preview, "the workspace does not know its editor")
preview.body:SetSize(1300, 640)
preview:Layout()

-- Personal has its own sample and leaves the last real plate type intact.
do
    local previous = Workspace.Kind()
    Workspace.PickTab("personal")
    mw:RunTimers(1000)
    local personal = assert(preview.personalPage, "the personal tab has no preview")
    Check(Workspace.Tab() == "personal" and Workspace.Kind() == previous, "personal changed the selected plate type")
    Check(personal.frame:IsVisible() and not preview.canvas:IsShown() and not preview.inspector:IsShown()
        and not preview.elementPanel:IsShown() and not ui.copy:IsShown() and not ui.reset:IsShown(), "other plate UI on personal tab")
    local function Available(key)
        return P.RuleEnabled("nameplates", P.catalog.nameplates.rules[key], nil, true, true)
    end
    Check(not Available("nameplatePersonalTexture") and not Available("nameplatePersonalAuraSize"),
        "unused personal texture and aura size should explain the prerequisite")
    if P.supportsDropdownPreview then
        local row = personal.rowByKey.nameplatePersonalAuras
        local hover = assert(row.widgets[1]._msuf2DropdownPaint, "personal aura choice has no preview")
        hover(2)
        Check(personal.buffs[1] and personal.buffs[1]:IsVisible(), "personal aura sample ignored buffs")
        hover(3)
        Check(not personal.buffs[1]:IsVisible() and personal.debuffs[1]:IsVisible(), "personal aura sample did not switch rows")
        hover(nil)
        Check(not personal.debuffs[1]:IsVisible() and P.Get("nameplates", "nameplatePersonalAuras") == 1, "personal aura cancel failed")
    end
    local function Change(values)
        assert(P.SetMany("nameplates", values))
        mw:RunTimers(1000)
    end
    Change({ nameplatePersonalStyle = 3, nameplatePersonalAuras = 4, nameplatePersonalAuraCount = 3, nameplatePersonalAuraSize = 24 })
    Check(Available("nameplatePersonalAuraSize"), "active personal aura controls are disabled")
    Check(personal.health:GetHeight() == 10 and personal.power:GetHeight() == 5, "compact personal bars missing")
    Check(personal.buffs[3]:IsVisible() and personal.debuffs[3]:IsVisible() and personal.buffs[3]:GetWidth() == 24,
        "personal aura rows, count or size did not update")
    Change({ nameplatePersonalAuraCount = 12, nameplatePersonalAuraSize = 40 })
    preview.body:SetSize(550, 420)
    preview:Layout()
    Check(personal.debuffs[12]:IsVisible() and personal.sample:GetWidth() * personal.sample:GetScale() <= personal.preview:GetWidth()
        and personal.panel:GetHeight() + personal.preview:GetHeight() <= 420, "large aura rows do not fit a narrow preview")
    preview.body:SetSize(1300, 640)
    preview:Layout()
    Check(personal.panel:GetWidth() + personal.preview:GetWidth() <= 1300, "personal panel covers preview")
    Change({ nameplatePersonalAuras = 3, nameplatePersonalAuraCount = 1 })
    Check(not personal.buffs[1]:IsVisible() and personal.debuffs[1]:IsVisible() and not personal.debuffs[2]:IsVisible(), "stale personal icons")
    Change({ nameplatePersonalStyle = 2 })
    Check(Available("nameplatePersonalTexture"), "selected Suite texture control is disabled")
    Change({ nameplatePersonalEnabled = false })
    Check(not Available("nameplatePersonalStyle"), "personal controls ignored the styling switch")
    Check(not personal.debuffs[1]:IsVisible() and personal.power:GetHeight() > 5, "disabled styling left the sample modified")
    Change({ nameplatePersonalEnabled = true, nameplatePersonalStyle = 1, nameplatePersonalAuras = 1,
        nameplatePersonalAuraCount = 6, nameplatePersonalAuraSize = 20 })
    Workspace.PickTab("enemy")
    Check(not personal.frame:IsShown() and preview.canvas:IsVisible() and ui.copy:IsShown(), "personal blocked enemy editor")
    assert(P.NameplatesNav.Reveal("nameplatePersonalAuraSize"))
    Check(Workspace.Tab() == "personal" and personal.frame:IsVisible(), "search did not reopen personal")
    assert(P.NameplatesNav.Reveal("enemyCastHeight"))
    Check(Workspace.Tab() == "enemy" and not personal.frame:IsShown(), "ordinary search did not exit personal")
    Click(ui.selector.buttons[1])
    mw:RunTimers(1000)
    Check(Workspace.Tab() == "all" and preview.groupPreviewEnabled, "All jumped back after the host refreshed")
    assert(M.SyncExternalHistoryState())
end
-- 1. the first visit.
local tabs = {}
for _, button in ipairs(ui.selector.buttons or {}) do tabs[#tabs + 1] = button._msuf2Value end
Check(table.concat(tabs, " ") == "all enemy neutral friendly friendlyNpc personal", "the tabs are " .. table.concat(tabs, " "))
Check(Workspace.Tab() == "all" and preview.groupPreviewEnabled, "the explicit All tab did not reopen")
Check(not preview.samplesByPrefix.friendly, "opening All built an invisible friendly plate")
local page = assert(preview.looksPage, "All nameplates has no look column")
if not page.built then
    MenuWorld.FireScript(page.frame, "OnShow")
    mw:RunTimers(1000)
end
Check(page.built and layoutReads == 2, "visible overview did not finish loading both setup profiles")
Check(preparations == 0, "gallery prepared entire profiles " .. preparations .. " times")
page.frame.clip:SetWidth(page.frame:GetWidth())
page:Layout()
if not page.picturesBuilt then
    page:Refresh(true)
    Check(page.cards[1].picture.scene and not page.cards[2].picture.scene, "cold paint built several plate cards at once")
    mw:RunTimers(1000)
    Check(page.picturesBuilt and page.cards[#page.cards].picture.scene, "deferred plate pictures did not finish")
end
page:Refresh(true)
-- Reopening a settled overview must reuse the scenes and drain deferred work.
do
    mw:RunTimers(1000)
    local frames = #world.widgets.frames
    local scene = assert(page.cards[1].picture.scene)
    for visit = 1, 3 do
        Check(M.SelectPage("home"), "could not leave the overview")
        mw:RunTimers(1000)
        Check(M.SelectPage("suite_nameplates"), "could not reopen the overview")
        mw:RunTimers(1000)
        Check(Workspace.ui.preview == preview and preview.looksPage == page and page.cards[1].picture.scene == scene,
            "a repeated menu click rebuilt the preview")
        Check(#world.widgets.frames == frames, "a repeated menu click allocated more frames")
        Check(preview.body:IsVisible() and preview.groupPreviewEnabled and page.frame:IsVisible(), "the overview did not return")
    end
end
Check(page.frame:IsShown() and not preview.elementPanel:IsShown() and not preview.inspector:IsShown(),
    "All nameplates shows the parts list or the settings")
-- The module switch (Menu/ModuleSwitch.lua) stands at the edge on All nameplates; Layout follows its label.
Check(not ui.copy:IsShown() and not ui.reset:IsShown() and ui.enableSwitch:IsShown()
    and select(2, ui.copyAnchor:GetPoint(1)) == ui.enableSwitch.text,
    "All nameplates shows Reset or Copy, or Layout does not follow the module switch")
-- One corner at the edge: the host's own TOPLEFT left in place stretched the switch across the row.
Check(select(3, ui.enableSwitch:GetPoint(1)) == "TOPRIGHT" and ui.enableSwitch:GetPoint(2) == nil
    and ui.enableSwitch:GetWidth() == 64, "the module switch is stretched or off the edge")
-- Its click area covers the label at its left and the track, not the empty room right of the track.
do
    local hit, switch = ui.enableSwitch._msuf2LabelHit, ui.enableSwitch
    local point, owner, relative = hit:GetPoint(1)
    Check(point == "RIGHT" and owner == switch and relative == "RIGHT"
        and hit:GetWidth() >= switch.text:GetWidth() + 8 + switch:GetWidth(), "the module switch's label is not clickable")
end
Check(X(page.frame) + page.frame:GetWidth() <= X(preview.canvas), "the looks and the preview overlap")
-- The zoom tools under the preview of every plate type: Fit, 100%, - and +; no Snap (nothing moves here).
do
    local fit, zoomIn = preview.zoomControls[1][1], preview.zoomControls[4][1]
    Check(preview.tools:IsShown() and not preview.snapButton:IsShown(), "All nameplates has no zoom tools, or a Snap")
    Click(zoomIn)
    Check(preview.zoom > 1 and preview.stage:GetScale() > 1, "+ did not zoom the preview of every plate type")
    Click(fit)
    Check(preview.zoom == 1, "Fit did not bring the preview of every plate type back")
end

Check(not M.PageHasReset("suite_nameplates"), "the host adds a second page reset")
Check(preview.zoomHelp and preview.zoomHelp:IsShown(), "missing preview help")
local lastX
for _, index in ipairs({ 3, 4, 1, 6 }) do
    local button = preview.zoomControls[index][1]
    Check(button:GetPoint() == "TOPRIGHT" and (not lastX or X(button) > lastX), "wrong zoom toolbar order")
    lastX = X(button)
end
Check(not preview.zoomControls[2][1]:IsShown(), "extra 100% button")
Check(preview.overviewSnap and preview.overviewSnap:IsShown(), "missing overview snap preference")
local snap = P.PreviewSnap.Enabled()
Click(preview.overviewSnap)
Check(P.PreviewSnap.Enabled() ~= snap, "overview snap did not change the editor preference")
Click(preview.overviewSnap)
Check(preview.animateButton and preview.animateButton:IsShown(), "missing Animate")
Click(preview.animateButton)
Check(preview.groupAnimating and preview.groupPreview.samples[1].sample.animateCast, "target cast is still static")
local target = preview.groupPreview.samples[1].sample
local overview = preview.groupPreview
for index, record in ipairs(overview.samples) do
    local plate = record.sample
    Check((plate.cast ~= nil) == (index == 1), "wrong fixed cast role for sample " .. index)
    Check(not plate.targetPair and not plate.primaryArrow and not plate.rightArrow, "display sample built drag handles")
    Check(#plate.buffs.icons == 0 and #plate.control.icons == 0, "overview built icons for a hidden aura row")
    Check(#plate.auras.icons == (index <= 4 and 3 or 0), "wrong debuffs on plate " .. index)
end
do
    local canvas = preview.canvas
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local function Resize(width, height)
        canvas:SetSize(width, height)
        MenuWorld.FireScript(canvas, "OnSizeChanged", width, height)
        return overview.frame:GetScale()
    end
    local image = canvas._msuf2PreviewCanvasImage
    local coords, apply
    if image then
        apply = image.SetTexCoord
        image.SetTexCoord = function(self, ...)
            coords = { ... }
            return apply(self, ...)
        end
    end
    resized[canvas] = nil
    local full = Resize(720, 600)
    Check(resized[canvas], "the editor replaced the host canvas size handler")
    if image then
        Check(coords and #coords == 4 and coords[1] > 0 and coords[2] < 1 and coords[3] == 0 and coords[4] == 1,
            "the nameplate scene kept the short canvas crop after docking")
        image.SetTexCoord = apply
    end
    Check(Resize(1, 1) == full, "a transient canvas size collapsed the overview")
    Check(Resize(360, 300) < full, "the overview missed the final canvas size")
    Resize(w, h)
end
Check(overview.hint:IsShown() and overview.hint:GetParent() == preview.canvas
    and overview.hint:GetText() == Tr("Click a nameplate to change only that kind"), "missing canvas hint")
do
    local config = setmetatable({
        enemyTextMode = 3, enemyMirrorHeader = false, enemyHealthTextOffsetX = 0,
        targetScaleEnabled = true, targetScalePercent = 100,
        enemyNpcAuraMode = 2, enemyNpcDebuffs = false, enemyPlayerAuraMode = 2, enemyPlayerDebuffs = true,
        friendlyLook = 1, friendlyNamesOnly = 2, friendlyNameColorEnabled = false, friendlyNameClassColor = 2,
    }, { __index = P.S.Config(ID) })
    local function Paint() P.NameplatesPreviewState.PaintWith(config, Multi.Paint, preview) end
    Paint()
    local base, healthX = target.cell:GetScale(), X(target.healthText)
    local value = P.NameplatesPreviewLayout.HealthValue(53)
    Check(target.value:GetText() == value and target.healthText:GetPoint() ~= "BOTTOMLEFT",
        "overview target overwrote the health format or forced a mirrored header")
    Check(not target.auras:IsShown() and overview.samples[4].sample.auras:IsShown(), "overview ignored debuff settings")
    local friendly = overview.samples[6].sample
    local r, g, b = friendly.nameText:GetTextColor()
    Check(r == .25 and g == .78 and b == .92 and not friendly.peers, "overview missed friendly class color")
    config.enemyTextMode, config.targetScalePercent, config.friendlyNameClassColor = 4, 120, 3
    config.enemyHealthTextOffsetX = 11
    Paint()
    Paint()
    Check(X(target.healthText) == healthX + 11, "overview lost the health text offset")
    Check(target.value:GetText() == value .. " 53%" and math.abs(target.cell:GetScale() - base * 1.2) < .001,
        "overview lost combined health or target scale on repaint")
    r, g, b = friendly.nameText:GetTextColor()
    Check(r == 1 and g == 1 and b == 1, "overview kept a stale friendly class color")
    config.enemyTextMode, config.enemyNpcDebuffs = 2, true
    Paint()
    Check(target.value:GetText() == "53%", "overview lost percent health")
    for i = 1, 4 do
        Check(overview.samples[i].sample.auras:IsShown(), "enemy has no enabled aura sample " .. i)
    end
    preview:Paint()
end
Check(target.cell:GetScale() > overview.samples[2].sample.cell:GetScale(), "target has no emphasis")
Check(page.cards[3].name:GetScale() > 1, "look titles are too small")
P.NameplatesPreviewLayout.TickCast(target, 1)
preview:Paint()
Check(target.castElapsed == 1 and target.animateCast and not page.cards[3].picture.scene.plates[1].sample.animateCast,
    "repaint restarted the overview cast or animated a look card")
Click(preview.animateButton)
Check(not preview.groupAnimating and not preview.groupPreview.samples[1].sample.animateCast, "target cast did not stop")
do
    local config = P.S.Config(ID)
    local enabled = config.enemySkinEnabled
    config.enemySkinEnabled = false
    Click(preview.animateButton)
    Check(not target.cell:IsShown() and not preview.motion.armed and not preview.motion.movers.cast,
        "Animate kept the hidden target cast running")
    config.enemySkinEnabled = enabled
    Click(preview.animateButton)
end
for _, index in ipairs({ 6, 7 }) do
    local sample = preview.groupPreview.samples[index].sample
    Check(sample.name:GetScale() > 1.4, "friendly name sample is too small")
end

-- 2. the cards and what they write.
local names = {}
for _, frame in ipairs(page.cards) do names[#names + 1] = frame.card.name end
local classic = flavor == "Forever"
local titles = "Current look, MSUF Default, Modern Dark, Candies, MSUF Blizzard, Blizzard"
Check(table.concat(names, ", ") == titles .. (classic and ", Classic" or ""), "the cards are " .. table.concat(names, ", "))
local screenshotLook = Looks.Values("foreverClassic")
Check((screenshotLook ~= nil) == classic, "the Forever Classic look leaked to Retail or is missing")
if screenshotLook then
    for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        Check(screenshotLook[kind .. "Look"] == 3 and screenshotLook[kind .. "BorderColor"] == "bd9958"
            and screenshotLook[kind .. "OutlineMode"] == 3 and screenshotLook[kind .. "RoundedHealth"]
            and screenshotLook[kind .. "LevelAppearance"] == 1 and screenshotLook[kind .. "LevelElite"]
            and screenshotLook[kind .. "NativeCastFillColor"] == "83b0b5",
            "Classic did not apply the rounded gold outline and the ringed level number for " .. kind)
    end
    -- The reference: the name centered above, the ringed level just right of the bar's end (anchor 7 = Right).
    for _, kind in ipairs({ "enemy", "neutral" }) do
        Check(screenshotLook[kind .. "BaseFillEnabled"] and screenshotLook[kind .. "BaseFillColor"] == "3f9be2"
            and screenshotLook[kind .. "CenterName"] and screenshotLook[kind .. "LevelEnabled"]
            and P.Suite.NameplateStyle.Anchors[screenshotLook[kind .. "LevelAnchor"]] == "RIGHT"
            and screenshotLook[kind .. "LevelOffsetX"] == 13 and screenshotLook[kind .. "LevelOffsetY"] == 0,
            "Classic loses the centered name or the ringed level right of the bar for " .. kind)
    end
    Check(screenshotLook.nativeStyle == nil and screenshotLook.enemyHealthWidthDelta == nil
        and screenshotLook.enemyRaidIcon == nil, "Classic changes layout or visibility")

end
-- Card pictures: the enemy with its cast and the neutral, drawn by the preview painters with the card's values.
-- (The world's securecallfunction calls straight through: a painter error fails this contract.)
page:Refresh(true)
for _, frame in ipairs(page.cards) do
    local scene = frame.picture.scene
    Check(scene and #scene.plates == 2 and scene.plates[1].sample.cell:IsShown() and scene.plates[2].editor.scope == "neutral",
        frame.card.name .. " has no picture of an enemy and a neutral")
end
for _, frame in ipairs(page.cards) do
    Check(frame.name._msuf2FontRole == "card", frame.card.name .. " needs a bold title")
    local plates = frame.picture.scene.plates
    Check(plates[1].sample.cast and not plates[2].sample.cast, "wrong castbars in card " .. frame.card.name)
    for _, entry in ipairs(plates) do
        local plate = entry.sample
        Check(#plate.buffs.icons + #plate.control.icons + #plate.auras.icons == 0, "card built hidden aura icons")
    end
    Check(not plates[1].editor:LayerOn("enemyPower") and not plates[1].editor:LayerOn("auras")
        and not plates[1].editor:LayerOn("castTarget"), "extra rows crowd the card")
    Check(plates[1].sample.cell:GetScale() > plates[2].sample.cell:GetScale(), "the target should dominate the card")
end
if classic then
    for _, plate in ipairs(page.cards[#page.cards].picture.scene.plates) do
        local sample = plate.sample
        Check(sample.healthFillColor == "3f9be2" and sample.plainBorderColor == "bd9958",
            "the Classic card preview lost its blue fill or gold rim")
        Check(sample.name:GetPoint() == "BOTTOM" and sample.level._npLevelMode == "number",
            ("Classic %s needs a centered name and the Suite level number (got %s and %s)"):format(
                plate.editor.scope, tostring(sample.name:GetPoint()), tostring(sample.level._npLevelMode)))
        local ring, point, _, relative = sample.levelRing, sample.level:GetPoint()
        Check(ring and ring.disc:IsShown() and ring.dragon:IsShown() and ring.disc:GetWidth() == sample.level:GetWidth()
            and ring.ring.atlas == "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold" and point == "CENTER" and relative == "RIGHT",
            "Classic " .. plate.editor.scope .. " has no gold elite ring right of the bar")
        -- The boss sample's "??" sits dark on the gold disc, a known level gold on the dark one.
        local Style, r, g, b = P.Suite.NameplateStyle, sample.levelText:GetTextColor()
        local want = sample.levelText:GetText() == "??" and Style.LevelRingBossText or Style.LevelRingText
        Check(sample.levelText:GetJustifyH() == "CENTER" and ring.boss == (want == Style.LevelRingBossText)
            and math.abs(r - want.r) + math.abs(g - want.g) + math.abs(b - want.b) < .01,
            "the ringed level number of the Classic " .. plate.editor.scope .. " is not centered in its colors")
    end
end
-- "Elite frame around the level" on both clients. MSUF Default leaves the level to the saved settings (Current look
-- paints the snapshot taken when the page opened): off, the number keeps its old place and color; on, the ring shows.
do
    local config = P.S.Config(ID)
    local saved = { config.enemyLevelEnabled, config.enemyLevelElite, config.enemyLevelAnchor }
    config.enemyLevelEnabled, config.enemyLevelElite, config.enemyLevelAnchor = true, false, 1
    page:Refresh(true)
    local sample = page.cards[2].picture.scene.plates[1].sample
    Check(sample.level._npLevelMode == "number" and sample.levelText:GetJustifyH() == "RIGHT"
        and not (sample.levelRing and sample.levelRing.disc:IsShown()), "the elite ring stays without its setting")
    config.enemyLevelElite = true
    page:Refresh(true)
    Check(sample.levelRing and sample.levelRing.dragon:IsShown() and sample.levelText:GetJustifyH() == "CENTER",
        "the elite ring does not follow its setting")
    config.enemyLevelEnabled, config.enemyLevelElite, config.enemyLevelAnchor = unpack(saved, 1, 3)
    page:Refresh(true)
end
Check(page.spec.stone, "missing card background")
Check(page.cards[3].picture.scene.plates[1].sample.castIcon:GetPoint() == "LEFT", "Modern Dark icon is not on the right")
Check(page.cards[5].picture.scene.plates[1].sample.name:GetPoint() == "BOTTOM", "MSUF Blizzard name is not centered above")
do
    local config = P.S.Config(ID)
    local anchor, size, offset = config.enemyNameRelativeAnchor, config.enemyCastIconSize, config.enemyNameOffsetX
    config.enemyCenterName, config.enemyCastIconRelativeAnchor = false, 2
    config.enemyNameRelativeAnchor, config.enemyCastIconSize, config.enemyNameOffsetX = 5, 19, 7
    page:Refresh(true)
    for _, index in ipairs({ 3, 5 }) do
        local sample = page.cards[index].picture.scene.plates[1].sample
        Check(sample.name:GetPoint() == "LEFT" and X(sample.name) == 7 and sample.castIcon:GetPoint() == "RIGHT"
            and sample.castIcon:GetWidth() == 19 and sample.healthText:GetPoint():find("RIGHT"),
            page.cards[index].card.name .. " overrides saved geometry")
    end
    config.enemyCenterName, config.enemyCastIconRelativeAnchor = true, 5
    config.enemyNameRelativeAnchor, config.enemyCastIconSize, config.enemyNameOffsetX = anchor, size, offset
end
-- The plates fill the picture of a card of the usual size (309 x 118).
page.cards[2].picture:SetSize(309, 118)
do
    local kinds, config = P.Suite.NameplateKinds, P.S.Config(ID)
    local resolve, calls, borrowed = kinds.Resolve, 0, false
    kinds.Resolve = function(source)
        calls, borrowed = calls + 1, borrowed or source ~= config
        return resolve(source)
    end
    page:Refresh(true)
    kinds.Resolve = resolve
    Check(calls == 1 and not borrowed, "look cards rebuilt live plate views or published temporary settings")
end
Check(page.cards[2].picture.scene:GetScale() > 1.05, "the plates of a card are smaller than its picture")
-- The plate type views are the runtime's too: a card picture leaves them on the saved settings.
for key, value in pairs(P.S.Config(ID)) do
    if P.Suite.NameplateKinds.Views.enemy[key] ~= value then Check(false, "a card picture left the views on " .. key) end
end
Check(Looks.Values("noSuchLayout") == nil, "a layout the client lacks gives a card")
local reads = layoutReads
Looks.Values("modernDark")
Check(reads == 3 and layoutReads == 3, "the setup presets are read more than once per session")
local rules, look, Kinds = P.catalog[ID].rules, P.catalog[ID].look, P.Suite.NameplateKinds
local KEEP = { plateContext = true, plateInteraction = true, plateOpacity = true, plateNameOnly = true, auras = true }
local owners = {}
for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do owners[Kinds.Key(kind, "look")] = kind end
local KEYS = Looks.Keys()
do
    for key in pairs(rules) do
        Check(P.NameplatesRegistry.IsPlateKey(key) == (owners[look.keyFor(key)] ~= nil), "wrong look owner for " .. key)
    end
    for _, key in ipairs({ "modernDark", "blizzard" }) do
        local installed, card = assert(readLayout(key)).nameplates, assert(Looks.Values(key))
        for _, name in ipairs(KEYS) do
            local extra = name:match("LevelAppearance$") or name:match("BaseFillEnabled$") or name:match("BaseFillColor$")
                or name:match("LevelElite$") or name:match("CenterName$") or name:match("LevelEnabled$")
                or name:match("LevelAnchor$") or name:match("LevelOffset[XY]$")
            if not extra then
                Check(card[name] == installed[name], key .. " disagrees with installation for " .. name)
            end
        end
    end
end
-- Classic's own placement: centered names and the ringed level right of the bar (NameplatesLooks CLASSIC_PLACEMENT).
local CLASSIC_OWN = {}
for _, kind in ipairs({ "enemy", "neutral" }) do
    for _, suffix in ipairs({ "CenterName", "LevelEnabled", "LevelAnchor", "LevelOffsetX", "LevelOffsetY" }) do
        CLASSIC_OWN[kind .. suffix] = true
    end
end
for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do CLASSIC_OWN[kind .. "LevelElite"] = true end
for _, key in ipairs(KEYS) do
    local section = rules[key].section or ""
    -- Class Style belongs to no plate type: the whole module's colors follow it.
    local own = classic and CLASSIC_OWN[key]
    Check((key == "classStyle" or owners[look.keyFor(key)] or own) and (not KEEP[section] or own)
        and not section:match("Filter") and not key:match("Range")
        and not key:match("Clickbox") and not key:match("NamesOnly") and key ~= "friendlyNPCs",
        "a look writes " .. key .. " (" .. section .. ")")
    -- Appearance only: no position, size, part switch, visibility or timing.
    local size = key:match("Size$") and not key:match("BorderSize$") and not key:match("FrameSize$")
    Check(own or not (size or key:match("Offset") or key:match("%l[XY]$") or key:match("Width") or key:match("Height")
        or key:match("Delta") or key:match("Anchor") or key:match("Scale") or key:match("Visible") or key:match("Marker$")
        or key:match("RaidIcon$") or key:match("TextEnabled$") or key:match("TimeEnabled$") or key:match("LevelEnabled$")
        or key:match("Status%u%l+$") or key:match("Fade") or key:match("Mouseover$") or key:match("Zoom")),
        "a look writes the geometry or a part switch " .. key)
end
for _, card in ipairs(page.cards) do
    local values = card.card.key ~= P.LookPage.CURRENT and Looks.Values(card.card.key) or {}
    for key in pairs(values) do
        Check(Looks.Appearance(key, rules[key]), card.card.name .. " writes " .. key .. " outside the look settings")
    end
end
local function Same(values)
    for key, value in pairs(values) do
        if P.Get(ID, key) ~= value then return false, key end
    end
    return true
end
local before = {}
for _, key in ipairs(KEYS) do before[key] = P.Get(ID, key) end

if classic then
    -- A saved Classic fill can outlive the page's temporary restoration state.
    local palettes = {}
    for i = 2, 6 do
        palettes[i] = {}
        for j, plate in ipairs(page.cards[i].picture.scene.plates) do
            palettes[i][j] = plate.sample.healthFillColor
        end
    end
    Check(P.SetMany(ID, screenshotLook), "could not load saved Classic")
    page:Refresh(true)
    for i = 2, 6 do
        local card = page.cards[i]
        for j, plate in ipairs(card.picture.scene.plates) do
            Check(plate.sample.healthFillColor == palettes[i][j], card.card.name .. " inherited Classic blue on " .. plate.editor.scope)
        end
        Click(card)
        Check(not P.Get(ID, "enemyBaseFillEnabled") and not P.Get(ID, "neutralBaseFillEnabled"),
            card.card.name .. " left the single-color override active")
        Check(M.Undo() and Same(screenshotLook), "undo lost Classic")
    end
    Click(page.cards[1])
end
-- 3. every card.
for index = 2, #page.cards do
    local frame = page.cards[index]
    local values = assert(Looks.Values(frame.card.key), frame.card.name .. " has no values")
    local already, steps = Same(values), #M.historyUndo
    Click(frame)
    local same, wrong = Same(values)
    Check(same, frame.card.name .. " did not write " .. tostring(wrong))
    Check(already and #M.historyUndo == steps or #M.historyUndo == steps + 1
        and M.historyUndo[#M.historyUndo].label == Tr("%s, Look: %s"):format(Tr("All nameplates"), Tr(frame.card.name)),
        frame.card.name .. " is not one undo step named after the card")
    page:Refresh()
    Check(frame.selected and frame.note:GetText() == Tr("Selected"), frame.card.name .. " is not marked")
    if not already then Check(M.Undo() and Same(before), frame.card.name .. " did not undo") end
end
Click(page.cards[4])
Click(page.cards[1])
Check(Same(before) and page.cards[1].selected, "Current look did not bring back the first values")
Check(P.Get(ID, "classStyle") == true, "Current look did not bring back Class Style")
if classic then
    local kept = { enemyBaseFillEnabled = true, enemyBaseFillColor = "aa4422", neutralCenterName = false,
        enemyLevelAnchor = 3, enemyLevelOffsetX = -6, enemyLevelOffsetY = 4, enemyLevelElite = false,
        enemyLevelAppearance = 2, enemyLevelEnabled = true }
    Check(P.SetMany(ID, kept), "custom base fill not accepted")
    Click(page.cards[2])
    kept.enemyBaseFillEnabled = false
    Check(Same(kept), "a named look must disable the override but preserve the custom color")
    Click(page.cards[#page.cards])
    Check(P.Get(ID, "enemyBaseFillColor") == "3f9be2" and P.Get(ID, "enemyLevelElite") and P.Get(ID, "enemyLevelOffsetX") == 13,
        "Classic did not paint its base color and ringed level")
    -- The other cards draw what a pick writes: Classic's ring goes back to the player's own setting.
    page:Refresh(true)
    local ring = page.cards[2].picture.scene.plates[1].sample.levelRing
    Check(not (ring and ring.disc:IsShown()), "after Classic the MSUF Default card still shows the elite ring")
    Check(P.Set(ID, "enemyBorderSize", 2) and P.Get(ID, "enemyBorderSize") == 2, "could not edit the Classic border")
    Click(page.cards[2])
    Check(Same(kept), "leaving Classic did not restore the previous base fill, centering and level")
    -- After a /reload, or on a second copy of the page (a maximized menu), the profile still knows them, Undo included.
    Click(page.cards[#page.cards])
    Check(world:LoadFile(root .. "/MSUF_Suite_Options/Pages/Nameplates/NameplatesLooks.lua", "MSUF_Suite_Options", P))
    local fresh = P.NameplatesLooks.Page({ body = preview.body })
    P.NameplatesLooks = Looks
    for step = 1, 2 do
        P.LookPage.Apply(fresh, 4)
        local same, wrong = Same(kept)
        Check(same, "a new page kept Classic's " .. tostring(wrong) .. " at pick " .. step)
        Check(M.Undo() and P.Get(ID, "enemyLevelAnchor") == 7, "undo did not bring Classic back at pick " .. step)
    end
    -- What the player edits or resets while Classic is on stays.
    Check(P.Set(ID, "enemyLevelOffsetX", 20) and P.S.ResetKeys(ID, { enemyLevelOffsetY = rules.enemyLevelOffsetY.default }),
        "could not edit or reset a Classic setting")
    P.LookPage.Apply(fresh, 4)
    kept.enemyLevelOffsetX, kept.enemyLevelOffsetY = 20, rules.enemyLevelOffsetY.default
    Check(Same(kept), "leaving Classic took back the player's own edit or reset")
    -- Page reset clears Classic's memory so a later edit to Classic's value is not overwritten on a named look pick.
    Click(page.cards[#page.cards])
    Check(P.S.Reset(ID), "page reset failed while Classic was active")
    Check(P.Set(ID, "enemyLevelAnchor", 7) and P.Set(ID, "enemyCenterName", true), "could not edit ClassicExtra keys after page reset")
    Click(page.cards[2])
    Check(P.Get(ID, "enemyLevelAnchor") == 7 and P.Get(ID, "enemyCenterName") == true,
        "page reset leaked beforeClassic into a later named look")
    -- Undo bypasses the card writer in both directions.
    Check(P.Set(ID, "enemyLevelOffsetX", 0), "could not reset enemyLevelOffsetX to 0")
    Click(page.cards[#page.cards])
    Check(P.Get(ID, "enemyLevelOffsetX") == 13, "first Classic pick did not set offset 13")
    Check(M.Undo() and P.Get(ID, "enemyLevelOffsetX") == 0, "undo of first Classic did not restore 0")
    Check(P.Set(ID, "enemyLevelOffsetX", 23), "could not edit enemyLevelOffsetX to 23")
    Click(page.cards[#page.cards])
    Check(P.Get(ID, "enemyLevelOffsetX") == 13, "second Classic pick did not set offset 13")
    Click(page.cards[2])
    Check(P.Get(ID, "enemyLevelOffsetX") == 23,
        "leaving second Classic restored stale pre-undo offset: " .. tostring(P.Get(ID, "enemyLevelOffsetX")))
    Check(M.Undo() and P.Get(ID, "enemyLevelOffsetX") == 13, "undo of MSUF Default did not return to 13")
    Click(page.cards[2])
    Check(P.Get(ID, "enemyLevelOffsetX") == 23, "leaving Classic after Undo lost the player's level offset")
    Click(page.cards[1])
end
-- The review's case: Candies kept the cast text X, the health width and a raid marker the player turned off.
do
    local kept = { enemyCastTextOffsetX = 18, enemyHealthWidthDelta = 17, enemyRaidIcon = false }
    Check(P.SetMany(ID, kept), "the player's own settings were refused")
    Click(page.cards[4])
    local same, wrong = Same(kept)
    Check(page.cards[4].card.key == 1 and same, "Candies changed the player's " .. tostring(wrong))
    Click(page.cards[1])
end

-- 4. friendly tiles.
local tiles = page.rows[1].items
page.rows[1].row.paint(tiles[3].item, tiles[3].picture)
Check(tiles[3].picture.name:GetText() == "Jainara", "the bar tile needs a short sample on both clients")
Check(#tiles == 4, "the friendly row has " .. #tiles .. " tiles")
for _, tile in ipairs(tiles) do
    local values, steps = tile.item.values, #M.historyUndo
    local already = Same(values)
    Click(tile)
    Check(Same(values) and (already or #M.historyUndo == steps + 1
        and M.historyUndo[#M.historyUndo].label == Tr("%s: %s"):format(Tr("Friendly players and NPCs"), Tr(tile.item.name))),
        tile.item.name .. " is not one named undo step")
    page:Refresh()
    local marked = 0
    for _, other in ipairs(tiles) do marked = marked + (other.selected and 1 or 0) end
    Check(tile.selected and marked == 1, tile.item.name .. " is not the one tile marked")
    if not already then Check(M.Undo(), tile.item.name .. " did not undo") end
end
Click(tiles[1])
P.Set(ID, "friendlyNameClassColor", 1)
page:Refresh()
for _, tile in ipairs(tiles) do Check(not tile.selected, "a tile stays marked after an own change") end
M.Undo()
M.Undo()

-- 4b. the Size chips: every plate type's Nameplate size in one named undo step, one chip marked.
do
    local row = page.rows[2]
    local chips, sizeKeys = row.items, { "enemyPlateSize", "neutralPlateSize", "friendlyPlateSize", "friendlyNpcPlateSize" }
    Check(row.row.title == "Size" and #chips == 6 and chips[5].text:GetText() == Tr("Extra large"),
        "the Size row does not offer the six nameplate sizes")
    Check(chips[1].selected and not chips[5].selected, "Keep Blizzard setting is not marked on a fresh profile")
    local steps = #M.historyUndo
    Click(chips[5])
    for _, key in ipairs(sizeKeys) do Check(P.Get(ID, key) == 5, key .. " did not take Extra large") end
    Check(#M.historyUndo == steps + 1 and M.historyUndo[#M.historyUndo].label == Tr("%s: %s"):format(Tr("Size"), Tr("Extra large")),
        "Extra large is not one named undo step")
    Check(chips[5].selected and not chips[1].selected, "Extra large is not the one chip marked")
    P.Set(ID, "friendlyPlateSize", 2)
    page:Refresh()
    for _, chip in ipairs(chips) do Check(not chip.selected, "a size chip stays marked while the types differ") end
    Check(M.Undo() and M.Undo() and P.Get(ID, "enemyPlateSize") == 1, "the size pick did not undo")
    page:Refresh()
    Check(chips[1].selected, "Keep Blizzard setting is not marked after Undo")
end

-- 5. the preview of every plate type, its clicks, the wide button, a jump.
local group = assert(preview.groupPreview, "All nameplates has no preview of every plate type")
Check(#group.samples == 7, "the preview shows " .. #group.samples .. " plates")
local labels = {}
for _, record in ipairs(group.samples) do labels[#labels + 1] = P.HM.GetControlLabel(record.button):GetText() end
Check(table.concat(labels, ", ") == "Enemy, your target, Enemy, Enemy, another mob, Enemy player, Neutral, Friendly, Friendly NPC",
    "the plate labels are " .. table.concat(labels, ", "))
do
    local icons = page.rows[4].items
    Check(icons[1].toggle and not icons[1].toggle.on, "missing class switch")
    for i, mode in ipairs({ 2, 5, 6 }) do
        Click(icons[i + 1])
        mw:RunTimers(1000)
        Check(Workspace.Tab() == "all" and P.Get(ID, "friendlyIdentityIcons") == mode
            and P.Get(ID, "enemyIdentityIcons") == mode, "All class icon choice left the overview or missed a player side")
        for index, record in ipairs(group.samples) do
            local sample = record.sample
            Check((sample.identitySamples and sample.identitySamples[1]:IsShown() or false) == (index == 4 or index == 6),
                "wrong class icon on overview sample " .. index)
        end
    end
    if flavor == "Mainline" then
        local hide = page.rows[5].items[1]
        Check(hide.toggle ~= nil, "missing realm switch")
        local function CheckRealmPreview(suffix)
            mw:RunTimers(1000)
            for _, index in ipairs({ 4, 6 }) do
                local label = group.samples[index].sample.nameText
                Check(label:GetText() == Suite.NameplateText.Sample("friendly") .. suffix, "wrong realm on sample " .. index)
            end
        end
        Click(hide)
        CheckRealmPreview("")
        Check(P.Get(ID, "friendlyRealm") == 3 and P.Get(ID, "enemyHideRealm"), "realm toggle missed one side")
        Click(hide)
        CheckRealmPreview(" (*)")
        Check(P.Get(ID, "friendlyRealm") == 2 and not P.Get(ID, "enemyHideRealm"), "realm toggle did not reset")
    else
        Check(not page.rows[5], "Retail realm option leaked onto Forever")
    end
    Click(group.samples[4].hit)
    Check(preview.enemyPlayer and preview.samplesByPrefix.enemy.identityHandle:IsVisible(), "enemy player opened an NPC")
    Workspace.Open("all")
    Click(icons[1].toggle)
    Check(not icons[1].toggle.on and P.Get(ID, "enemyIdentityIcons") == 1 and P.Get(ID, "friendlyIdentityIcons") == 1,
        "class switch did not remove both icons")
    Click(icons[1])
    Check(icons[1].toggle.on and P.Get(ID, "enemyIdentityIcons") == 6 and P.Get(ID, "friendlyIdentityIcons") == 6,
        "class switch did not restore Rondo")
    Click(icons[1].toggle)
end
Click(group.samples[1].hit)
Check(preview.selectionDef and preview.selectionDef.key == "health" and (not preview.selection or
    preview.sizeBar.resetSize:IsShown() and preview.selection.label:GetText() == Tr("Size")
    and #preview.sizeBar.visibleFields == 2), "Enemy did not open on Size")
Workspace.Open("all")
Click(group.samples[6].hit)
Check(preview.partHint:IsShown(), "part hint disappeared after selecting a tab")
local friend = preview.samplesByPrefix.friendly
Check(preview.selectionDef and preview.selectionDef.key == "name", "Friendly did not open on Name")
Check(friend.peers and #friend.peers == 3 and friend.peers[1]:IsShown() and not friend.raid:IsShown(),
    "Friendly needs four names without a default raid mark")
do
    local config = P.S.Config(ID)
    local oldLook, oldMode, oldClass = config.friendlyLook, config.friendlyNamesOnly, config.friendlyNameClassColor
    local oldEnabled, oldColor = config.friendlyNameColorEnabled, config.friendlyNameColor
    local function CheckColor(label, red, green, blue, alpha)
        local r, g, b, a = label:GetTextColor()
        Check(label:IsShown() and math.abs(r - red) + math.abs(g - green) + math.abs(b - blue) < .01
            and (not alpha or a == alpha), "wrong friendly preview color for " .. label:GetText() .. " in look " .. config.friendlyLook)
    end
    local function CheckAll(...)
        preview:Paint()
        Check(friend.name:IsShown() and friend.metrics.namesOnly, "expected four visible friendly names")
        local suffix = flavor == "Mainline" and config.friendlyRealm ~= 3 and " (*)" or ""
        Check(friend.nameText:GetText() == Suite.NameplateText.Sample("friendly") .. suffix, "friendly sample name changed")
        CheckColor(friend.nameText, ...)
        for _, peer in ipairs(friend.peers) do CheckColor(peer, ...) end
    end
    local function CheckBar(...)
        preview:Paint()
        Check(friend.name:IsShown() and not friend.metrics.namesOnly, "the main name must stay visible with the bar")
        CheckColor(friend.nameText, ...)
        for _, peer in ipairs(friend.peers) do Check(not peer:IsShown(), "extra names shown with the bar") end
    end
    config.friendlyLook, config.friendlyNamesOnly, config.friendlyNameClassColor = 1, 2, 2
    config.friendlyNameColorEnabled = false
    preview:Paint()
    CheckColor(friend.nameText, .25, .78, .92)
    CheckColor(friend.peers[1], .96, .55, .73)
    config.friendlyNamesOnly, config.friendlyNameClassColor = 4, 3
    CheckBar(1, 1, 1)
    for look = 1, 3, 2 do
        config.friendlyLook, config.friendlyNameClassColor = look, 2
        CheckBar(.25, .78, .92)
    end
    config.friendlyLook, config.friendlyNamesOnly, config.friendlyNameClassColor = 1, 2, 3
    CheckAll(1, 1, 1)
    config.friendlyNameClassColor = 2
    preview:Paint()
    CheckColor(friend.nameText, .25, .78, .92)
    config.friendlyNameClassColor = 3
    CheckAll(1, 1, 1)
    CheckAll(1, 1, 1)
    config.friendlyLook, config.friendlyNameColorEnabled, config.friendlyNameColor = 3, true, "ff00ff"
    CheckAll(1, 0, 1)
    config.friendlyNamesOnly = 4
    CheckBar(1, 0, 1)
    config.friendlyLook, config.friendlyNameColorEnabled = 1, false
    CheckBar(1, 1, 1)
    config.friendlyNamesOnly, config.friendlyLook, config.friendlyNameColorEnabled = 2, 3, true
    CheckAll(1, 0, 1)
    config.friendlyLook, config.friendlyNameColorEnabled = 1, false
    CheckAll(1, 1, 1)
    -- Older hosts can lack both the name formatter and nameplate settings.
    local bridge, shared = Suite.HostBridge, Suite.DB.nameplateShared
    local formatter, settings = bridge.NameFormatter, bridge.NameplateSettingsGetter
    local function Absent() end
    bridge.NameFormatter, bridge.NameplateSettingsGetter, Suite.DB.nameplateShared = Absent, Absent, nil
    config.friendlyLook, config.friendlyNameClassColor = 3, 2
    preview:Paint()
    Check(friend.metrics.view.look == 3 and not Suite.NameplateText.Shared(friend.metrics.view), "expected Custom without a name provider")
    CheckColor(friend.nameText, .25, .78, .92)
    CheckColor(friend.peers[1], .96, .55, .73)
    config.friendlyNameClassColor = 3
    CheckAll(1, 1, 1, 1)
    config.friendlyNameColorEnabled = true
    CheckAll(1, 0, 1)
    config.friendlyNameColorEnabled = false
    CheckAll(1, 1, 1, 1)
    config.friendlyNamesOnly, config.friendlyNameColorEnabled = 4, true
    CheckBar(1, 0, 1)
    config.friendlyNameColorEnabled = false
    CheckBar(1, 1, 1, 1)
    Suite.DB.nameplateShared = { version = 1, nameplates = { fontOverride = true, fontTextAlpha = .75,
        nameColorMode = "CUSTOM", nameColorR = .15, nameColorG = .35, nameColorB = .55 } }
    CheckBar(.15, .35, .55, .75)
    config.friendlyNamesOnly = 2
    CheckAll(.15, .35, .55, .75)
    config.friendlyNameColorEnabled = true
    CheckAll(1, 0, 1, .75)
    config.friendlyNameColorEnabled = false
    CheckAll(.15, .35, .55, .75)
    Suite.DB.nameplateShared = nil
    CheckAll(1, 1, 1, 1)
    bridge.NameFormatter, bridge.NameplateSettingsGetter, Suite.DB.nameplateShared = formatter, settings, shared
    config.friendlyLook, config.friendlyNamesOnly, config.friendlyNameClassColor = oldLook, oldMode, oldClass
    config.friendlyNameColorEnabled, config.friendlyNameColor = oldEnabled, oldColor
    preview:Paint()
end
Workspace.Open("all")
Check(not friend.cell:IsShown(), "friendly samples leaked onto All")
Click(group.samples[5].hit)
Check(not preview.previewToolbar:IsShown() and preview.snapButton:IsShown() and not preview.animateButton:IsShown(),
    "the detail preview shows the wrong controls")
Click(preview.zoomHelp)
Check(preview.previewToolbar:IsShown(), "extra sample choices are unreachable")
Click(preview.zoomHelp)
Check(Workspace.Tab() == "neutral" and Workspace.Kind() == "neutral" and not preview.groupPreviewEnabled
    and preview.inspector:IsShown() and not page.frame:IsShown() and ui.reset:IsShown(), "a click on Neutral did not open its tab")
Workspace.Open("all")
Click(group.samples[7].button)
Check(Workspace.Tab() == "friendlyNpc", "a click on the Friendly NPC label did not open its tab")
Workspace.Open("all")
Click(page.wide)
Check(Workspace.Tab() == "all" and preview.groupPreviewEnabled and P.NameplatesOverlay.IsOpen(),
    "For all nameplates jumped back to a single type")
do
    local nav = P.HM.PageNavigation(preview.ctx.entry)
    local view, offset = nav:Capture()
    Check(view.looks and view.area == "all" and not view.part, "history captured a hidden single plate")
    local global = P.NameplatesOverlay.Current().rowByKey
    Check(global.nativeSize and global.plateStackEnemy and global.plateStackFriendly and global.plateMaxDistance,
        "All must offer shared settings for both sides")
    P.NameplatesOverlay.Close()
    Check(Workspace.Tab() == "all" and page.frame:IsShown(), "closing shared settings left All")
    Workspace.Open("enemy")
    nav:Restore(view, offset)
    Check(Workspace.Tab() == "all" and preview.groupPreviewEnabled and page.frame:IsShown(), "history did not restore All")
end
Workspace.Open("all")
Check(P.NameplatesNav.Reveal("enemyCastHeight") and Workspace.Tab() == "enemy" and not preview.groupPreviewEnabled,
    "a jump did not leave All nameplates")
Workspace.Open("all")

-- 5b. Maximize builds a second copy of the page, Restore shows the first again: a plate click then opens its tab
-- on the copy on screen, with that copy's sample (the client fires OnShow down the copy shown; this world does not).
do
    local state = M.frame._msuf2WindowState
    local function Reopen(to)
        M.frame._msuf2WindowState = to
        Check(M.SelectPage("home") and M.SelectPage("suite_nameplates"), "could not reopen the page " .. to)
    end
    Reopen("maximized")
    local big = Workspace.ui
    Check(big ~= ui and big.preview ~= preview, "fixture: maximize did not build its own copy of the page")
    Reopen("normal")
    MenuWorld.FireScript(preview.body:GetParent(), "OnShow")
    Check(Workspace.ui == ui, "after Restore the tabs drive the hidden maximized copy")
    Workspace.Open("all")
    Check(preview.groupPreviewEnabled, "after Restore All nameplates is not on the copy on screen")
    Click(group.samples[6].hit)
    Check(Workspace.Tab() == "friendly" and not preview.groupPreviewEnabled and preview.sampleKind == "friendly",
        "after Restore a click on Friendly did not open its tab on the copy on screen")
    Workspace.Open("all")
    M.frame._msuf2WindowState = state
end

-- 6. Layout orders and the narrow page.
local function NoOverlap(label)
    local lx, lw, cx, cw = X(page.frame), page.frame:GetWidth(), X(preview.canvas), preview.canvas:GetWidth()
    Check(lx + lw <= cx + 0.5 or cx + cw <= lx + 0.5, label .. ": the looks and the preview overlap")
    return lx, cx
end
local view = M.EditorShell and M.EditorShell.Mount and M.GetPersistentMenuStateTable("editorView")
if view and ui.layoutButton then
    local initial = view.order
    for _, order in ipairs({ "right", "center", "right" }) do
        local choose, open = nil, M.Widgets.OpenDropdown
        M.Widgets.OpenDropdown = function(_, items, _, callback)
            Check(#items == 2 and items[2].value == "center", "all nameplates must offer two panel orders")
            choose = callback
        end
        Click(ui.layoutButton)
        M.Widgets.OpenDropdown = open
        choose(order)
        -- The 8.0 host slides the columns without a layout: no preview:Layout() here.
        if preview.orderMotion then M.Widgets.PlayLayoutMotion(preview.orderMotion, true) end
        local lx, cx = NoOverlap(order)
        local left = order == "center"
        Check((cx < lx) == left, order .. ": the preview is not where the order puts it")
    end
    view.order = initial
end
preview.body:SetSize(760, 640)
preview:Layout()
page.frame.clip:SetWidth(page.frame:GetWidth())
page:Layout()
NoOverlap("narrow")
for _, frame in ipairs(page.cards) do
    Check(X(frame) >= 0 and X(frame) + frame:GetWidth() <= page.frame:GetWidth(), "a card is cut off in the narrow page")
end

-- 7. Reset <kind> resets only what that plate type's tab shows and no other tab shows.
local ownerOf, TopBar = {}, P.NameplatesTopBar
for _, kind in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
    local rules = TopBar.KindRules(kind)
    Check(#rules > 0, "Reset " .. kind .. " resets nothing")
    for _, rule in ipairs(rules) do
        Check(not ownerOf[rule.key], "Reset " .. kind .. " also resets " .. rule.key .. " of " .. tostring(ownerOf[rule.key]))
        ownerOf[rule.key] = kind
    end
end
Check(ownerOf.friendlyNPCs ~= "friendly", "Reset Friendly resets the Friendly NPC display")
-- 8. Candies has different outlines on Enemy and Friendly. Copying Style includes the preset itself.
do
    local function Copy(target, category, from)
        ui.copy:Click()
        local popup = assert(ui.copyPopup.GetPopup())
        if from then popup.from:Click() end
        popup._targetBtns[target]:Click()
        for index, box in ipairs(popup._checks) do
            if box:IsEnabled() and (box:GetChecked() == true) ~= (index == category) then
                box:SetChecked(index == category)
                box:Click()
            end
        end
        assert(popup:IsShown() and popup._runBtn:IsEnabled())
        popup._runBtn:Click()
        return popup
    end
    assert(P.SetMany(ID, { enemy = true, friendly = true, enemySkinEnabled = true, friendlySkinEnabled = true }))
    assert(Workspace.Open("enemy") and P.Set(ID, "enemyLook", 1))
    local config = P.S.Config(ID)
    for _, initial in ipairs({ 4, 1 }) do
        assert(P.Set(ID, "friendlyLook", initial))
        assert(config.enemyOutlineMode == 3 and config.friendlyOutlineMode ~= 3)
        local popup = Copy("friendly", 2)
        Check(not popup:IsShown() and config.friendlyOutlineMode == 3 and config.friendlyLook == 1
            and config.enemyLook == 1, "Copy Style lost Candies from starting look " .. initial)
    end
    local steps = #M.historyUndo
    local popup = Copy("friendly", 2)
    Check(popup:IsShown() and #M.historyUndo == steps, "an identical style created a copy step")
    popup:Hide()
    if popup.from then
        assert(P.Set(ID, "friendlyLook", 1))
        Copy("friendly", 2, true)
        Check(config.enemyLook == 1 and config.enemyOutlineMode == 4, "Copy From lost the matching Candies look")
    end
    assert(config.enemyHealthWidthDelta ~= config.friendlyHealthWidthDelta)
    Copy("friendly", 1)
    Check(config.friendlyHealthWidthDelta == config.enemyHealthWidthDelta and config.friendlyLook == look.custom,
        "copying dimensions without Style did not select Custom")
end
print(("ok Nameplates looks page (%s, %s): %d checks"):format(flavor,
    view and ui.layoutButton and "two Layout orders" or "host without Layout orders", checks))
