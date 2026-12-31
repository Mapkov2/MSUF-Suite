-- Real-host shell of the Nameplates editor (plan D1, D5, D6, D7): the page is
-- the editor (parts list | preview | inspector by page width, no accordion
-- sections on show), the parts list (pinned Whole nameplate, switches that
-- write presence, readable off parts in place, All | On, keys), the preview
-- (empty canvas, the true plate: no ghost, sample switches are states) and
-- the top bar (Copy caption and ... menu) and the parts-list search.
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
env.GameTooltip.IsOwned = env.GameTooltip.IsOwned or function(self, owner) return self.owner == owner end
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
-- The pinned Whole nameplate row, part rows and Basics tabs are the shell of a page without homes: Nameplates opens
-- its homes (suite_nameplates_homes_contract.lua), so this checks that shell with the homes turned off.
P.EditorShell.Module("nameplates").spec.homes = nil

local ID = "nameplates"
local function Click(button, mouse)
    button:GetScript("OnClick")(button, mouse or "LeftButton")
    -- The simulated host does not advance the layout animation's native clock.
    if button.fold then M.Theme.StopAllMenuAnimations() end
end
local function OffsetX(frame) return select(4, frame:GetPoint(1)) end

-- The ... menu and the Sample menu are context menus: record their entries.
local menus = {}
local function Menu(entries)
    local menu = {}
    local function Add(_, text, a, b)
        entries[#entries + 1] = { text = text, action = type(a) == "function" and (b or a) or nil }
        return Menu(entries)
    end
    menu.CreateButton, menu.CreateCheckbox, menu.CreateRadio = Add, Add, Add
    menu.CreateDivider, menu.CreateTitle = function() end, function() end
    return menu
end
local anchored = P.AnchoredContextMenu
P.AnchoredContextMenu = function(owner, populate)
    local entries = {}
    populate(owner, Menu(entries))
    menus[owner] = entries
end

assert(P.SetMany(ID, { enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4, enemy = true, friendly = true }))
assert(M.SelectPage("suite_nameplates"))
mw:RunTimers(1000)
assert(P.NameplatesWorkspace.Tab() == "enemy", "the first visit bypassed the single-plate editor")
assert(not P.NameplatesWorkspace.ui.preview.groupPreview, "the first visit built the group preview")
mw:RunTimers(1000)
local Inspector, AllSettings, Nav = P.NameplatesInspector, P.NameplatesAllSettings, P.NameplatesNav
local Workspace, Elements, Layout = P.NameplatesWorkspace, P.NameplatesElements, P.NameplatesPreviewLayout
local ui = assert(Workspace.ui, "the Nameplates page has no workspace")
local preview = assert(ui.preview, "the workspace does not know its editor")
local panel = assert(preview.elementPanel, "the editor has no parts list")

-- A restricted target falls back to native art only while the Suite warning is enabled.
do
    local extras, client = P.NameplatesPreviewExtras, Suite.Client
    local bar = env.CreateFrame("StatusBar", nil, preview.canvas)
    bar:SetStatusBarTexture("test")
    local s = { prefix = "enemy", castProgress = bar, castBack = bar:CreateTexture() }
    local view = { look = 1, castTargetHighlightStyle = 1 }
    local metrics = { showCast = true, styled = true, view = view }
    local caps = client.SecretCaps
    client.SecretCaps = {}
    local function Paint(size, off)
        extras.CastWarning(preview, s, metrics, { slanted = true, outlineSize = size, outlineOff = off })
    end
    Paint(4)
    assert(s.castShape.rimCount == 4 and s.nativeTargetMarker:IsShown(), "opaque target preview or width missing")
    Paint(0, true)
    assert(s.castShape.rimCount == 0 and not s.nativeTargetMarker:IsShown(), "Off kept the opaque target preview")
    view.castTargetHighlightStyle = 2
    Paint(0, true)
    assert(s.nativeTargetMarker:IsShown(), "the native warning style was disabled")
    extras.CastWarning(preview, s, metrics, nil)
    assert(not s.castShape.fill, "preview retained the cast mask")
    client.SecretCaps = caps
end

-- The stacking editor covers the inspector and a slice of the sample. Its controls must stay within the
-- visible overlay when the menu shrinks, and closing it must uncover the inspector without rebuilding it.
do
    local overlay, inspector = P.NameplatesOverlay, preview.inspector
    local function open()
        return assert(overlay.Open(preview, "stackingDistance", "plate", "enemy"))
    end
    local paints, setColor = {}, methods.SetColorTexture
    methods.SetColorTexture = function(region, r, g, b, alpha)
        if alpha == 1 then paints[region:GetParent()] = true end
        return setColor(region, r, g, b, alpha)
    end
    local wide = open()
    methods.SetColorTexture = setColor
    assert(paints[overlay.frame], "the stacking editor has no opaque surface")
    assert(not inspector:IsVisible() and overlay.frame:IsVisible(), "stacking editor draws over a visible inspector")
    local row = assert(wide.rowByKey.plateStackEnemy, "missing enemy stacking control")
    assert(wide.scopeTag and wide.scopeTag:IsShown() and wide.scopeTag:GetText() == P.Tr("All nameplates (Blizzard)"),
        "stacking settings lost their shared scope")
    assert(row.hint and row.hint:IsShown(), "the enemy-only setting lost its narrower scope")
    for _, pair in ipairs({ { "plateMaxDistanceMode", "plateMaxDistance" }, { "plateOccludedMode", "plateOccludedPercent" } }) do
        local mode, value = pair[1], pair[2]
        local merged = assert(wide.rowByKey[value])
        assert(wide.rowByKey[mode] == merged and not merged.hint:IsShown(), "split override or redundant scope: " .. value)
        local slider = assert(merged.widgets[1])
        local rule = P.catalog[ID].rules[value]
        local low = rule.min - P.SliderStep(rule.min, rule.max, rule.default, rule.step)
        local originalMode, originalValue = P.Get(ID, mode), P.Get(ID, value)
        MenuWorld.FireScript(slider, "OnValueChanged", rule.min, true)
        assert(P.Get(ID, mode) == 2 and P.Get(ID, value) == rule.min, "slider lost its minimum: " .. value)
        P.NameplatesOverlay.Refresh(preview)
        local title = assert(M.GetControlTitle(slider))
        local function SameColor(font, color)
            local r, g, b = font:GetTextColor()
            return r == color[1] and g == color[2] and b == color[3]
        end
        assert(SameColor(title, P.T.colors.text), "an active override remained dim")
        MenuWorld.FireScript(slider, "OnValueChanged", low, true)
        assert(P.Get(ID, mode) == 1 and P.Get(ID, value) == rule.min, "Off discarded the custom value: " .. value)
        assert(slider._msuf2FormatValue(low) == P.Tr("Off"), "override slider does not display Off")
        P.NameplatesOverlay.Refresh(preview)
        assert(SameColor(title, P.T.colors.muted) and slider:IsEnabled(), "Off slider must remain usable and visibly muted")
        assert(P.SetMany(ID, { [mode] = originalMode, [value] = originalValue }))
    end
    assert(row.frame:IsVisible(), "stacking row did not open")
    preview.body:SetWidth(900 - 2 * Layout.PAGE_PAD)
    preview:Layout()
    assert(not inspector:IsVisible(), "resize exposed the inspector while stacking was open")
    local narrow = open()
    assert(narrow.rowByKey.plateStackEnemy == row, "resize discarded the stacking control")
    assert(row.frame:GetWidth() * narrow.frame:GetScale() <= overlay.frame:GetWidth(),
        "a stacking control exceeds the narrow overlay")
    assert(preview.canvas:IsVisible(), "overlay obscured the entire sample")
    local frame = overlay.frame
    frame.clip:SetHeight(130)
    MenuWorld.FireScript(frame.clip, "OnScrollRangeChanged")
    local wheel = frame.clip:GetScript("OnMouseWheel")
    local reduced = M.Theme.ReducedMotionEnabled
    M.Theme.ReducedMotionEnabled = function() return false end
    local function Tick()
        for _, child in ipairs({ frame.clip:GetChildren() }) do
            if child:IsShown() and child:GetScript("OnUpdate") then MenuWorld.FireScript(child, "OnUpdate", 1 / 60) end
        end
        MenuWorld.FireScript(frame.clip, "OnVerticalScroll", frame.clip:GetVerticalScroll())
    end
    wheel(frame.clip, -1)
    P.BasicsPanel.Scroll(frame, 0)
    Tick()
    assert(frame.offset == 0, "selection allowed a pending wheel animation to move the new panel")
    wheel(frame.clip, -1)
    Tick()
    assert(frame.offset > 0 and frame.offset < 64, "the native wheel did not ease between offsets")
    P.BasicsPanel.Scroll(frame, frame.offset, true)
    for _ = 1, 120 do Tick() end
    assert(frame.offset == 64, "a layout refresh cancelled the wheel")
    M.Theme.ReducedMotionEnabled = function() return true end
    wheel(frame.clip, -1000)
    MenuWorld.FireScript(frame.clip, "OnVerticalScroll", frame.clip:GetVerticalScroll())
    M.Theme.ReducedMotionEnabled = reduced
    assert(frame.offset == math.max(0, frame.contentHeight - 130) and frame.offset > 0,
        "scrolling failed to reach the last stacking settings")
    Click(frame.done)
    assert(inspector:IsVisible() and not overlay.IsOpen(), "Done did not restore the inspector")
    open()
    Click(overlay.frame.back)
    assert(inspector:IsVisible() and not overlay.IsOpen(), "Back did not restore the inspector")
    open()
    frame:GetScript("OnKeyDown")(frame, "ESCAPE")
    assert(inspector:IsVisible() and not overlay.IsOpen(), "Escape did not restore the inspector")
end

-- The DoT health colors panel is built once and reused: the line about a mistyped aura ID ends when it closes.
do
    local overlay, hide, setShown = P.NameplatesOverlay, methods.Hide, methods.SetShown
    -- The client runs OnHide on a frame and on every child that was visible with it.
    local function Hidden(frame)
        if frame.GetScript and frame:GetScript("OnHide") then MenuWorld.FireScript(frame, "OnHide") end
        for _, child in ipairs(frame.GetChildren and { frame:GetChildren() } or {}) do if child:IsShown() then Hidden(child) end end
    end
    methods.Hide = function(frame)
        local visible = frame:IsVisible()
        hide(frame)
        if visible then Hidden(frame) end
    end
    methods.SetShown = function(frame, shown) if shown then frame:Show() else frame:Hide() end end
    local function Open(kind) return assert(overlay.Open(preview, "dotColors", "Tracked", kind)).special end
    local function Shows(panel, text)
        for _, region in ipairs({ panel:GetRegions() }) do if region.GetText and region:GetText() == text then return true end end
        return false
    end
    local BAD = P.Tr("Enter a valid numeric aura ID")
    local panel, input = Open("enemy"), nil
    for _, child in ipairs({ panel:GetChildren() }) do if child:GetScript("OnEnterPressed") then input = child end end
    for _, case in ipairs({ { "Back", function() Click(overlay.frame.back) end },
        { "the other plate type", function() Open("neutral") end } }) do
        input:SetText("Corruption")
        MenuWorld.FireScript(input, "OnEnterPressed")
        overlay.Refresh(preview)
        assert(Shows(panel, BAD), "a mistyped aura ID got no answer")
        case[2]()
        assert(Open("enemy") == panel and not Shows(panel, BAD), "the DoT colors kept a mistyped aura ID after " .. case[1])
    end
    overlay.Close()
    methods.Hide, methods.SetShown = hide, setShown
end


-- The page is the editor: its fixed header stays open, without Expand/Compact
-- or the old hint row, whatever the menu's preference for other previews.
assert(preview.expander and preview.expander.expanded and not preview.compact, "the page did not open as the editor")
assert(not preview.expander.button:IsShown() and not preview.hint:IsShown(), "the editor kept the Expand button or the hint row")
-- It fills the page's visible height: the room the header host leaves (its
-- shortfall for a larger probe), on a page resize too; never below 420.
do
    local expander, section = preview.expander, preview.body:GetParent()
    local room, shortfall = 700, expander.GetPreferredExpansionShortfall
    expander.GetPreferredExpansionShortfall = function(self) return math.max(0, self.preferredExpandedSectionHeight - room) end
    for _, callback in ipairs(preview.ctx.entry.resizeCallbacks or {}) do callback() end
    assert(expander.preferredExpandedSectionHeight == 700 and expander.preferredExpandedHeight == 676
        and section:GetHeight() == 700, "the editor did not fill the page's height after a resize")
    room = 300
    Layout.FitHeight(preview)
    assert(expander.preferredExpandedHeight == 420, "the editor shrank below its smallest height")
    expander.GetPreferredExpansionShortfall = shortfall
