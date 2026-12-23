-- Real-host contract of the Nameplates inspector (plan package P2): every
-- part's All settings shows exactly the registry's settings, every mapped
-- setting is revealed inside the inspector (or its overlay) by
-- NameplatesNav, old section ids land, changed markers reset in one undo
-- step, Basics stays at eight rows, child rows jump, the overlay opens and
-- closes, and only the shown panel refreshes.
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
methods.SetPropagateKeyboardInput = methods.SetPropagateKeyboardInput or function(self, value) self.propagate = value end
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
-- One panel per part is the inspector of a page without homes: Nameplates opens its homes (the same reveal of every
-- setting, into its home: suite_nameplates_homes_contract.lua), so this checks that engine with the homes turned off.
P.EditorShell.Module("nameplates").spec.homes = nil

local PAGE, ID = "suite_nameplates", "nameplates"
local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
    return ok
end

-- Search finds the page's controls before any panel exists: count builds.
local Rows, Registry, Nav = P.NameplatesSettingRows, P.NameplatesRegistry, P.NameplatesNav
local AllSettings, Overlay, Inspector = P.NameplatesAllSettings, P.NameplatesOverlay, P.NameplatesInspector
local builds = 0
local Build = Rows.Build
Rows.Build = function(...)
    builds = builds + 1
    return Build(...)
end