end

-- Exact search closes the current overlay before revealing a setting of the same part.
do
    local overlay, inspector = P.NameplatesOverlay, preview.inspector
    assert(overlay.Open(preview, "stackingDistance", "plate", "enemy"))
    assert(Nav.Reveal("enemyLook", { kind = "enemy", quiet = true }))
    local look = AllSettings.Current(preview).rowByKey.enemyLook
    assert(not overlay.IsOpen() and inspector:IsVisible() and look and look.frame:IsVisible(),
        "searching a setting on the same part left its control behind the stacking overlay")
end

-- Another plate type's tab closes the open overlay: its rows write the type it opened on.
do
    local overlay = P.NameplatesOverlay
    for _, pair in ipairs({ { "enemy", "neutral" }, { "friendly", "friendlyNpc" } }) do
        local from, to = pair[1], pair[2]
        Workspace.PickTab(from)
        assert(overlay.Open(preview, "clickAndRange", "plate"), "no click area overlay on " .. from)
        Workspace.PickTab(to)
        assert(Workspace.Tab() == to and not overlay.IsOpen() and preview.inspector:IsVisible(),
            "the " .. to .. " tab kept the overlay of " .. from)
        local row = assert(overlay.Open(preview, "clickAndRange", "plate")).rowByKey[to .. "ClickboxEnabled"]
        local box, before = assert(row and row.frame:IsVisible() and row.widgets[1]), P.Get(ID, from .. "ClickboxEnabled")
        box:SetChecked(true)
        Click(box)
        assert(P.Get(ID, to .. "ClickboxEnabled") == true and P.Get(ID, from .. "ClickboxEnabled") == before,
            "the overlay opened on " .. to .. " edits another plate type")
        assert(P.Set(ID, to .. "ClickboxEnabled", false))
        overlay.Close()
    end
    Workspace.PickTab("enemy")
    assert(Nav.SelectPart("plate", { tab = "basics" }))
end

-- Core 8 puts settings before the preview and preserves the preview's
-- comfortable width longer. The older editor owns its own column steps.
local sharedLayout = P.HM.EditorShell and P.HM.EditorShell.DynamicLayoutButton
local EXPECTED = {
    [1600] = { list = 240, inspector = 432, preview = 872, gap = 12 },
    [1296] = { list = 240, inspector = 400, preview = 600, gap = 12 },
    [1220] = { list = 200, inspector = 360, preview = 604, gap = 12 },
    [1125] = { list = 240, inspector = 400, preview = 429, gap = 12 },
    [1100] = { list = 240, inspector = 360, preview = 444, gap = 12 },
    [1060] = { list = 200, inspector = 360, preview = 444, gap = 12 },
    [1000] = { list = 200, inspector = 320, preview = 424, gap = 12 },
    [960] = { list = 160, inspector = 320, preview = 424, gap = 12 },
    [900] = { list = 160, inspector = 320, preview = 380, gap = 4 },
}
if sharedLayout then
    EXPECTED[1600] = { list = 264, inspector = 432, preview = 848, gap = 12 }
    EXPECTED[1125] = { list = 200, inspector = 360, preview = 509, gap = 12 }
    EXPECTED[1100] = { list = 200, inspector = 360, preview = 484, gap = 12 }
    EXPECTED[1000] = { list = 160, inspector = 360, preview = 424, gap = 12 }
end
for page, want in pairs(EXPECTED) do
    preview.body:SetWidth(page - 2 * Layout.PAGE_PAD)
    preview:Layout()
    local columns = preview.columns
    assert(columns.list == want.list and columns.inspector == want.inspector and columns.preview == want.preview,
        ("columns at %d: %s/%s/%s"):format(page, columns.list, columns.inspector, columns.preview))
    assert(preview.inspector:IsShown() and preview.inspector:GetWidth() == want.inspector, "inspector width at " .. page)
    assert(preview.canvas:GetWidth() == want.preview, "preview width at " .. page)
    assert(panel:IsShown() and panel:GetWidth() == want.list and OffsetX(panel) == 0, "list width or place at " .. page)
    local middle = want.list + want.gap
    local last = middle + (sharedLayout and want.inspector or want.preview) + want.gap
    assert(OffsetX(preview.canvas) == (sharedLayout and last or middle), "unexpected preview position at " .. page)
    assert(OffsetX(preview.inspector) == (sharedLayout and middle or last), "unexpected inspector position at " .. page)
end
preview.body:SetWidth(1600 - 2 * Layout.PAGE_PAD)
preview:Layout()

-- The inspector's two widths are its own (the columns place them). A new
-- width builds the shown panel again at that width; the old panel's controls
-- leave the search, so each setting keeps one identity.
assert(EXPECTED[1600].inspector == Inspector.WIDTH and EXPECTED[1296].inspector == Inspector.NARROW_WIDTH,
    "the columns and the inspector disagree on its width")
do
    assert(Nav.SelectPart("cast", { tab = "all" }))
    local wide = assert(AllSettings.Current(preview), "the castbar has no All settings panel")
    assert(Nav.Reveal("enemyCastOutlineSize", { kind = "enemy", quiet = true })
        and wide.rowByKey.enemyCastOutlineSize.frame:IsVisible(), "castbar outline did not open in All settings")
    local widget = assert(wide.order[1].shown[1].widgets[1], "the castbar's first group has no control")
    local basics = preview.inspector.current
    preview.body:SetWidth(900 - 2 * Layout.PAGE_PAD)
    preview:Layout()
    local narrow = AllSettings.Current(preview)
    assert(narrow and narrow ~= wide and narrow.width < wide.width and not wide.frame:IsShown(),
        "the narrow inspector kept the panel built for the wide one")
    assert(widget._msuf2ControlPartOf == wide.frame, "the old panel's control stayed in the search")
    assert(Nav.SelectPart("cast", { tab = "basics" }) and preview.inspector.current ~= basics,
        "the narrow inspector kept the Basics built for the wide one")
    local built = preview.inspector.current
    preview:Layout()
    assert(preview.inspector.current == built and AllSettings.Current(preview) == narrow,
        "a layout at the same width built the panels again")
    preview.body:SetWidth(1600 - 2 * Layout.PAGE_PAD)
    preview:Layout()
    assert(Nav.SelectPart("plate", { tab = "basics" }))
end