assert(M.SelectPage(PAGE))
mw:RunTimers(1000)
local ui = assert(Nav.ui, "the page did not attach its navigation")
local inspector = assert(ui.inspector, "the preview has no inspector")
Check(builds == 0, "the page built setting rows before any part was opened")
local entry = M.cache[PAGE]
local sectionIds = {}
for id in pairs(entry.sections or {}) do
    if id:find("^suite_nameplates_") then sectionIds[#sectionIds + 1] = id end
end
Check(#sectionIds == 0, "the page still builds accordion sections: " .. table.concat(sectionIds, ", "))

local function Place()
    -- Wide enough for the editor to keep its inspector column.
    ui.body:SetSize(1500, 700)
    ui:Layout()
    inspector:ClearAllPoints()
    inspector:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, 0)
    inspector:SetSize(Inspector.WIDTH, 760)
    -- The fixture does not size anchored frames: give the clips their size.
    inspector.allHolder:SetSize(Inspector.WIDTH - 2, 636)
    inspector.allHolder.clip:SetSize(Inspector.WIDTH - 2, 636)
    inspector.clip:SetSize(Inspector.WIDTH - 2, 636)
    inspector:Show()
    Inspector.Refresh(ui)
end
Place()
-- The overlay frame is built on its first open; size its clip the same way.
Overlay.Open(ui, "visibilityRules", "visibility", "enemy")
Overlay.frame.clip:SetSize(680, 700)
Overlay.Close()
Check(builds > 0, "opening an overlay built nothing")
builds = 0

local catalog = P.catalog[ID]
local suiteFont = Rows.SuiteFont()
local client = Suite.Client.isForever and "forever" or "retail"
-- Preview-edited settings (X/Y, size, layer: Registry.PreviewEdited) have no
-- row (owner 2026-12-01): the preview and its selection bar edit them; a
-- reveal selects the part and its element; a hint stays as a note.
-- A catalog color has no row: MSUF's color shortcut (:::) in the inspector
-- header is its one entry point (owner rule 1, Menu/EditorRegistry.RowId).
local function IsColor(record, key)
    local rule = not record.editor and catalog.rules[key]
    return rule and rule.color and true or false
end
local function Expected(record, key)
    if record.noControl or record.previewOnly or record.color or IsColor(record, key) then return false end
    if Registry.PreviewEdited(record) and not record.slider or Registry.IsSwitch(record, key) then return false end
    if (record.hidden == true or record.hidden == client) and not record.editor then return false end
    if record.font == "shared" then return not suiteFont end
    if record.font == "suite" then return suiteFont end
    return true
end

local function OpenAll(part)
    local state = AllSettings.State()
    state.open[part.key] = {}
    for _, group in ipairs(part.groups) do state.open[part.key][group.id] = true end
end

-- Every part on every plate kind: the panel's rows are the registry's.
local revealKeys, colorKeys, previewKeys, switchKeys = {}, {}, {}, {}
local function InspectorHome(part)
    if part.key == "castShield" then return Registry.Part("cast") end
    return part.checklistParent or part
end
for _, kind in ipairs(Registry.KINDS) do
    for _, part in ipairs(Registry.PartsFor(kind)) do
        OpenAll(part)
        Check(Nav.SelectPart(part.key, { kind = kind, tab = "all" }), "SelectPart failed: " .. part.key .. " " .. kind)
        local panel = AllSettings.Current(ui)
        local home = InspectorHome(part)
        if home ~= part then
            Check(panel and panel.part == home and panel.kind == kind, "selection lost its parent inspector: " .. part.key)
            if part.checklistParent then
                Check(ui.checklistItem == part, "selection lost its checklist item: " .. part.key)
            end
        elseif Check(panel and panel.part == part and panel.kind == kind, "no All settings panel for " .. part.key .. " " .. kind) then
            local shown, rowIds = {}, {}
            for _, group in ipairs(panel.order) do
                for _, row in ipairs(group.shown or {}) do
                    rowIds[#rowIds + 1] = row.id
                    for _, key in ipairs(row.spec.note and {} or row.keys) do shown[key] = row end
                end
            end
            for _, group in ipairs(Registry.GroupsFor(part, kind)) do
                for _, key in ipairs(Registry.SettingsFor(part, group, kind)) do
                    local record = Registry.Setting(key)
                    local want = Expected(record, key) and not Registry.Dropped(key)
                    if Registry.IsSwitch(record, key) and not Registry.Dropped(key) then
                        switchKeys[#switchKeys + 1] = { key = key, kind = kind, part = part }
                    elseif IsColor(record, key) and not Registry.Dropped(key) then
                        colorKeys[#colorKeys + 1] = { key = key, kind = kind, part = part }
                    elseif Registry.PreviewEdited(record) and not record.slider and not Registry.Dropped(key) then
                        previewKeys[#previewKeys + 1] = { key = key, kind = kind, part = part }
                    end
                    Check(want == (shown[key] ~= nil), ("%s %s %s: row %s, expected %s"):format(kind, part.key, key,
                        tostring(shown[key] ~= nil), tostring(want)))
                    if want and shown[key] then
                        for _, widget in ipairs(shown[key].widgets) do
                            Check(not (record.number and not record.slider and widget._msuf2ControlKind == "slider"),
                                ("%s %s %s: a slider for a number setting"):format(kind, part.key, key))
                        end
                    end
                    if want then revealKeys[#revealKeys + 1] = { key = key, kind = kind, part = part } end
                end
            end
            local counted = 0
            for _, group in ipairs(panel.order) do
                local settings = 0
                for _, row in ipairs(group.shown or {}) do
                    if not row.spec.note then settings = settings + 1 end
                end
                counted = counted + settings
                -- Every settings group folds, even with one row. A notes-only group has no heading.
                if group.style == "fold" then
                    Check(settings >= 1 and group.header:IsShown() and group.count:IsShown()
                        and tonumber((group.count:GetText() or ""):match("%d+")) == settings,
                        ("%s %s %s: the group header does not count its rows"):format(kind, part.key, group.registry.id))
                else
                    local caret = group.chevron and group.chevron:IsShown()
                    Check(settings == 0 and group.open and not caret and not group.count:IsShown()
                        and not group.header:IsMouseEnabled(), ("%s %s %s: a group of %d rows folds"):format(kind, part.key,
                        group.registry.id, settings))
                    Check((settings == 0) == (group.style == "none") and group.header:IsShown() == (group.style ~= "none"),
                        ("%s %s %s: header %s for %d rows"):format(kind, part.key, group.registry.id, group.style, settings))
                end
            end
            Check(counted == Registry.Count(part, kind, suiteFont), ("%s %s: %d rows, registry counts %d"):format(kind,
                part.key, counted, Registry.Count(part, kind, suiteFont)))
            for _, group in ipairs(panel.order) do
                for _, row in ipairs(group.shown or {}) do
                    Check(row.frame:IsVisible(), ("%s %s: row %s is not visible in its open group"):format(kind, part.key, row.id))
                    Check(#row.widgets > 0 or row.label ~= nil or row.spec.note and row.hint ~= nil,
                        ("%s %s: row %s has no control"):format(kind, part.key, row.id))
                end
            end
        end
    end
end

-- The shared Core 8 editor offers Basics above five rows. The standalone
-- fallback uses twelve. Both cap the short page at eight rows.
local splitLimit = P.HM.EditorShell and 5 or 12
if P.HM.EditorShell then assert(P.HM.EditorShell.BasicLimit == splitLimit, "Core editor split threshold changed") end
local split = 0
for _, kind in ipairs(Registry.KINDS) do
    for _, part in ipairs(Registry.PartsFor(kind)) do
        Nav.SelectPart(part.key, { kind = kind, tab = "basics" })
        local tabs = inspector.basicsTab:IsShown()
        Check(tabs == inspector.allTab:IsShown(), ("%s %s: one of the two tabs shows"):format(kind, part.key))
        if tabs then
            split = split + 1
            Check(Registry.Count(InspectorHome(part), kind, suiteFont) > splitLimit, ("%s %s: tabs on a part of %d rows"):format(kind, part.key,
                Registry.Count(part, kind, suiteFont)))
            local panel = inspector.current
            if Check(panel and panel:IsShown(), "no Basics for " .. part.key .. " " .. kind) then
                Check((panel.rowCount or 0) <= 8, ("%s %s: %d basics rows"):format(kind, part.key, panel.rowCount or 0))
            end
        else
            local panel = AllSettings.Current(ui)
            Check(panel and panel.part == InspectorHome(part) and inspector.allHolder:IsShown(),
                ("%s %s: a one-page part does not show its settings"):format(kind, part.key))
        end
    end
end
Check(split > 0, "no part shows the Basics | All settings tabs")
Nav.SelectPart("plate", { kind = "enemy", tab = "basics" })
Check(inspector.title:GetText() == P.Tr("Whole nameplate"), "nothing selected does not show the whole nameplate")
Nav.SelectPart("cast", { kind = "enemy", tab = "basics" })
local castTime
for _, row in ipairs(ui.elementPanel.rows) do
    if row.def.key == "castTime" then castTime = row break end
end
if Check(castTime and castTime:IsVisible(), "the parts list lacks the cast-time control") then
    castTime:GetScript("OnClick")(castTime, "LeftButton")
    local _, selected = Nav.Current()
    Check(selected == "castTime", "the parts list did not select the cast-time editor")
end

-- Every mapped setting: Nav.Reveal shows that control inside the clip (the
-- fixture has no layout engine, so the row's offset is checked against the
-- clip's scroll window).
local function Descends(frame, ancestor)
    while frame do
        if frame == ancestor then return true end
        frame = frame:GetParent()
    end
    return false
end
local function Inside(row, top, holder, widget)
    if not (row and top and row.frame:IsVisible()) then return false end
    if widget and not (widget:IsVisible() and Descends(widget, row.frame)) then return false end
    local visible, offset = holder.clip:GetHeight() or 0, holder.offset or 0
    return top >= offset - 0.5 and top + math.min(row.height, visible) <= offset + visible + 0.5
end
local revealed = 0
for _, target in ipairs(revealKeys) do
    local key = target.key
    if Check(Nav.Reveal(key, { kind = target.kind, quiet = true }), "Reveal failed: " .. key .. " " .. target.kind) then
        local kind, partKey, tab = Nav.Current()
        Check(kind == target.kind and partKey == target.part.key and tab == "all",
            ("Reveal %s landed on %s %s %s"):format(key, kind, partKey, tab))
        local record = Registry.Setting(key)
        local overlay = record.editor and record.editor:match("^overlay:")
        local personal = record.editor == "overlay:personalDisplay" and ui.personalPage
        if personal then
            Check(P.NameplatesWorkspace.Tab() == "personal" and personal.frame:IsVisible(), "personal search opened the wrong page")
        end
        local holder = personal and personal.panel or overlay and Overlay.frame or inspector.allHolder
        local content = personal or overlay and Overlay.Current() or AllSettings.Current(ui)
        local row = content and content.rowByKey[key]
        local top = row and (overlay and row.top or AllSettings.Offset(ui, row))
        if overlay and not row and content and content.special then
            row, top = { frame = content.special, height = 40 }, 0
        end
        local _, widget = M.RuntimeControlCatalog.FindBySettingKey("msufsuite.nameplates." .. key, PAGE)
        if widget and not (row and Descends(widget, row.frame)) then widget = nil end
        if Check(row ~= nil, "no control for " .. key) then
            Check(Inside(row, top, holder, widget), ("%s %s: the control is not inside the %s clip"):format(target.kind,
                key, overlay and "overlay" or "inspector"))
            revealed = revealed + 1
        end
        if personal then P.NameplatesWorkspace.Open(kind) elseif overlay then Overlay.Close() end
    end
end

-- A two-state setting has exactly one entry point, in the parts list or its parent's checklist.
for _, target in ipairs(switchKeys) do
    Check(Nav.Reveal(target.key, { kind = target.kind, quiet = true }), "switch search lost " .. target.key)
    local panel = ui.elementPanel
    local item = Registry.ItemOf(target.key)
    if item then
        local current = AllSettings.Current(ui)
        local row = current and current.rowByKey[target.key]
        Check(row and row.spec.checklist == item and row.frame:IsVisible(), "hidden checklist setting " .. target.key)
    else
        local row = panel.model.GLOBAL and panel.model.GLOBAL.key == target.part.key and panel.globalRow
        if not row then
            for _, candidate in ipairs(panel.rows) do
                if candidate.def.key == target.part.key then row = candidate break end
            end
        end
        Check(row and row.switch and row.switch:IsVisible(), "hidden part setting " .. target.key)
    end
end
Check(#switchKeys > 0, "no list switches were tested")

-- A color setting lands on its part's ::: shortcut (no row), which shows.
local colorsLanded = 0
for _, target in ipairs(colorKeys) do
    if Check(Nav.Reveal(target.key, { kind = target.kind, quiet = true }), "Reveal failed: " .. target.key .. " " .. target.kind) then
        local kind, partKey = Nav.Current()
        local chip = inspector.chips and inspector.chips.colors
        Check(kind == target.kind and partKey == target.part.key and chip and chip:IsShown(),
            ("color %s %s did not land on the ::: of %s"):format(target.kind, target.key, target.part.key))
        colorsLanded = colorsLanded + 1
    end
end
Check(colorsLanded > 0, "no color setting was checked")
-- A setting the preview edits lands on its part (no row) and selects its element in the preview.
local previewLanded, selectInPreview = 0, P.EditorShell.Module(ID).adapter.SelectInPreview
P.EditorShell.Module(ID).adapter.SelectInPreview = function(partKey, key, ...)
    previewLanded = previewLanded + 1
    return selectInPreview(partKey, key, ...)
end
for _, target in ipairs(previewKeys) do
    local before = previewLanded
    if Check(Nav.Reveal(target.key, { kind = target.kind, quiet = true }), "Reveal failed: " .. target.key) then
        local kind, partKey = Nav.Current()
        Check(kind == target.kind and partKey == target.part.key and previewLanded == before + 1,
            ("preview setting %s %s did not land on %s in the preview"):format(target.kind, target.key, target.part.key))
    end
end
P.EditorShell.Module(ID).adapter.SelectInPreview = selectInPreview
Check(#previewKeys > 0, "no preview-edited setting was checked")
-- MSUF's own colors (default font color, Friendly NPC Color) have no row
-- either: the part's ::: palette lists them and a hit lights the :::.
local Adapter = P.EditorShell.Module(ID).adapter
for _, host in ipairs({ { "nameplates.fontColorR", "Default font color" }, { "colors.npc.color.friendly", "Friendly NPC Color" } }) do
    local key, label = host[1], host[2]
    local part = Registry.PartOf(key)
    if Check(part and Nav.Reveal(key, { quiet = true }), "the host color " .. key .. " did not land") then
        local kind, partKey = Nav.Current()
        local chip = inspector.chips and inspector.chips.colors
        Check(partKey == part.key and chip and chip:IsShown(), key .. " did not land on the ::: of " .. part.key)
        local panel = AllSettings.Current(ui)
        Check(not (panel and panel.rowByKey[key]), key .. " is an inline color row again")
        local _, _, extra = Adapter.Colors(part, kind)
        local labels = {}
        for _, target in ipairs(extra and extra() or {}) do labels[target.label] = true end
        local available = key:find("^colors%.") and P.NameplateFonts.FriendlyNPCColorTarget()
            or not key:find("^colors%.") and not Rows.SuiteFont() and P.NameplateFonts.DefaultColorTarget()
        Check(not available or labels[P.Tr(label)], key .. " is not in its part's ::: palette")
    end
end

-- Old section ids (favourites, links) land on their part and group.
local LEGACY = { "castbar", "enemyPower", "auraWorkspace", "enemyVisibility", "auraSpellEmphasis", "platePersonalDisplay",
    "platePvpMarkers", "plateHealthDisplay", "enemyBasics", "neutralBasics", "enemyStyle", "neutralStyle",
    "enemyText", "enemyMarkers", "neutralMarkers", "classResources", "friendlyBasics", "friendlyNpcBasics", "friendlyStyle",
    "friendlyNpcStyle", "friendlyText", "friendlyCast", "friendlyMarkers", "friendlyNpcMarkers", "enemyRange",
    "enemyOpacity", "neutralRange", "neutralOpacity", "friendlyRange", "friendlyOpacity", "friendlyNpcRange",
    "friendlyNpcOpacity", "more", "preview_enemy", "preview_friendly", "preview_current" }
local resolve = entry._msuf2ResolveMissingSection
for _, id in ipairs(LEGACY) do
    local sectionId = PAGE .. "_" .. id
    local part, group = Registry.LegacySection(sectionId)
    if id:find("^preview_") then
        Check(resolve(sectionId) ~= nil, "the preview section " .. id .. " does not resolve")
    elseif Check(part ~= nil, "the registry has no home for " .. id) then
        Check(Nav.RevealSection(sectionId), "RevealSection failed: " .. id)
        local _, partKey, tab = Nav.Current()
        Check(partKey == part.key and tab == "all", ("%s landed on %s %s"):format(id, partKey, tab))
        local frame = resolve(sectionId)
        Check(frame ~= nil and frame:IsVisible(), "the missing-section resolver returned nothing for " .. id)
        local panel = AllSettings.Current(ui)
        -- A group of settings the preview alone edits has no rows to open: the hit lands on its part.
        local settings = 0
        for _, spec in ipairs(Rows.Plan(part, group, (Nav.Current()), Rows.SuiteFont())) do
            if not spec.note then settings = settings + 1 end
        end
        Check(settings == 0 or panel and panel.groups[group.id] and panel.groups[group.id].open, id .. " did not open its group")
    end
end
for _, key in ipairs({ "enemyRaidIconOffsetX", "friendlyStatusLeaderOffsetY", "enemyCastOffsetX" }) do
    if Registry.PartOf(key) then
        Check(resolve(PAGE .. "_status_offset_" .. key) ~= nil, "status offset " .. key .. " does not resolve")
    end
end

-- Exact search links on a page whose part was never opened build on demand.
local Bridge = Suite.HostBridge
for _, key in ipairs({ "enemyCastHeight", "auraEnemyCustom2Size", "friendlyStatusGroupSize", "plateOverlapV" }) do
    local part, group = Registry.PartOf(key)
    if part then
        local target = P.NameplateSearchTarget(catalog.rules[key])
        Check(target == Rows.SectionId(part, group), "the search target of " .. key .. " is " .. tostring(target))
        Check(Bridge.OpenExactMenuSetting(M, PAGE, PAGE .. "_castbar", "msufsuite.nameplates." .. key),
            "an exact link (old section id) did not land on " .. key)
        mw:RunTimers(200)
        local _, partKey = Nav.Current()
        Check(partKey == part.key, "the exact link to " .. key .. " selected " .. tostring(partKey))
        Overlay.Close()
    end
end

-- Changed markers: the row, its group and the status line; ↺ is one undo step.
local history, depth = 0, 0
local RunWithHistory = M.RunWithHistory
M.RunWithHistory = function(...)
    if depth == 0 then history = history + 1 end
    depth = depth + 1
    local results = { RunWithHistory(...) }
    depth = depth - 1
    return unpack(results)
end
-- (Position and size mark their changes in the preview's selection bar: the inspector counts its own settings.)
local DURATION, FLASH = "enemyInterruptFeedbackDuration", "enemyInterruptFeedbackFlash"
Nav.Reveal(DURATION, { kind = "enemy", quiet = true })
local look = Rows.LookValue(DURATION)
P.SetMany(ID, { enemyCastHeight = Rows.LookValue("enemyCastHeight") + 3 })
P.Set(ID, DURATION, look + 0.5)
mw:RunTimers(200)
local castRow = AllSettings.Current(ui).rowByKey[DURATION]
Check(castRow.changed and castRow.reset:IsShown() and castRow.accent:IsShown(), "a changed setting shows no marker")
local castGroup = AllSettings.Current(ui).groups.interrupt
-- One reset each (owner, 2026-12-01): the row's mark and the part's Reset; no group reset button and no
-- "N changed" in the status line. A closed folding group still says how many of its settings changed.
-- The part's changes are its own settings: the preview's castbar height is not one of them.
Check(inspector.statusReset:IsShown(), "the part's Reset does not show the change")
Check(not (inspector.status:GetText() or ""):find("changed", 1, true), "the status line repeats the change")
local changedKeys = Inspector.ChangedKeys(inspector.part, inspector.kind)
Check(#changedKeys == 1 and changedKeys[1] == DURATION,
    "the part's changes are not just " .. DURATION .. " (counts the preview's castbar height?)")
if castGroup.style == "fold" then
    castGroup.header:GetScript("OnClick")(castGroup.header)
    Check(not castGroup.open and (castGroup.count:GetText() or ""):find("1 changed", 1, true) ~= nil,
        "a closed group does not say what changed")
    castGroup.header:GetScript("OnClick")(castGroup.header)
    castRow = AllSettings.Current(ui).rowByKey[DURATION]
end
P.SetMany(ID, { enemyCastHeight = Rows.LookValue("enemyCastHeight") })
history = 0
castRow.reset:GetScript("OnClick")(castRow.reset)
mw:RunTimers(200)
Check(P.Get(ID, DURATION) == look, "↺ did not restore the Look value")
Check(history == 1, ("↺ took %d undo steps"):format(history))
Check(not castRow.reset:IsShown(), "the marker stays after the reset")
P.SetMany(ID, { [DURATION] = look + 0.3, [FLASH] = not Rows.LookValue(FLASH) })
mw:RunTimers(200)
history = 0
local origConfirm, resetConfirmed = P.Confirm, 0
P.Confirm = function(_, _, onAccept)
    resetConfirmed = resetConfirmed + 1
    onAccept()
end
inspector.statusReset:GetScript("OnClick")(inspector.statusReset)
P.Confirm = origConfirm
mw:RunTimers(200)
Check(resetConfirmed == 1 and history == 1 and P.Get(ID, DURATION) == look and P.Get(ID, FLASH) == Rows.LookValue(FLASH),
    "the part's Reset is not a confirmed single undo step")
M.RunWithHistory = RunWithHistory

-- The overlay: opens over the list and inspector, Back/Done/Esc close it.
Check(Nav.Reveal("plateOverlapV", { kind = "enemy", quiet = true }), "the stacking overlay did not open")
Check(Overlay.IsOpen() and Overlay.frame:GetWidth() <= 684, "the overlay is not open at its width")
Overlay.frame:GetScript("OnKeyDown")(Overlay.frame, "ESCAPE")
Check(not Overlay.IsOpen(), "Esc did not close the overlay")
Nav.Reveal("auraEnemyCustom1Spells" .. (flavor == "Forever" and "Forever" or "Retail"), { kind = "enemy", quiet = true })
if Check(Overlay.IsOpen(), "the spell list overlay did not open") then
    Overlay.frame.done:GetScript("OnClick")(Overlay.frame.done)
    Check(not Overlay.IsOpen(), "Done did not close the overlay")
end

-- Only the shown panel refreshes; reopening a part builds nothing.
Nav.SelectPart("cast", { kind = "enemy", tab = "all" })
local castPanel = AllSettings.Current(ui)
Nav.SelectPart("name", { kind = "enemy", tab = "all" })
local namePanel = AllSettings.Current(ui)
local hidden, visible = 0, 0
local function Count(panel, add)
    for _, group in pairs(panel.groups) do
        for _, row in pairs(group.rows) do
            for index, refresh in ipairs(row.refreshers) do
                row.refreshers[index] = function(...) add() return refresh(...) end
            end
        end
    end
end
Count(castPanel, function() hidden = hidden + 1 end)
Count(namePanel, function() visible = visible + 1 end)
local pageRefreshers = #(entry.refreshers or {})
P.Set(ID, "enemyNameSize", (P.Get(ID, "enemyNameSize") or 10) + 1)
mw:RunTimers(500)
Check(hidden == 0, ("the hidden castbar panel ran %d refreshers"):format(hidden))
Check(visible > 0, "the shown panel did not refresh")
builds = 0
Nav.SelectPart("cast", { kind = "enemy", tab = "all" })
Nav.SelectPart("name", { kind = "enemy", tab = "all" })
Check(builds == 0, ("reopening built parts built %d rows"):format(builds))
Check(#(entry.refreshers or {}) == pageRefreshers, "opening parts added page refreshers")

if #failures > 0 then
    for index = 1, math.min(#failures, 60) do print("FAIL " .. failures[index]) end
    error(("%d failures (%d reveals)"):format(#failures, revealed))
end
print(("ok Nameplates inspector (%s, %d settings revealed)"):format(flavor, revealed))