-- 2. No accordion section: none is built, not at open, not for another plate
-- type, not after an exact jump (it lands in the inspector, NameplatesNav).
local function NoSections(when)
    for id in pairs(M.cache.suite_nameplates.sections or {}) do
        assert(not id:find("^suite_nameplates_"), "the page built the accordion section " .. id .. " " .. when)
    end
    assert(not ui.sections and not ui.viewStrip, "the page kept its section filter or the Show all settings line")
end
NoSections("at open")
Workspace.Open("friendly")
NoSections("for friendly plates")
P.OpenNameplateSetting("enemyCastHeight")
mw:RunTimers(1000)
NoSections("after an exact jump")
Workspace.Open("enemy")

-- Opening parts and plate types builds a part's panel once (a one-page part
-- shows its All settings, owner rule 4): cached panels come back unbuilt on
-- both plate types; the idle editor runs nothing per frame.
do
    local Rows = P.NameplatesSettingRows
    local function Count(list)
        local count = 0
        for _ in pairs(list) do count = count + 1 end
        return count
    end
    local build, rows = Rows.Build, 0
    assert(Nav.SelectPart("castTime", { tab = "basics" }))
    Workspace.Open("friendly")
    Workspace.Open("enemy")
    assert(Nav.SelectPart("castTime", { tab = "basics" }))
    local cached = Count(preview.inspector.panels)
    Rows.Build = function(...) rows = rows + 1 return build(...) end
    Workspace.Open("friendly")
    Workspace.Open("enemy")
    assert(Nav.SelectPart("castTime", { tab = "basics" }))
    Rows.Build = build
    assert(rows == 0 and Count(preview.inspector.panels) == cached, "switching parts or plate types built panels again")
    assert(not preview.canvas:GetScript("OnUpdate") and not preview.body:GetScript("OnUpdate"), "the idle editor runs per frame")
    assert(Nav.SelectPart("plate", { tab = "basics" }))
end

-- Top bar as drawn: "Reset <plate type>" follows the plate type, "Copy…"; the Reset menu holds the rare actions.
assert(P.HM.GetControlLabel(ui.copy):GetText() == "Copy…", "Copy lost its caption")
assert(P.HM.GetControlLabel(ui.reset):GetText() == "Reset Enemy", "Reset does not name the plate type")
Workspace.Open("friendlyNpc")
assert(P.HM.GetControlLabel(ui.reset):GetText() == "Reset Friendly NPC", "Reset did not follow the plate type")
Workspace.Open("enemy")
Click(ui.reset)
local more = {}
for _, entry in ipairs(menus[ui.reset] or {}) do more[entry.text] = entry end
assert(M.PageHasReset("suite_nameplates") and type(M.ResetPageToDefaults) == "function", "the host toolbar lost the Nameplates reset")
for _, label in ipairs({ "Reset Enemy", "Reset nameplate bars", "Reset nameplate castbar textures", "Layout templates" }) do
    assert(more[label], "the Reset menu has no " .. label)
end
-- The canvas shows no hint (owner rule 7), so there is no tip to bring back.
assert(not more["Show tips again"] and not preview.hintFrame, "the preview still carries its one-time hint")
-- A jump leaves All nameplates for the plate type's tab, so the inspector shows its control.
Workspace.Open("all")
assert(preview.groupPreviewEnabled and Workspace.Tab() == "all", "the All nameplates tab did not show every plate type")
assert(Nav.Reveal("enemyCastHeight") and not preview.groupPreviewEnabled and preview.inspector:IsShown()
    and Inspector.Tab(preview) == "all" and Workspace.Tab() == "enemy", "a jump from All nameplates did not show its control")
AllSettings.State().partTab.cast = nil
assert(Nav.SelectPart("plate", { tab = "basics" }))

-- 3. The pinned Whole nameplate row: first, selected while nothing else is.
local global = assert(panel.globalRow, "the list has no Whole nameplate row")
local function Row(key)
    for _, row in ipairs(panel.rows) do if row.def.key == key then return row end end
    error("missing row " .. key)
end
Elements.Inspect(preview, Elements.BY_KEY.name, true)
assert(Elements.Current(preview) == Elements.BY_KEY.name, "a part could not be selected")
Click(global)
assert(Elements.Current(preview) == nil and panel.order[1] == global and global.listY == 0,
    "Whole nameplate is not the pinned first row or did not select the global part")
assert(global.text:GetText() == "Whole nameplate", "the pinned row lost its name")

-- A hidden switch releases its room to the real outline value on both clients.
local borderRow = Row("border")
local savedY = borderRow.listY
assert(borderRow.status:GetText() == "Current appearance" and borderRow.switch and not borderRow.switch:IsShown())
P.ElementList.Place(borderRow, panel.content, savedY, 120)
local stackedHeight = 6 + borderRow.text:GetHeight() + borderRow.status:GetHeight()
assert(borderRow:GetHeight() == math.max(borderRow.baseHeight, stackedHeight)
    and borderRow.text:GetWidth() >= 120 - borderRow.labelLeft - 8
    and borderRow.status:GetWidth() > 0, "the native value clipped the narrow Nameplates part title")
local _, _, _, _, nameOffset = borderRow.text:GetPoint()
local _, _, _, _, valueOffset = borderRow.status:GetPoint()
assert(valueOffset + borderRow.text:GetHeight() <= nameOffset + 1,
    "the dropdown value overlaps the wrapped part name")
P.ElementList.Place(borderRow, panel.content, savedY, panel.clip:GetWidth())

-- 4. A switch writes the part's presence; enemy auras write NPC and player keys together.
local name = Row("name")
assert(name.switch and name.switch:IsShown() and Row("health").lock and not Row("health").switch,
    "a part has no switch or the health bar lost its lock")
assert(P.Get(ID, "enemyNameVisible") ~= false, "the fixture starts with the name off")
local nameY = name.listY
Click(name.switch)
assert(P.Get(ID, "enemyNameVisible") == false, "the switch did not take the name off")
-- 5. The switch marks the part off. Its label stays readable in the same row.
assert(name:IsShown() and name.listY == nameY and not panel.offHeader
    and name.switch.on == false and name.switch.enabled and name.text:GetAlpha() == 1,
    "the off switch or its readable name moved or changed state")
assert(Row("castText").indent == 12 and Row("cast").indent == 0, "the castbar's details do not indent under it")
assert(P.SetMany(ID, { enemyNpcAuraMode = 2, enemyPlayerAuraMode = 2, enemyNpcDebuffs = true, enemyPlayerDebuffs = true }))
preview:Paint()
local debuffs = Row("auras")
Click(debuffs.switch)
assert(P.Get(ID, "enemyNpcDebuffs") == false and P.Get(ID, "enemyPlayerDebuffs") == false,
    "the Debuffs switch did not write both enemy keys")
Click(debuffs.switch)
assert(P.Get(ID, "enemyNpcDebuffs") == true and P.Get(ID, "enemyPlayerDebuffs") == true,
    "the Debuffs switch did not turn both enemy keys back on")

-- The registry decides a row's control: Target size has a switch (the element
-- model had none), the cast shield a lock; the switch writes as the inspector's.
assert(Row("castShield").lock and not Row("castShield").switch, "the cast shield is not locked as the registry says")
local scale = Row("targetScale")
assert(scale.switch and scale.switch:IsShown(), "Target size has no switch")
local scaled = P.Get(ID, "targetScaleEnabled") == true
Click(scale.switch)
assert((P.Get(ID, "targetScaleEnabled") == true) == not scaled, "the Target size switch did not write its setting")
Click(scale.switch)
assert((P.Get(ID, "targetScaleEnabled") == true) == scaled, "the Target size switch did not switch back")

-- 6. All | On: On lists only what is on.
Click(panel.filterOn)
assert(not name:IsShown() and Row("health"):IsShown(), "On kept an off part or hid one that is on")
Click(panel.filterAll)
assert(name:IsShown() and name.listY == nameY, "All did not bring the off part back in its place")
-- The filter is a two-part switch sized from its words (never cut short to
-- "..."); the chosen part carries the accent; each part explains itself.
assert(panel.filterAll.text:GetText() == "All" and panel.filterOn.text:GetText() == "On", "the filter lost its words")
for _, button in ipairs({ panel.filterAll, panel.filterOn }) do
    assert(button:GetWidth() >= math.ceil(button.text:GetStringWidth()) + 16, "the filter's " .. button.text:GetText() .. " is cut short")
    assert(button._msuf2TooltipWired == "manual", "the filter's " .. button.text:GetText() .. " has no tooltip")
end
assert(panel.filterAll.fill.colorTexture[4] > 0 and panel.filterOn.fill.colorTexture[4] == 0, "All does not show as chosen")

-- Live state: a switch turns its row on at once (not dimmed, no status) and
-- its group counts it; a part held off by another setting says so (dimmed, the
-- setting on hover and in the inspector's "Off because" line) and follows that
-- setting without a click on the list.
do
    local text, before = panel.headers.text, tonumber(panel.headers.text.count:GetText():match("^(%d+)"))
    Click(name.switch)
    assert(P.Get(ID, "enemyNameVisible") ~= false and name.text:GetAlpha() == 1 and name.status:GetText() == "",
        "the name's row stayed dimmed after its switch turned it on")
    assert(tonumber(text.count:GetText():match("^(%d+)")) == before + 1, "the group's on count did not follow the switch")
    Click(name.switch)
    local custom, countdown, auras = Row("CustomOne"), Row("auraCountdown"), panel.headers.auras
    local firstKey = "auraEnemyCustom1Visible"
    local label = P.Tr(P.catalog[ID].rules[firstKey].label)
    assert(P.SetMany(ID, {
        auraEnemyCustom1Visible = false, auraEnemyCustom2Visible = false, auraEnemyCustom3Visible = false,
        auraEnemyDotsVisible = false, enemyAuraTimeText = true,
    }))
    mw:RunTimers(1000)
    assert(countdown.switch.on and countdown.text:GetAlpha() < 1 and (countdown.reason or ""):find(label, 1, true),
        "the countdown does not identify the custom row that would make it visible")
    assert(Nav.SelectPart("auraCountdown", { tab = "basics" }))
    mw:RunTimers(1000)
    local reason = preview.inspector.reason
    assert(reason:IsShown() and (reason.text:GetText() or ""):find(label, 1, true),
        "the inspector does not name the custom row that keeps the countdown hidden")

    -- Each custom row owns its switch. Opening it makes the independently enabled countdown visible.
    local writes, original = {}, P.SetMany
    P.SetMany = function(id, values)
        writes[#writes + 1] = values
        return original(id, values)
    end
    local before = tonumber(auras.count:GetText():match("^(%d+)"))
    Click(custom.switch)
    mw:RunTimers(1000)
    assert(#writes == 1 and writes[1][firstKey] == true and next(writes[1]) == firstKey and next(writes[1], firstKey) == nil,
        "enabling a custom row should change just its own setting in one undo step")
    assert(countdown.text:GetAlpha() == 1 and countdown.status:GetText() == "" and not reason:IsShown()
        and tonumber(auras.count:GetText():match("^(%d+)")) > before, "the inspector or count did not follow the row switch")
    Click(countdown.switch)
    mw:RunTimers(1000)
    assert(#writes == 2 and writes[2].enemyAuraTimeText == false and P.Get(ID, firstKey), "countdown switch changed its row")
    Click(countdown.switch)
    Click(custom.switch)
    P.SetMany = original
    mw:RunTimers(1000)
    assert(P.Get(ID, firstKey) == false and P.Get(ID, "enemyAuraTimeText") == true
        and (countdown.reason or ""):find(label, 1, true), "closing the last row lost the countdown preference or its reason")
    assert(Nav.SelectPart("plate", { tab = "basics" }))
    mw:RunTimers(1000)
end

-- Groups fold like MSUF's sidebar: its caret on the right, the count stays,
-- the rows and the keys skip the group, the menu state keeps it; selecting a
-- part opens its group, a repaint does not undo a fold.
do
    local cast, castTime = panel.headers.cast, Row("castTime")
    local count = cast.count:GetText()
    assert(cast.fold and cast.fold.texture == "Interface\\ChatFrame\\ChatFrameExpandArrow" and cast.fold.rotation == math.pi * 0.5,
        "the castbar group has no open caret")
    Click(cast)
    local closed = P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_NameplatesParts").closed
    assert(closed.cast == true and not castTime:IsShown() and cast:IsShown() and cast.count:GetText() == count
        and cast.fold.rotation == 0, "the castbar group did not fold, or lost its count")
    for _, row in ipairs(panel.order) do assert(not (row.def and row.def.group == "cast"), "the keys still reach a folded row") end
    assert(Nav.SelectPart("castTime", { tab = "basics" }) and castTime:IsShown() and not closed.cast,
        "selecting a part did not open its folded group")
    Click(cast)
    preview:Paint()
    assert(not castTime:IsShown(), "a repaint opened the group folded while its part stayed selected")
    assert(Nav.SelectPart("castTime", { tab = "basics" }) and castTime:IsShown(), "a jump to the selected part did not open its group")
    assert(Nav.SelectPart("plate", { tab = "basics" }))
end

-- The fold state is read from the menu once, when the list is built; a
-- layout (every preview paint lays the list out) does not ask again.
do
    local bridge = P.Suite.HostBridge
    local get, calls = bridge.GetPersistentMenuState, 0
    bridge.GetPersistentMenuState = function(...) calls = calls + 1 return get(...) end
    for _ = 1, 3 do
        calls = 0
        P.ElementList.Layout(panel)
        assert(calls <= 1, "a layout of the parts list read the menu state " .. calls .. " times")
    end
    bridge.GetPersistentMenuState = get
    -- A host without MSUF's arrow media: the caret is the same texture.
    local cast, menuArrow = panel.headers.cast, bridge.MenuArrow
    bridge.MenuArrow = function() return false end
    P.ElementList.PaintFold(cast, true, panel, "cast")
    bridge.MenuArrow = menuArrow
    assert(cast.fold:IsShown() and cast.fold.texture == "Interface\\ChatFrame\\ChatFrameExpandArrow" and cast.fold.rotation == 0,
        "the fold caret disappeared without the host's arrow media")
    P.ElementList.Layout(panel)
end

-- A selection from the preview (a click on a part, a jump to its offsets)
-- opens its folded group and scrolls its row into view; a row already in
-- view does not move the list.
do
    local frame, target = panel.headers.frame, Row("targetScale")
    -- The fixture does not resolve two-point anchors: the clip gets a page's height.
    local height = panel.clip:GetHeight()
    panel.clip:SetHeight(400)
    Click(global)
    if not frame.folded then Click(frame) end
    P.ElementList.Scroll(panel, 0)
    assert(frame.folded and not target:IsShown() and panel.contentHeight > panel.clip:GetHeight(),
        "the frame group did not fold, or the list fits without scrolling")
    Elements.Inspect(preview, Elements.BY_KEY.targetScale, true)
    local top, visible = panel.offset, panel.clip:GetHeight()
    assert(target:IsShown() and not frame.folded and top > 0 and target.listY >= top
        and target.listY + target:GetHeight() <= top + visible, "a selection from the preview did not scroll its row into view")
    local near
    for _, row in ipairs(panel.order) do
        if row.def and row ~= target and row.listY >= top and row.listY + row:GetHeight() <= top + visible then near = row end
    end
    Elements.Inspect(preview, assert(near, "no other row is in view").def, true)
    assert(panel.offset == top, "a selection already in view moved the list")
    Click(global)
    P.ElementList.Scroll(panel, 0)
    panel.clip:SetHeight(height)
end

-- The filter measures its words again when the list shows (the menu's font
-- or scale may have changed meanwhile).
do
    local text = panel.filterOn.text
    text.GetStringWidth = function() return 60 end
    MenuWorld.FireScript(panel, "OnShow")
    text.GetStringWidth = nil
    assert(panel.filterOn:GetWidth() == 76, "the filter did not measure its words again on show")
    MenuWorld.FireScript(panel, "OnShow")
end

-- The keys of the list: Down moves the selection, Space switches the part.
Click(global)
local keys = assert(panel.keys, "the list has no keys")
keys:GetScript("OnArrowPressed")(keys, "DOWN")
local first = Elements.Current(preview)
assert(first and first ~= nil and panel.order[2].def == first, "Down did not select the first part")
Elements.Inspect(preview, Elements.BY_KEY.name, true)
keys:GetScript("OnSpacePressed")(keys)
assert(P.Get(ID, "enemyNameVisible") == true, "Space did not switch the selected part")

-- The player folds the selected part's group: Down goes to the row after the
-- group, Up to the row before it (not to the ends of the list); Space
-- switches the part and Enter goes on with it; the group stays folded.
-- (The Text group: Castbar is the last group, as on the unit frame.)
do
    local text, row, model = panel.headers.text, Row("healthText"), panel.model
    local def = Elements.BY_KEY.healthText
    local function FoldOnPart()
        assert(Nav.SelectPart("healthText", { tab = "basics" }) and row:IsShown(), "the health text could not be selected")
        Click(text)
        assert(text.folded and not row:IsShown() and Elements.Current(preview) == def,
            "the text group did not fold around its selected part")
    end
    FoldOnPart()
    local before, after = panel.order[row.slot], panel.order[row.slot + 1]
    assert(before and before.def and before.listY < text.listY and after and after.def and after.listY > text.listY,
        "the keys' rows around the folded group are not its neighbours")
    keys:GetScript("OnArrowPressed")(keys, "DOWN")
    assert(Elements.Current(preview) == after.def and text.folded, "Down from a folded part did not go to the row after its group")
    FoldOnPart()
    keys:GetScript("OnArrowPressed")(keys, "UP")
    assert(Elements.Current(preview) == before.def and text.folded, "Up from a folded part did not go to the row before its group")
    FoldOnPart()
    local key, on = model.Presence(preview, def)
    keys:GetScript("OnSpacePressed")(keys)
    assert(key and select(2, model.Presence(preview, def)) == not on and text.folded and not row:IsShown(),
        "Space did not switch the folded part, or unfolded its group")
    keys:GetScript("OnSpacePressed")(keys)
    assert(select(2, model.Presence(preview, def)) == on, "Space did not switch the folded part back")
    local entered, enter = nil, model.Enter
    model.Enter = function(_, part) entered = part end
    keys:GetScript("OnEnterPressed")(keys)
    model.Enter = enter
    assert(entered == def and text.folded, "Enter did not go on with the folded part")
    Click(text)
    assert(not text.folded and Nav.SelectPart("plate", { tab = "basics" }))
end

-- A row click selects through NameplatesNav: the part's remembered tab
-- (Basics at first), and an overlay of another part closes. Enter moves the
-- keys on to the inspector's first value box.
local Overlay = P.NameplatesOverlay
AllSettings.State().partTab.name = nil
Click(global)
Overlay.Open(preview, "visibilityRules", "visibility", "enemy")
Click(name)
local _, selectedPart, selectedTab = Nav.Current()
assert(selectedPart == "name" and selectedTab == "basics" and not Overlay.IsOpen(),
    "a row click did not select the part through the navigation")
-- (The name's text size moved to the preview: the border's thickness is a
-- number field, the first value box of its Basics.)
do
    Click(Row("border"))
    local focused, setFocus = nil, methods.SetFocus
    methods.SetFocus = function(self) focused = self end
    keys:GetScript("OnEnterPressed")(keys)
    methods.SetFocus = setFocus
    local owner = focused and focused:GetParent()
    while owner and owner ~= preview.inspector do owner = owner:GetParent() end
    assert(focused and focused:GetObjectType() == "EditBox" and owner == preview.inspector,
        "Enter did not move the keys to the inspector")
    Click(name)
end

-- The list's switch is the part's one: the inspector has none.
assert(preview.inspector.switch == nil, "the inspector still has a switch")
Click(name.switch)
mw:RunTimers(1000)
assert(P.Get(ID, "enemyNameVisible") == false and name.switch.on == false, "the list's switch did not turn the part off")
Click(name.switch)
mw:RunTimers(1000)
assert(P.Get(ID, "enemyNameVisible") == true and name.switch.on == true, "the list's switch did not turn the part on")

-- A click on a part's handle selects it and keeps its remembered tab (Basics
-- at first); a right-click opens its All settings.
do
    local nameHandle = assert(P.NameplatesElementPanel.Handle(preview, Elements.BY_KEY.name), "the name has no handle")
    Click(global)
    Click(nameHandle)
    assert(Elements.Current(preview) == Elements.BY_KEY.name and Inspector.Tab(preview) == "basics",
        "a click on the name's handle did not select it on Basics")
    Click(nameHandle, "RightButton")
    local shown = AllSettings.Current(preview)
    assert(Inspector.Tab(preview) == "all" and shown and shown.part.key == "name",
        "a right-click on the name's handle did not open its All settings")
    Click(global)
    Click(nameHandle)
    assert(Inspector.Tab(preview) == "all", "a click on the handle forgot the part's remembered tab")
    AllSettings.State().partTab.name = nil
end

-- Every element the preview draws, with every part on, on every plate kind:
-- a click selects its part (the inspector follows), and the arrow keys move
-- it (an element without a position of its own, a duration bar, has a size).
do
    local config, saved = P.S.Config(ID), {}
    for key, value in pairs(config) do saved[key] = value end
    local Registry, checked, nudges = P.NameplatesRegistry, 0, 0
    for _, kind in ipairs(Registry.KINDS) do
        Workspace.Open(kind)
        for _, def in ipairs(Elements.LIST) do
            local model = P.NameplatesElementPanel.Model
            local key, on = model.Applies(preview, def) and model.Presence(preview, def)
            if key and not on then P.NameplatesElementPanel.SetPresence(preview, def, true) end
        end
        preview:Paint()
        for _, handle in ipairs(preview.handles) do
            if handle:IsVisible() and preview:CanMoveHandle(handle) then
                Click(handle)
                local def = Elements.Current(preview)
                local part = def and Registry.Part(def.key)
                assert(preview.body._selectedHandle == handle and part and preview.inspector.part == part,
                    kind .. ": a click on " .. tostring(handle._key) .. " did not select its part")
                assert(handle.keyX or handle.keyY or P.NameplatesSize.Keys(handle),
                    kind .. ": " .. tostring(handle._key) .. " has neither a position nor a size")
                local axis = handle.keyX or handle.keyY
                local before = axis and P.Get(ID, axis)
                -- Alternate the direction: the host skips a repeated nudge in the same instant.
                local step = nudges % 2 == 0 and 1 or -1
                if axis then
                    nudges = nudges + 1
                    assert(preview.kit:Arrow(handle.keyX and step or 0, handle.keyX and 0 or step), kind .. ": the arrow keys "
                        .. "were refused on " .. tostring(handle._key))
                    assert(P.Get(ID, axis) ~= before, kind .. ": the arrow keys did not move " .. tostring(handle._key))
                    P.Set(ID, axis, before)
                end
                checked = checked + 1
            end
        end
        for key in pairs(config) do config[key] = saved[key] end
        for key, value in pairs(saved) do config[key] = value end
    end
    Workspace.Open("enemy")
    preview:Paint()
    assert(checked > 80, "only " .. checked .. " preview elements were clicked")
end

-- 7. A click on the empty canvas selects the whole nameplate (a drag pans).
Elements.Inspect(preview, Elements.BY_KEY.name, true)
local canvas = preview.canvas
canvas:GetScript("OnMouseDown")(canvas, "LeftButton")
canvas:GetScript("OnMouseUp")(canvas, "LeftButton")
assert(Elements.Current(preview) == nil and not canvas:GetScript("OnUpdate"), "the empty canvas click did not select the whole plate")

-- The preview shows the plate as it is: no Labels switch and no name tags
-- (a hover outlines the part; its name is its list row's).
assert(not preview.labelsButton and preview.showLabels == nil, "the preview kept its Labels switch")
for _, entry in ipairs(preview.zoomControls) do
    assert(P.HM.GetControlLabel(entry[1]):GetText() ~= "Labels", "the toolbar kept Labels")
end
do
    local hovered = assert(P.NameplatesElementPanel.Handle(preview, Elements.BY_KEY.health), "the health bar has no handle")
    P.NameplatesElementPanel.Model.Hover(preview, Elements.BY_KEY.health, true)
    P.NameplatesElementPanel.Model.Hover(preview, Elements.BY_KEY.health, false)
    assert(not hovered.previewTag, "a hover drew a name tag on the preview")
end

-- 8. The true preview: a part that is off is not drawn (no Ghost, no dashed
-- box); switched on, it is drawn again.
assert(not preview.ghostButton and not preview.raidPalette, "the preview kept Ghost or the raid mark strip")
assert(P.SetMany(ID, { enemyNameVisible = false }))
preview:Paint()
local handle = assert(P.NameplatesElementPanel.Handle(preview, Elements.BY_KEY.name), "the name has no preview handle")
assert(not handle:IsShown() and not handle.previewGhost, "a part that is off was drawn")
assert(P.SetMany(ID, { enemyNameVisible = true }))
preview:Paint()
assert(handle:IsShown(), "the name did not come back when it was switched on")

-- 9. The Sample menu's switches are states ("~= false"): the default sample
-- draws every part that is on; a switch turned off takes its state away.
assert(P.SetMany(ID, { enemyRaidIcon = true, enemyTargetMarker = true, enemyFocusMarker = true, enemyCastEnabled = 2 }))
preview:Paint()
local Tools = P.NameplatesEditorTools
local raid = preview.kit.entries["enemy.RaidIcon"]
assert(raid and raid.region:IsShown(), "the default sample hid the raid mark that is on")
assert(Tools.SetRaidMark(preview, 0) and not raid.region:IsShown(), "No raid mark kept the raid mark")
assert(Tools.SetRaidMark(preview, 3) and raid.region:IsShown() and preview.raidIndex == 3, "a chosen raid mark did not show")
local arrow = assert(preview.kit.entries["enemy.target"], "the target arrow has no handle")
assert(arrow.region:IsShown() and not Tools.SampleActive(preview, "targetSample"),
    "the default sample is the target or hid the target arrows that are on")
Tools.ToggleSample(preview, "targetSample")
assert(Tools.SampleActive(preview, "targetSample") and arrow.region:IsShown(), "Target did not make the plate the target")
Tools.ToggleSample(preview, "targetSample")
assert(not Tools.SampleActive(preview, "targetSample") and not arrow.region:IsShown(), "Target off kept the arrows")
preview.targetSample, preview.raidMarked = nil, nil
preview:Paint()
assert(raid.region:IsShown() and arrow.region:IsShown(), "the default sample did not come back")

-- The search field under "Parts" (the top bar has none): the list turns into the matching parts with their
-- settings, the other plate types' hits after a muted line; Enter opens the chosen row through the package's Open.
assert(ui.searchBar == nil, "the top bar still has a search box")
local find = assert(panel.find, "the parts list has no search field")
local function Type(text)
    find.box:SetText(text)
    find.box:GetScript("OnTextChanged")(find.box)
end
local revealed
local Search = P.NameplatesSearch
P.NameplatesSearch = { Open = Search.Open, Query = function(_, kind)
    return { parts = {}, settings = { { type = "setting", key = "enemyCastHeight", label = "Height", partKey = "raidIcon",
            kind = kind, tier = 1, path = { "Enemy", "Castbar", "Size" } } },
        otherKinds = { { type = "setting", key = "friendlyCastHeight", label = "Height", partKey = "raidIcon",
            kind = "friendly", tier = 1, path = { "Friendly", "Castbar" } } } }
end }
P.NameplatesNav = { SelectPart = function() return true end,
    Reveal = function(key, opts) revealed = { key = key, kind = opts and opts.kind } end }
Type("height")
assert(panel.query and #find.order == 4, "the search did not list the parts with their settings")
do
    local hit = find.order[2]
    assert(hit.kind == "setting" and hit.status, "search results need the normal label and value layout")
    local saved = hit.status:GetText()
    hit.status:SetText("Right of health bar")
    P.ElementList.Place(hit, panel.content, hit.listY, 120)
    local _, _, _, _, top = hit.text:GetPoint()
    local _, _, _, _, value = hit.status:GetPoint()
    assert(hit:GetHeight() > hit.baseHeight and value + hit.text:GetHeight() <= top + 1,
        "the value clipped the search result at narrow width")
    hit.status:SetText(saved or "")
    P.ElementList.Place(hit, panel.content, hit.listY, panel.clip:GetWidth())
end
find.box:GetScript("OnArrowPressed")(find.box, "DOWN")
find.box:GetScript("OnArrowPressed")(find.box, "DOWN")
find.box:GetScript("OnEnterPressed")(find.box)
assert(revealed and revealed.key == "friendlyCastHeight" and revealed.kind == "friendly",
    "Enter did not jump to the chosen result")
P.NameplatesSearch, P.NameplatesNav = Search, Nav
-- Parts are found by their search words too; Enter selects the part.
Type("skull")
assert(find.order[1] and find.order[1].target.partKey == "raidIcon", "the search did not find the raid mark by skull")
find.box:GetScript("OnEnterPressed")(find.box)
assert(Elements.Current(preview) == Elements.BY_KEY.raidIcon, "Enter did not select the part")
Type("")
assert(panel.query == nil, "clearing the field did not bring the list back")

-- All settings draws its marks with textures, not glyphs the fonts lack: the
-- fold caret of a big part and the row's changed dot. A closed folding group
-- says "N changed" and its summary follows a change (no group reset button).
do
    local Rows = P.NameplatesSettingRows
    -- (The castbar's size is the preview's: its changes show in the selection bar, not here.)
    local KEY = "enemyInterruptFeedbackDuration"
    local look = Rows.LookValue(KEY)
    assert(Nav.Reveal(KEY, { kind = "enemy", quiet = true }))
    P.Set(ID, KEY, look + 0.5)
    mw:RunTimers(200)
    M.Theme.StopAllMenuAnimations()
    local size = AllSettings.Current(preview).groups.interrupt
    assert(size.style == "fold", "the castbar (a big part) does not fold its groups")
    assert(size.chevron:GetObjectType() == "Texture" and size.chevron.rotation == math.pi * 0.5, "the group's caret is not a texture")
    assert(size.changed == nil, "the group has its own reset button again")
    -- Folding plays MSUF's menu click (owner, 2026-12-01), once per fold.
    local clicks, MenuClick = 0, P.HM.PlayMenuClickSound
    assert(type(MenuClick) == "function", "the host bridge has no menu click")
    P.HM.PlayMenuClickSound = function() clicks = clicks + 1 end
    Click(size.header)
    assert(not size.open and (size.count:GetText() or ""):find("1 changed", 1, true) and size.summary == nil,
        "a closed group should show its changed count without a folded summary line")
    Click(size.header)
    P.HM.PlayMenuClickSound = MenuClick
    assert(clicks == 2, ("folding played %d clicks for 2 folds"):format(clicks))
    local row = AllSettings.Current(preview).rowByKey[KEY]
    assert(row.dot:GetObjectType() == "Texture" and row.dot:IsShown(), "the changed dot is not a texture")
    P.Set(ID, KEY, look)
    mw:RunTimers(200)
    AllSettings.State().partTab.cast = nil
    assert(Nav.SelectPart("plate", { tab = "basics" }))
end

-- The parts list builds the rows that can show first and the rest over the next frames (element_list_queue_checks.lua).
assert(loadfile(root .. "/tools/tests/element_list_queue_checks.lua"))({ P = P, widgets = world.widgets, panel = panel,
    Check = assert, label = "Nameplates" })

P.AnchoredContextMenu = anchored
print("ok Nameplates shell (" .. flavor .. ")")
