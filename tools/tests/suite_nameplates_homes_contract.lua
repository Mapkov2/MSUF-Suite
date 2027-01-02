-- Real-host contract of the Nameplates homes (Menu/EditorHomes.lua, NameplatesHomesData.lua): every setting the
-- settings column shows sits in exactly one home and section on every plate kind and font variant (red when a rule
-- is removed or an unknown setting is named), the parts list has passive captions and one row per home (no filter or pinned
-- row), a home opens whole (no Basics | Full list, only Castbar has header colors), every placed setting is revealed inside the column of its
-- home (a color: its section's :::), the mob colors are swatches, the health tiles write the real settings in one step, name-only plates list the other homes
-- under their line, and the "Show it as" chips change the preview sample.
-- Args: root flavor host [open|nohomes] (the page-open cost only, with or without homes, on a cold start).
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local openOnly, noHomes = arg[4] ~= nil, arg[4] == "nohomes"
local MenuWorld = assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))()
local function InstallLineMethods(world)
    MenuWorld.InstallNativeUnitInputs(world)
    local methods = world.widgets.Methods
    for _, name in ipairs({ "SetStartPoint", "SetEndPoint", "SetThickness" }) do
        if not methods[name] then methods[name] = function(self, ...) self[name .. "Args"] = { ... } end end
    end
end
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, tocMetadata = true, beforeCore = InstallLineMethods })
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

local PAGE, ID = "suite_nameplates", "nameplates"
local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
    return ok
end
local Support = dofile(root .. "/tools/tests/suite_homes_support.lua")
local Registry, Nav, AllSettings, Inspector = P.NameplatesRegistry, P.NameplatesNav, P.NameplatesAllSettings, P.NameplatesInspector
local mod = P.EditorShell.Module(ID)
local spec = mod.spec

if noHomes then spec.homes = nil end
-- The data checks run first: a test change of the data builds the index again, so the page opens on the last one.
------------------------------------------------------------------ data
if not openOnly then
    for _, message in ipairs(Support.Check(P, ID)) do Check(false, message) end
    -- Red when a rule is removed or names an unknown setting.
    local data = spec.homes()
    local shape = data.rules.health.Shape
    data.rules.health.Shape = nil
    Support.Reset(P, ID)
    local missing = Support.Check(P, ID)
    data.rules.health.Shape = shape
    Check(#missing > 0 and table.concat(missing, "\n"):find("SlantedHealth", 1, true) ~= nil,
        "removing the Shape rule of the health bar left the check green")
    data.rules.health.Shape = shape .. " *NoSuchSetting"
    Support.Reset(P, ID)
    local unknown = Support.Check(P, ID)
    data.rules.health.Shape = shape
    Check(table.concat(unknown, "\n"):find("NoSuchSetting", 1, true) ~= nil, "an unknown setting in the rules left the check green")
    Support.Reset(P, ID)
    -- A part's own switch that a tile writes is placed in the tile's section: no switch row, no rule, one place.
    local threshold = Registry.Part("threshold")
    local switchKey = mod.registry.PresenceFor(threshold, "enemy")[1]
    local tiles = data.tiles["health/Color"]
    tiles[#tiles + 1] = { label = "Test tile", set = { [Registry.Setting(switchKey)[1]] = true } }
    Support.Reset(P, ID)
    local tiled = Support.Check(P, ID)
    Check(#tiled == 0, "a tile that writes a part switch: " .. table.concat(tiled, "; "))
    local where = {}
    for _, group in ipairs(mod.homes.Sections(mod.homes.HomeOf(threshold).panel, "enemy", mod.rows.SuiteFont())) do
        for _, spec in ipairs(group.plan) do
            for _, key in ipairs(spec.keys) do
                if key == switchKey then where[#where + 1] = group.id .. ":" .. tostring(spec.editor) end
            end
        end
    end
    Check(table.concat(where, ",") == "Color:homeTiles", "the tiled switch sits in " .. table.concat(where, ","))
    tiles[#tiles] = nil
    -- A checklist item that is its home's list switch has no checkbox in its parent's checklist (nor one in a picker).
    -- (The castbar's only item, castTarget, made the castbar home's switch; the castbar's own switch then a ruled row.)
    local item = Registry.Part("castTarget")
    local function Boxes()
        local boxes = 0
        for _, group in ipairs(mod.homes.Sections(mod.homes.HomeOf(item).panel, "enemy", mod.rows.SuiteFont())) do
            for _, spec in ipairs(group.plan) do
                if spec.checklist == item then boxes = boxes + 1 end
            end
        end
        return boxes
    end
    Check(item.checklistParent and Boxes() == 1, "the castbar's checklist has no checkbox for its target")
    local castHome
    for _, def in ipairs(data.homes) do if def.switch == "cast" then castHome = def end end
    local castSwitch = Registry.Setting(mod.registry.PresenceFor(Registry.Part("cast"), "enemy")[1])[1]
    local section = (castHome.sections[1]:gsub("^[+~]", ""))
    local savedRule = data.rules.cast[section]
    castHome.switch, data.rules.cast[section] = item.key, (savedRule or "") .. " " .. castSwitch
    Support.Reset(P, ID)
    local carried = Support.Check(P, ID)
    Check(#carried == 0, "a checklist item that is its home's switch: " .. table.concat(carried, "; "))
    Check(Boxes() == 0, "the home's switch item still has a checkbox")
    castHome.switch, data.rules.cast[section] = "cast", savedRule
    Support.Reset(P, ID)
    Check(#Support.Check(P, ID) == 0, "the check did not return to green")
    Support.Reset(P, ID)
end
-- The page's first open (the open-cost number of the report: run once with and once without homes).
local started = os.clock()
assert(M.SelectPage(PAGE))
mw:RunTimers(1000)
local ui = assert(Nav.ui, "the page did not attach its navigation")
local inspector = assert(ui.inspector, "the preview has no inspector")
ui.body:SetSize(1500, 700)
ui:Layout()
inspector:ClearAllPoints()
inspector:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, 0)
inspector:SetSize(Inspector.WIDTH, 760)
inspector.allHolder:SetSize(Inspector.WIDTH - 2, 636)
inspector.allHolder.clip:SetSize(Inspector.WIDTH - 2, 636)
inspector.clip:SetSize(Inspector.WIDTH - 2, 636)
inspector:Show()
Inspector.Refresh(ui, true)
local openCost = os.clock() - started
if openOnly then
    print(("ok Nameplates page open %s homes (%s): %.3f s"):format(noHomes and "without" or "with", flavor, openCost))
    return
end

------------------------------------------------------------------ list
local homes = mod.homes
local panel = ui.elementPanel
local model = panel.model
Check(not model.OPTIONS.filter and not model.OPTIONS.global and not model.OPTIONS.fold, "the homes list keeps a filter, pin or fold")
local function Shown(scope)
    Nav.SelectPart("plate", { kind = scope })
    P.ElementList.BuildRest(panel)
    P.ElementList.Layout(panel)
    local list = {}
    for _, row in ipairs(panel.order) do list[#list + 1] = row end
    return list
end
local ENEMY = { "Whole nameplate", "Border and shadow", "Health bar", "Power bar", "Class resource", "Castbar", "Name",
    "Health text", "Power text", "Mythic+ enemy forces", "Quest objective progress", "Debuffs", "Buffs", "Threat",
    "Target arrows", "Focus marker", "Mouseover", "Target and focus", "Icons and texts" }
local function CheckCaptions(list)
    local seen, bottom = {}, 0
    for _, row in ipairs(list) do
        local id = row.def.group
        if not seen[id] then
            local header = panel.headers[id]
            Check(header:IsShown() and not header.fold and header.listY and header.listY >= bottom, "missing or overlapping caption " .. id)
            bottom = (header.listY or 0) + header:GetHeight()
            seen[id] = true
        end
        Check(row.listY >= bottom, "caption or row overlaps " .. row.label)
        bottom = row.listY + row:GetHeight()
    end
    for id, header in pairs(panel.headers) do
        Check((header:IsShown() == true) == (seen[id] == true), "stale list caption " .. id)
    end
end
local function ByHome(list, key)
    for _, row in ipairs(list) do if row.def.home.key == key then return row end end
    error("missing list row: " .. key)
end
-- Undo skips hidden overlay controls. A local search must show the restored state on the same row.
do
    Shown("enemy")
    mw:RunTimers(1000)
    assert(M.SyncExternalHistoryState())
    local key, find, overlay = "enemyClickboxEnabled", panel.find, P.NameplatesOverlay
    find.box:SetText("Customize the nameplate click area")
    MenuWorld.FireScript(find.box, "OnTextChanged", true)
    mw:RunTimers(1000)
    local function Click(button)
        assert(button:IsVisible() and button:IsEnabled())
        button:Click("LeftButton")
        mw:RunTimers(1000)
    end
    local function Hit()
        for _, button in ipairs(find.order) do
            if type(button.target) == "table" and button.target.key == key then return button end
        end
        error("missing local search result for " .. key)
    end
    Click(Hit())
    local row = assert(overlay.Current().rowByKey[key])
    local box = row.widgets[1]
    local function State(expected)
        assert(overlay.Current().rowByKey[key] == row and row.frame:IsVisible() and box:IsVisible())
        assert(P.Get(ID, key) == expected and (not not box:GetChecked()) == expected
            and (not not row.dot:IsShown()) == expected and (not not row.reset:IsShown()) == expected,
            "stale click area checkbox or change marker")
    end
    local function EditBackUndo()
        State(false)
        box:SetChecked(true)
        Click(box)
        State(true)
        Click(overlay.frame.back)
        assert(not overlay.IsOpen() and M.Undo())
        mw:RunTimers(1000)
        assert(not overlay.IsOpen() and P.Get(ID, key) == false)
    end
    local function Reopen(button, route)
        local refresh, calls = mod.rows.Refresh, 0
        mod.rows.Refresh = function(r)
            if r == row then calls = calls + 1 end
            return refresh(r)
        end
        assert(button:IsVisible() and button:IsEnabled())
        button:Click("LeftButton")
        State(false)
        mw:RunTimers(1000)
        mod.rows.Refresh = refresh
        State(false)
        assert(calls == 1, route .. " refreshed the click area row " .. calls .. " times")
    end
    EditBackUndo()
    Reopen(Hit(), "local search")
    EditBackUndo()
    Reopen(assert(AllSettings.Current(ui).rowByKey[key].overlayButton), "inspector")
    Click(overlay.frame.back)
    MenuWorld.FireScript(find.box, "OnEscapePressed")
    MenuWorld.FireScript(find.box, "OnTextChanged", false)
end
local rows = Shown("enemy")
CheckCaptions(rows)
for i, title in pairs({ [1] = "Frame", [3] = "Bars", [7] = "Text", [12] = "Auras", [14] = "Indicators" }) do
    local header = panel.headers[rows[i].def.group]
    Check(header.title:GetText() == title and header.count:GetText() == "", "wrong caption for " .. title)
end
for home, key in pairs({ threat = "enemyHighlightAggro", frame = "enemyOutlineMode",
    forces = "enemyExtraTextForces", questProgress = "enemyExtraTextQuest" }) do
    local row = ByHome(rows, home)
    Check(row.switch and row.switch:IsShown() and model.Presence(ui, row.def) == key, row.label .. " needs its own switch")
end
-- The symbols (EditorHomesList, MSUF 8.0's PartSymbols): every row the one of its own home, its name after it, muted while
-- the row is off. A search result reuses a row with its own symbol and names the part after it; the pooled result rows
-- carry none. MSUF 7.0 has no PartSymbols: the same rows without a symbol, their names in place.
do
    local symbols, ofHome = M.PartSymbols, spec.homes().symbols
    for _, row in ipairs(rows) do
        local key, shown = symbols and ofHome[row.def.home.key], row.symbol and row.symbol._msuf2Symbol
        Check(not symbols or key, row.label .. " has no symbol")
        -- A home named like one of MSUF's parts (Health bar, Debuffs, Buffs...) shows that part's symbol.
        Check(not (symbols and symbols.byKey[row.def.home.label]) or key == row.def.home.label, row.label .. " shows " .. tostring(key))
        Check(shown == key and row.labelLeft == P.ElementList.ROW_LEFT + (key and 30 or 0),
            ("%s shows symbol %s, its name at %d"):format(row.label, tostring(shown), row.labelLeft))
    end
    -- Switched twice: off and on in either order, the part's state as it was.
    local power = ByHome(rows, "power")
    for _ = 1, 2 do
        Check(P.ElementList.TogglePresence(panel, power.def), "the Power bar switch did not toggle")
        P.ElementList.Layout(panel)
        local on = model.On(ui, power.def) == true
        Check(not symbols or power.symbol and power.symbol:GetAlpha() == (on and 1 or 0.45), "the Power bar symbol is not muted with its row")
    end
    local find, health = panel.find, ByHome(rows, "health")
    find.box:SetText("Health bar")
    find.box:GetScript("OnTextChanged")(find.box, true)
    for _, header in pairs(panel.headers) do Check(not header:IsShown(), "list caption shown in search") end
    Check(health.heading and health.heading:IsShown() and select(4, health.heading:GetPoint(1)) == health.labelLeft
        and (health.symbol and health.symbol._msuf2Symbol) == (symbols and "Health bar"), "the Health bar result lost its symbol")
    for _, row in ipairs(find.pool.part) do Check(row.symbol == nil, "a pooled result row carries a symbol") end
    find.box:GetScript("OnEscapePressed")(find.box)
    find.box:GetScript("OnTextChanged")(find.box, false)
end
do
    local groups = AllSettings.Current(ui).groups
    for _, id in ipairs({ "Size", "Look" }) do
        local group, other = groups[id], groups[id == "Size" and "Look" or "Size"]
        assert(group.style == "fold" and group.open, id .. " should start expanded and fold on request")
        group.header:Click("LeftButton")
        Check(not group.open and other.open, id .. " did not collapse independently")
        Nav.SelectPart("health", { kind = "enemy" })
        Nav.SelectPart("plate", { kind = "enemy" })
        Check(not group.open and other.open, id .. " forgot the user's choice")
        group.header:Click("LeftButton")
        Check(group.open and other.open, id .. " failed to reopen")
    end
end
for _, code in ipairs({ "BL", "C6", "C9" }) do
    Check(#Registry.Hint(code) <= 52, "long hint " .. code)
end
Check(#Registry.AppliesTo("enemyBarsOverride", "enemy") <= 52, "long bar scope")
model.Inspect(ui, ByHome(rows, "health").def, true)
do
    local texture = AllSettings.Current(ui).groups.Texture
    assert(texture.style == "fold" and not texture.open, "health texture should start folded")
    texture.header:Click("LeftButton")
    Check(texture.open and AllSettings.Current(ui).rowByKey.enemyNativeHealthBackgroundTexture, "missing background texture")
    texture.header:Click("LeftButton")
    Check(not texture.open and Nav.Reveal("enemyNativeFocusHealthFillTexture", { kind = "enemy", quiet = true })
        and texture.open, "focus texture search did not expand Texture")
    model.Inspect(ui, ByHome(rows, "health").def, true)
end
if ui.selection then
    Check(ui.sizeBar.resetSize and ui.sizeBar.resetSize:IsShown() and #ui.sizeBar.visibleFields == 2,
        "Health bar needs Width, Height and Reset size")
    for _, axis in ipairs({ "X", "Y" }) do
        local field = ui.selection["axis" .. axis]
        Check(field:IsShown() and Nav.Reveal("enemyHealthOffset" .. axis) and ui.previewFocusFrame == field
            and field:IsShown(), "Health bar selection or search hides " .. axis)
    end
end
do
    local config, part = P.S.Config(ID), Registry.Part("ExtraTextQuest")
    local saved = { friendlyNPCs = config.friendlyNPCs, friendlyNamesOnly = config.friendlyNamesOnly }
    P.SetMany(ID, { friendlyNPCs = 2, friendlyNamesOnly = 4 })
    for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        Nav.SelectPart("plate", { kind = scope })
        assert(P.NameplatesSettingRows.SetPresence(part, scope, true))
        mw:RunTimers(1000)
        Nav.SelectPart(part.key, { view = true })
        local handle = ui.kit.entries[scope .. "." .. part.key]
        Check(handle and handle.region:IsVisible(), scope .. " missing quest text")
        local key = scope .. "ExtraTextQuestFormat"
        Check(Nav.Reveal(key, { kind = scope, quiet = true }), "unreachable " .. key)
        local original = config[key]
        P.SetMany(ID, { [key] = 2 })
        mw:RunTimers(1000)
        Check(ui.samplesByPrefix[ui.sampleKind].extraText[3].label:GetText() == "6", "remaining preview " .. scope)
        P.SetMany(ID, { [key] = original })
        assert(P.NameplatesSettingRows.SetPresence(part, scope, false))
        mw:RunTimers(1000)
        Check(not ui.statusSample and handle and not handle.region:IsVisible(), scope .. " kept disabled quest text")
    end
    P.SetMany(ID, saved)
    Nav.SelectPart("health", { kind = "enemy" })
    local old, active = config.enemyExtraTextForcesFormat, config.enemyExtraTextForces
    Check(Nav.Reveal("enemyExtraTextForcesFormat", { kind = "enemy", quiet = true }), "M+ format is unreachable")
    for mode, text in ipairs({ "+1.25%", "+5", "+5 (1.25%)" }) do
        P.SetMany(ID, { enemyExtraTextForces = true, enemyExtraTextForcesFormat = mode })
        mw:RunTimers(1000)
        Check(ui.samplesByPrefix.enemy.extraText[10].label:GetText() == text, "forces preview " .. mode)
    end
    P.SetMany(ID, { enemyExtraTextForces = active, enemyExtraTextForcesFormat = old })
    Nav.SelectPart("health", { kind = "enemy" })
end
local function AuraHeading(part, scope)
    Nav.SelectPart(part, { kind = scope, tab = "all" })
    ui:Paint()
    local current = AllSettings.Current(ui)
    local group = current.groups["show:" .. part]
    return group and group.header.homeSwitch
end
do
    local config = P.S.Config(ID)
    local saved = { auraEnemyCustom1Type = config.auraEnemyCustom1Type, auraEnemyCustom1Visible = config.auraEnemyCustom1Visible }
    P.SetMany(ID, { auraEnemyCustom1Type = 2, auraEnemyCustom1Visible = false })
    local toggle = AuraHeading("CustomOne", "enemy")
    assert(toggle and not toggle.on, "disabled Custom 1 needs its own switch under the tabs")
    local current = AllSettings.Current(ui)
    local spells = current.order[3]
    assert(current.part.home.key == "auras" and spells.registry.id == "Spells" and spells.open
        and not (spells.offCover and spells.offCover:IsShown()), "Custom debuff spell selection is buried or blocked")
    local typeKey = "auraEnemyCustom1Type"
    assert(P.RuleEnabled(ID, mod.rows.Proxy(mod.rows.Rule(typeKey))), "inactive Custom 1 cannot be prepared as a buff")
    local row = spells.shown[1]
    assert(row.overlayButton and row.spec.part.key == "CustomOne", "Custom debuff lost the list editor")
    row.overlayButton:GetScript("OnClick")(row.overlayButton, "LeftButton")
    local content = assert(mod.overlay.Current())
    assert(content.part.key == "CustomOne" and content.kind == "enemy", "wrong spell list")
    local plate = content.special
    local listKey = "auraEnemyCustom1Spells" .. Suite.NameplateAuraDisplay.Client
    local oldList = P.Get(ID, listKey)
    plate.spellInput:SetText("589")
    plate.spellAdd:GetScript("OnClick")(plate.spellAdd, "LeftButton")
    assert(P.Get(ID, listKey) == "589" and not config.auraEnemyCustom1Visible, "Add failed on an inactive row")
    mod.overlay.Refresh()
    local remove = assert(plate.spellRows[1]).remove
    remove:GetScript("OnClick")(remove, "LeftButton")
    assert(P.Get(ID, listKey) == oldList, "Remove did not restore the list")
    mod.overlay.Close()
    for _, query in ipairs({ "custom debuff spell", "spell id", "zauber id", "spell list" }) do
        local hit
        for _, result in ipairs(P.NameplatesSearch.Query(query, "enemy", 10).settings) do
            if result.key == listKey then hit = result end
        end
        assert(hit and P.NameplatesSearch.Open(hit) and mod.overlay.Current().part.key == "CustomOne", query .. " missed Custom 1")
        mod.overlay.Close()
    end
    for _, kind in ipairs({ 1, 2 }) do
        P.SetMany(ID, { auraEnemyCustom1Type = kind })
        ui:Paint()
        local key = kind == 1 and "buffs" or "auras"
        local shown = AllSettings.Current(ui)
        assert(shown.part.home.key == key and shown.focus.key == "CustomOne", "type change did not follow Custom 1 to " .. key)
        local found = 0
        for _, tile in ipairs(shown.groups.picker.shown[1].widgets) do
            assert(not tile.tick and tile.part.key ~= "auraStacks" and tile.part.key ~= "auraCountdown", "unexpected switch or text tab")
            if tile.part.key == "CustomOne" then found = found + 1 end
        end
        assert(found == 1 and not config.auraEnemyCustom1Visible, "custom tab missing, duplicated or changed visibility")
    end
    -- Old favorites use the stored ID even after the visible list label changes.
    for _, scope in ipairs(Suite.NameplateAuraDisplay.Scopes) do
        for _, container in ipairs(Suite.NameplateAuraDisplay.Containers) do
            local field = Suite.NameplateAuraDisplay.ListKey(scope, container)
            local target = { settingKey = "msufsuite.nameplates." .. field,
                sectionId = PAGE .. "_" .. container.element .. "_content" }
            local host = P.NameplatesSearchHost
            local _, link = host.ResolveTarget(PAGE, target)
            assert(host.ResolveSection((link or target).sectionId), field .. " missing from saved targets")
            local open = mod.overlay.Current()
            assert(open and open.kind == scope.key and open.part.key == container.element and open.special.spellInput,
                field .. " opened the wrong plate or list")
            mod.overlay.Close()
        end
    end
    local old = config.personalAuras
    for _, key in ipairs({ "buffs", "auras" }) do
        AuraHeading(key, "enemy")
        local group = AllSettings.Current(ui).groups["Personal auras"]
        assert(group and group.frame:IsShown(), key .. " lacks the shared Blizzard filter")
        local choice = group.shown[1]
        assert(#choice.widgets == 3 and choice.hint, "native filter misses the shared-scope notice or choices")
        for _, mode in ipairs({ 3, 2, 1 }) do
            local tile = choice.widgets[mode]
            tile:GetScript("OnClick")(tile, "LeftButton")
            assert(config.personalAuras == mode, "native aura filter did not write the selected mode")
        end
    end
    saved.personalAuras = old
    P.SetMany(ID, saved)
end
local castRow = ByHome(rows, "cast")
Check(castRow.switch:IsShown(), "Castbar lacks its visibility switch")
P.ElementList.Place(castRow, castRow:GetParent(), castRow.listY, 152)
Check(castRow.sub:GetText() == "All plates", "Castbar switch does not disclose its shared scope")
do
    local read, vars = env.C_CVar.GetCVar, Suite.NameplateStyle.AuraCVar
    env.C_CVar.GetCVar = function(key)
        if key == vars.enemyNpc then return "1G" end
        if key == vars.enemyPlayer then return "1@" end
        return read(key)
    end
    local config = P.S.Config(ID)
    local saved = {}
    for _, group in ipairs({ "enemyNpc", "enemyPlayer" }) do
        for _, suffix in ipairs({ "AuraMode", "Buffs", "Debuffs", "Control" }) do
            saved[group .. suffix] = config[group .. suffix]
        end
    end
    local function Shows(group, kind) return Suite.NameplateAuraDisplay.NativeShown(config, group, kind) end
    do
        local switches = Suite.ProfileWorkbenchBridge.partSwitches
        local native = env.C_CVar.GetCVar
        env.C_CVar.GetCVar = function(key)
            if key == vars.enemyPlayer or key == vars.friendlyPlayer then return "1B" end
            return native(key)
        end
        for _, scope in ipairs({ "enemy", "friendly" }) do
            local part = Registry.Part("auras")
            local before = Suite.CopyValue(config)
            Check(P.NameplatesSettingRows.SetPresence(part, scope, false), scope .. " could not hide Debuffs")
            ui:Paint()
            Check(not select(2, P.NameplatesSettingRows.Presence(part, scope)), scope .. " still shows Debuffs")
            local group = scope == "enemy" and "enemyPlayer" or "friendlyPlayer"
            Check(not Suite.NameplateAuraDisplay.NativeShown(config, group, "Buffs")
                and not Suite.NameplateAuraDisplay.NativeShown(config, group, "Control"),
                scope .. " Debuffs changed inherited sibling visibility")
            local active = switches[Suite.DB]
            switches[Suite.DB] = nil
            Check(not Shows(group, "Buffs") and not Shows(group, "Control") and not Shows(group, "Debuffs"),
                scope .. " Debuffs changed sibling visibility after reload")
            switches[Suite.DB] = active
            Check(P.NameplatesSettingRows.SetPresence(part, scope, true), scope .. " could not restore Debuffs")
            for key, value in pairs(before) do
                Check(config[key] == value, scope .. " Debuffs changed " .. key)
            end
        end
        local before = Suite.CopyValue(config)
        local function Toggle(kind, on)
            return P.SetNameplateAuraFlags({ "friendlyPlayer" .. kind }, on)
        end
        Check(Toggle("Debuffs", false) and Toggle("Buffs", true) and Toggle("Buffs", false)
            and not Shows("friendlyPlayer", "Buffs") and not Shows("friendlyPlayer", "Debuffs")
            and Toggle("Debuffs", true), "overlapping switches lost native flags")
        Check(P.SetNameplateAuraFlags({ "friendlyPlayerBuffs", "friendlyPlayerControl" }, true)
            and Shows("friendlyPlayer", "Buffs") and Shows("friendlyPlayer", "Control")
            and Toggle("Buffs", false) and not Shows("friendlyPlayer", "Buffs") and Shows("friendlyPlayer", "Control")
            and Toggle("Control", false), "one batch lost an aura switch")
        for key, value in pairs(before) do Check(config[key] == value, "last switch changed " .. key) end
        env.C_CVar.GetCVar = native
    end
    for _, mode in ipairs({ 1, 2 }) do
        P.SetMany(ID, { enemyNpcAuraMode = 1, enemyPlayerAuraMode = mode, enemyPlayerDebuffs = false })
        local tick = AuraHeading("auras", "enemy")
        if Check(tick and tick.enabled and tick.on and not ByHome(rows, "auras").switch:IsShown(), "Debuffs picker missed inherited NPC flags, mode " .. mode) then
            tick:GetScript("OnClick")(tick, "LeftButton")
            Check(config.enemyNpcAuraMode == 2 and config.enemyPlayerAuraMode == 2 and Shows("enemyNpc", "Buffs")
                and Shows("enemyNpc", "Control") and not config.enemyNpcDebuffs and not config.enemyPlayerDebuffs,
                "Debuffs picker missed a group or overwrote inherited siblings")
        end
        P.SetMany(ID, { enemyNpcAuraMode = 1, enemyPlayerAuraMode = mode, enemyPlayerControl = true })
        local control = AuraHeading("controlAura", "enemy")
        if Check(control and control.enabled and control.on, "Control effects missed inherited flags, mode " .. mode) then
            control:GetScript("OnClick")(control, "LeftButton")
            Check(config.enemyNpcAuraMode == 2 and config.enemyPlayerAuraMode == 2 and Shows("enemyNpc", "Buffs")
                and Shows("enemyNpc", "Debuffs") and not config.enemyNpcControl and not config.enemyPlayerControl,
                "Control effects missed a group or overwrote inherited siblings, mode " .. mode)
        end
    end
    saved.enemyLook, saved.neutralLook = config.enemyLook, config.neutralLook
    saved.friendlyLook, saved.friendlyNpcLook = config.friendlyLook, config.friendlyNpcLook
    saved.enemyCastEnabled, saved.enemyCastDisplay = config.enemyCastEnabled, config.enemyCastDisplay
    local rules = P.catalog[ID].rules
    P.SetMany(ID, { enemyLook = 2, neutralLook = 2, friendlyLook = 4, friendlyNpcLook = 2, enemyCastEnabled = 2, enemyCastDisplay = 2 })
    Check(P.RuleEnabled(ID, rules.enemyCastEnabled) and P.RuleEnabled(ID, rules.enemyCastSpellIcon),
        "Enemy look locked shared Friendly castbar controls")
    Check(not P.RuleEnabled(ID, rules.enemyTextMode), "Friendly look unlocked hostile health text")
    P.Set(ID, "friendlyLook", 2)
    Check(not P.RuleEnabled(ID, rules.enemyCastEnabled), "all Blizzard looks unlocked castbars")
    P.Set(ID, "friendlyNpcLook", 4)
    Check(P.RuleEnabled(ID, rules.enemyCastEnabled), "Friendly NPC look did not unlock castbars")
    P.Set(ID, "neutralLook", 4)
    Check(P.RuleEnabled(ID, rules.enemyTextMode) and not P.RuleEnabled(ID, rules.enemyCastHeight),
        "Neutral look should unlock hostile health text and leave Enemy cast height locked")
    P.SetMany(ID, { enemyLook = 2, neutralLook = 4, enemyNpcAuraMode = 1 })
    local neutral = AuraHeading("auras", "neutral")
    Check(neutral and neutral.enabled, "Enemy look locked Neutral's shared NPC debuffs")
    P.Set(ID, "neutralLook", 2)
    Check(not AuraHeading("auras", "neutral").enabled, "NPC debuffs unlocked with both looks unstyled")
    -- Settings of every plate type (CVars.lua): open on each tab while a plate type they act on is styled.
    local everyPlate = { "auraScaleMode", "auraDebuffPadding", "softTargetEnemy", "softTargetFriend", "softTargetInteract", "softTargetIconGate" }
    local hostilePlates = { "threatSignalMode" }
    local workspace = P.NameplatesWorkspace
    local tab = workspace.Kind()
    for _, case in ipairs({ { "enemyLook", "friendly", true, true }, { "enemyLook", "neutral", true, true },
        { "neutralLook", "enemy", true, true }, { "friendlyLook", "enemy", true, false }, { "friendlyNpcLook", "friendly", true, false },
        { "friendlyLook", "friendly", true, false }, { nil, "enemy", false, false } }) do
        local styled, kind, every, hostile = case[1], case[2], case[3], case[4]
        local looks = { enemyLook = 2, neutralLook = 2, friendlyLook = 2, friendlyNpcLook = 2 }
        if styled then looks[styled] = 4 end
        P.SetMany(ID, looks)
        workspace.Select(workspace.ui, kind)
        for keys, expected in pairs({ [everyPlate] = every, [hostilePlates] = hostile }) do
            for _, key in ipairs(keys) do
                Check((P.RuleEnabled(ID, rules[key]) and true or false) == expected,
                    ("%s is %s on the %s tab with %s styled"):format(key, expected and "locked" or "open", kind, tostring(styled)))
            end
        end
    end
    local threat = config.threatSignalMode
    P.SetMany(ID, { enemyLook = 4, threatSignalMode = 2 })
    workspace.Select(workspace.ui, "neutral")
    Check(P.RuleEnabled(ID, rules.threatFlash) and P.RuleEnabled(ID, rules.threatHighlight), "Neutral's Blizzard look locked the aggro flash")
    P.SetMany(ID, { enemyLook = 2, neutralLook = 2, threatSignalMode = threat })
    workspace.Select(workspace.ui, tab)
    -- A mixed profile can have no switch history after a reload.
    local switches = Suite.ProfileWorkbenchBridge.partSwitches
    local previous = switches[Suite.DB]
    local function ClickAura(part, scope)
        local tick = AuraHeading(part, scope)
        assert(tick:IsShown() and tick.enabled ~= false, scope .. " " .. part .. " switch unavailable")
        tick:GetScript("OnClick")(tick, "LeftButton")
    end
    for part, kind in pairs({ auras = "Debuffs", buffs = "Buffs", controlAura = "Control" }) do
        local npc, player = "enemyNpc" .. kind, "enemyPlayer" .. kind
        P.SetMany(ID, { enemyLook = 4, neutralLook = 4, enemyNpcAuraMode = 2, enemyPlayerAuraMode = 2,
            [npc] = false, [player] = true })
        switches[Suite.DB] = nil
        ClickAura(part, "enemy")
        ClickAura(part, "enemy")
        Check(not config[npc] and config[player], kind .. " lost the mixed group on restore")
        ClickAura(part, "enemy")
        local steps = #M.historyUndo
        ClickAura(part, "neutral")
        Check(config[npc] and Shows("enemyNpc", kind) and not config[player] and #M.historyUndo == steps + 1,
            kind .. " ignored the first Neutral click after Enemy off")
    end
    switches[Suite.DB] = previous
    env.C_CVar.GetCVar = read
    P.SetMany(ID, saved)
    Nav.SelectPart("auras", { kind = "enemy", tab = "all" })
    ui:Paint()
end
for _, home in ipairs({ "auras", "buffs" }) do
    local row = ByHome(rows, home)
    if home == "buffs" then
        local saved = P.Get(ID, "auraEnemyCustom1Type")
        P.Set(ID, "auraEnemyCustom1Type", 1)
        ui:Paint()
        Check(not row.switch:IsShown(), "multiple Buff tabs offer a misleading master switch")
        P.Set(ID, "auraEnemyCustom1Type", saved)
        ui:Paint()
        Check(row.switch:IsShown() and row.def.base.key == "buffs", "single Buff display lacks its switch")
    else
        Check(not row.switch:IsShown(), row.label .. " offers a misleading master switch")
    end
    local kind = home == "auras" and "Debuffs" or "Buffs"
    local tick = AuraHeading(home, "enemy")
    local on = tick.on
    tick:GetScript("OnClick")(tick, "LeftButton")
    for _, group in ipairs({ "enemyNpc", "enemyPlayer" }) do
        Check(P.Get("nameplates", group .. "AuraMode") == 2 and P.Get("nameplates", group .. kind) == not on,
            row.label .. " missed " .. group)
    end
    tick:GetScript("OnClick")(tick, "LeftButton")
    Check(tick.on == on, row.label .. " could not switch back")
end
Check(ByHome(rows, "health").def.sub == "Mob colors, absorbs, shape" and ByHome(rows, "name").def.sub == "Level, guild, NPC title"
    and Shown("friendly")[2].def.sub == "Color, font, realm", "Friendly needs its own name subtitle")
rows = Shown("enemy")
do
    local row = rows[#rows]
    local content = row:GetParent()
    if P.T.editorType then
        for _, width in ipairs({ 152, 440 }) do
            P.ElementList.Place(row, content, row.listY, width)
            Check(not row.sub and row.detail == P.Tr(row.def.sub), "row help lost the full description")
            Check(row.text:GetWidth() + row.labelInset <= width and row:GetHeight() >= math.max(33, row.text:GetHeight() + 6),
                "home title exceeds its row")
        end
    else
    P.ElementList.Place(row, content, row.listY, 152)
    Check(row.sub:GetText():sub(-3) == "..." and row.sub:GetUnboundedStringWidth() <= row.sub:GetWidth(),
        "narrow subtitle has no fitting ellipsis")
    -- The count shares the title line, so the subtitle below it may use the whole row.
    local _, _, _, _, countY = row.status:GetPoint()
    Check(countY == -3 and row.sub:GetWidth() + row.labelInset <= 152, "the count covers the subtitle")
    P.ElementList.Place(row, content, row.listY, 440)
    Check(row.sub:GetText() == P.Tr(row.def.sub), "widening the row did not restore its subtitle")
    end
    P.ElementList.Layout(panel)
end
local names = {}
for _, row in ipairs(rows) do names[#names + 1] = row.label end
Check(table.concat(names, "|") == table.concat(ENEMY, "|"), "enemy homes: " .. table.concat(names, "|"))
Check(not (panel.headers.homes and panel.headers.homes:IsShown()), "the homes list shows a group heading")
for _, row in ipairs(rows) do
    local home = row.def.home
    Check((home.sub == nil) == (row.sub == nil and row.detail == nil), "sub-line missing on " .. row.label)
    if home.def.auraTabs then
        if row.switch:IsShown() then
            Check(row.status:GetText() == "" and row.def.base.key == home.key, "single display overlaps its summary")
        else
            Check(row.status:GetText():match("^%d+/%d+$") or row.status:GetText() == "Off" or row.status:GetText() == "On", "wrong aura summary")
        end
    elseif home.switch == nil and home.def.listSwitch == nil then
        Check((row.status:GetText() or ""):find("on$") ~= nil, "no count on " .. row.label .. ": " .. tostring(row.status:GetText()))
    end
end

------------------------------------------------------------------ homes open whole
local function Current() return AllSettings.Current(ui) end
for _, scope in ipairs(Registry.KINDS) do
    local shownRows = Shown(scope)
    CheckCaptions(shownRows)
    for _, row in ipairs(shownRows) do
        local home = row.def.home
        model.Inspect(ui, row.def, true)
        local shown = Current()
        Check(shown and shown.part.home == home, ("%s: the list row %s does not open its home"):format(scope, home.key))
        Check(not inspector.basicsTab:IsShown() and not inspector.allTab:IsShown(), scope .. " " .. home.key .. ": Basics tabs show")
        Check((inspector.chips.colors:IsShown() == true) == (home.key == "cast"),
            scope .. " " .. home.key .. ": only Castbar should show the header color picker")
        local title = scope == "friendly" and home.key == "name" and "Friendly players" or home.label
        Check(inspector.crumbLabel == title, ("%s %s: the column is titled %s"):format(scope, home.key, tostring(inspector.crumbLabel)))
    end
end

-- The resource bar, its text and the separate current/maximum indicator keep their own switches.
for _, scope in ipairs({ "enemy", "neutral" }) do
    local list = Shown(scope)
    local power, text = ByHome(list, "power"), ByHome(list, "powerText")
    local barKey, textKey, extraKey = scope .. "PowerEnabled", scope .. "PowerTextVisible", scope .. "ExtraTextResource"
    local saved = { [barKey] = P.Get(ID, barKey), [textKey] = P.Get(ID, textKey) }
    local extra = P.Get(ID, extraKey)
    Check(list[4] == power and list[9] == text and power.switch:IsShown() and text.switch:IsShown()
        and model.Presence(ui, power.def) == barKey and model.Presence(ui, text.def) == textKey, scope .. " bar/text controls")
    P.Set(ID, barKey, true)
    Check(model.SetPresence(ui, text.def, not saved[textKey]) and P.Get(ID, textKey) ~= saved[textKey]
        and P.Get(ID, barKey) and P.Get(ID, extraKey) == extra, scope .. " text switch changed another setting")
    P.Set(ID, textKey, false)
    Nav.SelectPart("name", { kind = scope })
    model.Inspect(ui, text.def, true)
    local indicator = Current().groups["Current and maximum text"]
    assert(Current().part.home.key == "powerText" and not inspector.offCover:IsShown()
        and indicator.header.homeSwitch:IsShown() and not (indicator.offCover and indicator.offCover:IsShown()),
        scope .. " disabling power text covered the independent resource indicator")
    P.Set(ID, textKey, true)
    ui:Paint()
    model.Inspect(ui, text.def, true)
    Check(Current().part.home.key == "powerText" and Current().rowByKey[scope .. "PowerTextMode"]
        and not Current().rowByKey[textKey], scope .. " text editor lost its format or duplicated its switch")
    local picked = P.NameplatesElements.ForHandle({ _key = "enemy.PowerText" })
    Check(picked and picked.key == "powerText" and homes.HomeOf(Registry.Part(picked.key)) == text.def.home, "wrong power text pick")
    Check(Nav.Reveal(scope .. "PowerTextAnchor", { kind = scope }) and Current().part.home == text.def.home,
        scope .. " power text search went to the bar")
    Check(Nav.Reveal(extraKey, { kind = scope }) and Current().groups["Current and maximum text"].open,
        scope .. " extra text is unreachable")
    Check(model.SetPresence(ui, power.def, false) and model.Locked(ui, text.def) and P.Get(ID, textKey),
        scope .. " hiding the bar lost the saved text preference")
    P.SetMany(ID, saved)
end
-- Class resource is its own row right under the Power bar (owner 2026-12-19): its switch writes the plate type's own
-- key, its column shows that switch on its section's heading, the pips in the preview open it, Target and focus no
-- longer holds it.
for _, scope in ipairs({ "enemy", "neutral" }) do
    local list = Shown(scope)
    local row, key = ByHome(list, "classResource"), scope .. "TargetClassResource"
    local saved = P.Get(ID, key) == true
    Check(list[4].def.home.key == "power" and list[5] == row and row.switch:IsShown() and model.Presence(ui, row.def) == key,
        scope .. " class resource is not its own switch row under the Power bar")
    Check(model.SetPresence(ui, row.def, not saved) and P.Get(ID, key) == not saved, scope .. " class resource switch did not write")
    model.Inspect(ui, row.def, true)
    local section = Current().groups["Class resource"]
    Check(Current().part.home.key == "classResource" and section and section.open and section.header.homeSwitch:IsShown()
        and section.header.homeKey == key, scope .. " the class resource column lost its switch")
    P.Set(ID, key, saved)
    local picked = P.NameplatesElements.ForHandle({ _key = "enemy.classResource" })
    Check(picked and homes.HomeOf(Registry.Part(picked.key)) == row.def.home, scope .. " the pips do not open Class resource")
end
for _, scope in ipairs(Registry.KINDS) do
    Check(ByHome(Shown(scope), "classResource"), scope .. " has no Class resource row")
    for _, part in ipairs(homes.PartsOn(homes.Index().byKey.targetFocus, scope)) do
        Check(part.key ~= "classResource", scope .. " Target and focus still holds the class resource")
    end
end
-- Search the actual list. An exact label opens its own editor, without changing scope.
do
    local find = panel.find
    local function Open(label, part, home, scope)
        find.box:SetText(label)
        find.box:GetScript("OnTextChanged")(find.box, true)
        local first = find.first and find.first.target
        local hit = first and (first.hit or first)
        assert(hit and hit.kind == scope and hit.partKey == part and not hit.key, scope .. " wrong first match for " .. label)
        find.box:GetScript("OnEnterPressed")(find.box)
        Check(Current().part.home.key == home, scope .. " wrong editor for " .. label)
        find.box:GetScript("OnEscapePressed")(find.box)
        find.box:GetScript("OnTextChanged")(find.box, false)
    end
    for _, scope in ipairs(Registry.KINDS) do
        Shown(scope)
        if scope == "enemy" or scope == "neutral" then
            Open("Power bar", "enemyPower", "power", scope)
            Open("Power text", "powerText", "powerText", scope)
            Open("Class resource", "classResource", "classResource", scope)
            Open("Combo points", "classResource", "classResource", scope)
            Open("Holy power", "classResource", "classResource", scope)
        else
            Open("Power text", "ExtraTextResource", "powerText", scope)
        end
    end
end
-- Exercise the user's controls, including the two visibility sliders in the overlay.
do
    assert(P.SetMany(ID, { enemyLook = 3, enemyContextEnabled = true, enemyFadeOutOfCombat = false,
        enemyNpcOpacity = 100, enemyPlayerOpacity = 100, enemyPowerEnabled = true }))
    local sample = ui.samplesByPrefix.enemy
    local function Edit(key, value)
        assert(Nav.Reveal(key, { kind = "enemy", quiet = true }))
        local overlay = P.NameplatesOverlay
        local row = Current().rowByKey[key]
        if row.overlayButton and not overlay.IsOpen() then row.overlayButton:Click("LeftButton") end
        local slider = (overlay.IsOpen() and overlay.Current().rowByKey[key] or row).widgets[1]
        assert(slider:IsEnabled(), key)
        slider:SetValue(value)
        MenuWorld.FireScript(slider, "OnValueChanged", value, true)
        mw:RunTimers(1000)
        assert(P.Get(ID, key) == value, key .. " did not save")
    end
    Edit("enemyFadeHealth", 35)
    Edit("enemyFadeHealthBackground", 15)
    Edit("enemyFadePower", 25)
    Edit("enemyFadePowerBackground", 45)
    assert(sample.progress:GetAlpha() == .35 and sample.nativeBorder:GetAlpha() == .15)
    assert(sample.enemyPower:GetStatusBarTexture():GetAlpha() == .25 and sample.enemyPower.enemyPowerBackground:GetAlpha() == .45)
    Edit("enemyPlayerOpacity", 40)
    assert(ui.enemyPlayer and sample.cell:GetAlpha() == .4, "player opacity edited the NPC sample")
    P.NameplatesOverlay.Close()
    Edit("enemyNpcOpacity", 60)
    assert(not ui.enemyPlayer and sample.cell:GetAlpha() == .6, "NPC opacity edited the player sample")
    P.NameplatesOverlay.Close()
    assert(Nav.Reveal("enemyFadeOutOfCombatAlpha", { kind = "enemy", quiet = true }))
    Current().rowByKey.enemyFadeOutOfCombatAlpha.minus:Click("LeftButton")
    mw:RunTimers(1000)
    assert(P.Get(ID, "enemyFadeOutOfCombat") and ui.opacitySample and sample.cell:GetAlpha() == .6 * .95,
        "editing out-of-combat opacity kept the in-combat sample")
end
-- Turning off Target border must not uncover Blizzard's yellow selection or the border of an arrow.
do
    local config = { enemyLook = 3, enemyBarsOverride = true, enemyOutlineMode = 3, enemySelectionBorder = 1,
        enemyHighlightTarget = true, enemyHighlightMouseover = false, enemyTargetMarker = true, enemyTargetStyle = 14 }
    assert(P.SetMany(ID, config))
    assert(Nav.Reveal("enemyHighlightTarget", { kind = "enemy", quiet = true }))
    local toggle = Current().groups["Target border"].header.homeSwitch
    local sample = ui.samplesByPrefix.enemy
    assert(toggle.on and sample.state.target and sample.highlightColor, "missing selected target before switching off")
    toggle:Click("LeftButton")
    mw:RunTimers(1000)
    assert(not toggle.on and not P.Get(ID, "enemyHighlightTarget") and not sample.highlightColor
        and not sample.selectedBar:IsShown(), "Target border off exposed native selection")
    local view = P.NameplatesPreviewState.View("enemy")
    assert(Suite.NameplateStyle.TargetConfig(view).hideBorder and P.Get(ID, "enemyTargetMarker"), "arrow restored the target border")
    assert(not P.Get(ID, "neutralHideTargetBorder") and P.Get(ID, "enemySelectionBorder") == 1, "another plate or focus was changed")
    assert(M.Undo())
    mw:RunTimers(1000)
    assert(toggle.on and sample.highlightColor and not view.hideTargetBorder, "undo failed to restore target selection")
end
-- The old soft glow and the six shared CDM styles belong to each plate type independently.
do
    local style = "enemyGlowStyle"
    assert(P.Get(ID, style) == 1, "missing original soft glow default")
    assert(P.SetMany(ID, { enemyGlowEnabled = true, enemyGlowMode = 1, enemyGlowStyle = 5 }))
    assert(Nav.Reveal(style, { kind = "enemy", quiet = true }))
    mw:RunTimers(1000)
    local sample = ui.samplesByPrefix.enemy
    local fx = assert(sample.decor.single.effect, "the preview has no shared glow")
    assert(fx.host:IsShown() and fx.border.borderShown and not fx.anim, "static edge started an animation")
    assert(P.Get(ID, "friendlyGlowStyle") == 1 and P.Get(ID, "neutralGlowStyle") == 1)
    assert(P.SetMany(ID, { enemyGlowEnabled = false, enemyGlowStyle = 1 }))
    mw:RunTimers(1000)
    assert(not fx.host:IsShown(), "disabled preview glow stayed on")
end
-- The separate Mouseover page draws texture and glow even if the border and additive wash are off.
do
    local sample = ui.samplesByPrefix.enemy
    local key = "enemyMouseoverTexture"
    local path = "Interface\\Buttons\\WHITE8X8"
    assert(P.SetMany(ID, { [key] = path, enemyMouseoverTextureEnabled = true, enemyMouseoverTextureAlpha = 65, enemyMouseoverHighlight = false,
        enemyHighlightMouseover = false, enemyMouseoverGlow = true, enemyMouseoverGlowSize = 7, enemyMouseoverGlowColor = "12abcd" }))
    assert(Nav.Reveal(key, { kind = "enemy", quiet = true }))
    mw:RunTimers(1000)
    ui:Paint()
    local texture, glow = sample.mouseTexture, sample.mouseGlow
    assert(texture and texture:IsShown() and texture:GetAlpha() == .65 * .35 and texture._npPath == Suite.ResolveTexture(path),
        "the texture picker did not paint the whole-bar mouseover texture")
    assert(glow and glow.glow.host:IsShown() and glow.glow.size == 7 and glow.glow.color == "12abcd", "wrong preview glow")
    assert(P.Set(ID, "enemyMouseoverGlowStyle", 5))
    mw:RunTimers(1000)
    assert(glow.effect.host:IsShown() and not glow.glow.host:IsShown() and glow.effect.host:GetAlpha() == .25)
    assert(P.Set(ID, "enemyMouseoverGlowStyle", 1))
    mw:RunTimers(1000)
    assert(not glow.effect.host:IsShown() and glow.glow.host:IsShown())
    local function Toggle(section)
        local toggle = assert(Current().groups[section].header.homeSwitch, "missing switch for " .. section)
        assert(toggle:IsShown(), "hidden switch for " .. section)
        toggle:Click("LeftButton")
        mw:RunTimers(1000)
    end
    Toggle("Mouseover texture")
    assert(not texture:IsShown() and glow.glow.host:IsShown() and P.Get(ID, key) == path, "texture switch cleared the choice or changed glow")
    local layers = P.NameplatesEditorLayers
    assert(not ui:LayerActive("mouseoverTexture") and ui:LayerActive("mouseoverGlow"), "wrong mouseover element state")
    local blocked = 0
    P.NameplatesPreviewState.PaintWith({ enemyLook = 2 }, function()
        for _, part in ipairs({ "mouseoverTexture", "mouseoverGlow", "mouseoverExtras", "mouseoverMarker", "mouseoverPattern" }) do
            if not ui:LayerAvailable(part) and layers.Blocked(ui, part) == "enemyLook" then blocked = blocked + 1 end
        end
    end)
    assert(blocked == 5, "the Blizzard look offered a custom mouseover effect")
    local mode = P.Get(ID, "enemyOutlineMode")
    assert(P.Set(ID, "enemyOutlineMode", 4))
    mw:RunTimers(1000)
    Toggle("Mouseover border")
    assert(P.Get(ID, "enemyHighlightMouseover") and not texture:IsShown() and glow.glow.host:IsShown(), "border switch changed another effect")
    assert(sample.highlightColor and sample.border.borderShown, "preview hid the mouseover border with the base outline off")
    Toggle("Mouseover border")
    assert(P.Set(ID, "enemyOutlineMode", mode))
    mw:RunTimers(1000)
    Toggle("Mouseover texture")
    assert(texture:IsShown() and texture._npPath == Suite.ResolveTexture(path), "texture did not return with the border off")
    Toggle("Mouseover glow")
    assert(not glow.glow.host:IsShown() and texture:IsShown(), "glow toggle changed the texture")
    assert(P.Set(ID, key, ""))
    mw:RunTimers(1000)
    assert(texture:IsShown() and texture._npPath == "Interface\\TargetingFrame\\UI-StatusBar", "the default texture is invisible")
    Toggle("Mouseover texture")
    assert(not texture:IsShown() and not glow.glow.host:IsShown(), "turning all effects off left an overlay")
    -- Neither a blank texture nor the old Off style may leave an enabled switch invisible.
    local marker, pattern = "Mouseover marker", "Pattern"
    Toggle(pattern)
    assert(P.Get(ID, "enemyHoverPatternEnabled") and sample.pattern:IsShown() and sample.pattern:GetAlpha() > 0,
        "the pattern switch needs a visible default without a border or texture")
    Toggle(marker)
    local icon = assert(sample.hoverMarker, "the marker switch needs a visible default")
    assert(P.Get(ID, "enemyMouseoverMarkerEnabled") and icon:IsShown() and sample.pattern:IsShown(),
        "turning on the marker suppressed the pattern")
    assert(P.SetMany(ID, { enemyHoverPatternTexture = path, enemyHoverPatternAlpha = 60, enemyMouseoverMarkerStyle = 4 }))
    mw:RunTimers(1000)
    Toggle(pattern)
    assert(not sample.pattern:IsShown() and icon:IsShown() and P.Get(ID, "enemyHoverPatternTexture") == path,
        "pattern switch lost the texture or hid the marker")
    Toggle(marker)
    assert(not icon:IsShown() and P.Get(ID, "enemyMouseoverMarkerStyle") == 4, "marker switch forgot the style")
    Toggle(marker)
    Toggle(pattern)
    assert(icon:IsShown() and sample.pattern:IsShown() and sample.pattern:GetAlpha() == .60 * .35,
        "restoring the two switches did not restore the preview")
    assert(ui:LayerActive("mouseoverPattern") and ui:LayerActive("mouseoverMarker"), "hover parts reported off")
    local previous = ui.layers.mouseoverBorder
    ui.layers.mouseoverBorder = false
    ui:Paint()
    assert(sample.pattern:IsShown() and icon:IsShown(), "hiding the preview border also hid another hover effect")
    ui.layers.mouseoverBorder = previous
    Toggle(marker)
    Toggle(pattern)
    assert(not icon:IsShown() and not sample.pattern:IsShown() and not ui:LayerActive("mouseoverPattern")
        and not ui:LayerActive("mouseoverMarker"), "disabled hover parts remained visible")
    local host = P.NameplatesSearchHost
    local function OpenSaved(field, oldGroup, section)
        local target = { settingKey = "msufsuite.nameplates.enemy" .. field, sectionId = "suite_nameplates_" .. oldGroup }
        local _, focus = host.ResolveTarget("suite_nameplates", target)
        assert(host.ResolveSection((focus or target).sectionId) and Current().groups[section].open,
            field .. " did not land in " .. section)
    end
    OpenSaved("HoverPatternTexture", "mouseoverExtras_look", pattern)
    OpenSaved("MouseoverMarkerStyle", "mouseoverExtras_look", marker)
    OpenSaved("HoverPatternEnabled", "mouseoverPattern_shown", pattern)
    OpenSaved("MouseoverMarkerEnabled", "mouseoverMarker_shown", marker)
    local width = "enemyMouseoverBorderSize"
    local saved = P.Get(ID, "enemySlantedHealth")
    assert(P.Set(ID, "enemySlantedHealth", true))
    mw:RunTimers(1000)
    local allowed, why = P.Gates[ID](mod.rows.Rule(width), width)
    assert(not allowed and why == "Rounded and slanted bars have a fixed border thickness.", "fixed rim offered variable width")
    P.Set(ID, "enemySlantedHealth", saved)
end
-- Cast visibility belongs to the single, global switch on the left. A search result still reaches it.
do
    local saved, cast = P.Get(ID, "enemyCastEnabled"), ByHome(Shown("enemy"), "cast")
    Check(cast.switch:IsShown() and model.Presence(ui, cast.def) == "enemyCastEnabled", "no Castbar switch on the left")
    local read, value = env.C_CVar.GetCVar, "0"
    P.Set(ID, "enemyCastEnabled", 1)
    env.C_CVar.GetCVar = function(key) return key == "nameplateShowCastBars" and value or read(key) end
    Check(not select(2, model.Presence(ui, cast.def)), "left switch missed inherited hidden castbars")
    value = "1"
    Check(select(2, model.Presence(ui, cast.def)) and P.Get(ID, "enemyCastEnabled") == 1, "left switch changed inherited visibility")
    local canEdit = P.RuleEnabled
    P.RuleEnabled = function(id, rule, ...)
        if rule and rule.key == "enemyCastEnabled" then return false, "Locked for this look." end
        return canEdit(id, rule, ...)
    end
    Check(model.Locked(ui, cast.def) and not model.SetPresence(ui, cast.def, false) and P.Get(ID, "enemyCastEnabled") == 1,
        "locked left switch changed inherited visibility")
    P.RuleEnabled, env.C_CVar.GetCVar = canEdit, read
    Check(model.SetPresence(ui, cast.def, false) and P.Get(ID, "enemyCastEnabled") == 3, "left switch cannot hide castbars")
    Check(model.SetPresence(ui, cast.def, true) and P.Get(ID, "enemyCastEnabled") == 2, "left switch cannot show castbars")
    Check(Nav.Reveal("enemyCastEnabled", { kind = "enemy", quiet = true })
        and Registry.SwitchOnly(Registry.Setting("enemyCastEnabled"), "enemyCastEnabled")
        and not Current().rowByKey.enemyCastEnabled, "Show nameplate castbars still has a duplicate row")
    local look = Current().groups.Look
    if Check(look and look.style == "fold", "Castbar Look is not an accordion") then
        local open = look.open
        for step = 1, 2 do
            local row = Current().rowByKey.enemyNativeCastFillTexture
            local mark = look.open and row and row.frame or look.header
            AllSettings.HighlightReset(ui, { "enemyNativeCastFillTexture" })
            Check(mark._msufResetMark and mark._msufResetMark:IsShown(), "reset missed open or closed Look")
            AllSettings.HighlightReset(ui, nil)
            Check(not mark._msufResetMark or not mark._msufResetMark:IsShown(), "reset highlight remained on Look")
            look.header:Click("LeftButton")
            Check((look.open == open) == (step == 2), "Look cannot toggle both ways")
        end
    end
    Check(Nav.Reveal("enemyNativeCastFillTexture", { kind = "enemy", quiet = true }) and Current().groups.Look.open,
        "texture search did not open Castbar Look")
    local original, picked = P.W.OpenContextColors
    P.W.OpenContextColors = function(_, _, targets) picked = targets end
    for _, scope in ipairs(Registry.KINDS) do
        Nav.SelectPart("cast", { kind = scope, tab = "all" })
        local colors, layer = inspector.chips.colors, inspector.chips.layer
        local width, tint = scope .. "CastOutlineSize", scope .. "CastOutlineColor"
        local id = "suite.nameplates." .. width
        local gear = inspector.chips.outline and inspector.chips.outline.gear
        assert(gear and gear:IsVisible() and gear._msuf2OutlineFocus() == id, scope .. " missing castbar outline gear")
        assert(P.OutlineFocus(ID, tint) == id, scope .. " color gear targets a different outline")
        assert(Nav.Reveal(width, { kind = scope, quiet = true }) and Current().groups.Border.open, scope .. " border not revealed")
        gear:GetScript("OnClick")(gear)
        local popup
        for _, frame in ipairs(world.widgets.frames) do
            if frame.anchor == gear and frame:IsShown() then popup = frame break end
        end
        local entry = assert(popup and popup.current and popup.current.id == id and popup.current, scope .. " wrong outline popup")
        local savedSize, savedColor = P.Get(ID, width), P.Get(ID, tint)
        local other = scope == "enemy" and "neutralCastOutlineSize" or "enemyCastOutlineSize"
        local before = P.Get(ID, other)
        assert(entry.min == 0 and entry.max == 6 and entry.setWidth(0) and entry.getWidth() == 0)
        assert(entry.setWidth(4) and entry.getWidth() == 4 and P.Get(ID, width) == 6 and P.Get(ID, other) == before)
        assert(entry.setColor(.2, .4, 1) and P.Get(ID, tint) == "3366ff")
        assert(P.SetMany(ID, { [width] = savedSize, [tint] = savedColor }))
        assert(not entry.batch() and entry.getWidth() == Suite.NameplateStyle.SharedCastbar().outlineSize)
        popup:Hide()
        Check(not Current().groups.Color, scope .. " still has the empty Color section")
        if Check(colors:IsVisible() and layer:IsVisible(), scope .. " needs colors beside Layer") then
            local _, anchor, _, x = colors:GetPoint(1)
            local _, other, _, lx = layer:GetPoint(1)
            Check(anchor == inspector and other == inspector and lx + colors:GetWidth() <= x, "Layer overlaps colors")
            picked = nil
            colors:GetScript("OnClick")(colors)
            Check(picked and #picked == 2 and picked[1].settingKey == "msufsuite.nameplates." .. scope .. "NativeCastFillColor"
                and picked[2].settingKey == "msufsuite.nameplates." .. scope .. "NativeCastLockedColor", scope .. " castbar palette mismatch")
        end
        local interrupt = Current().groups.Interrupted
        Check(interrupt and interrupt.header.colorDots:IsVisible(), scope .. " lost the separate Interrupted colors")
    end
    Nav.SelectPart("cast", { kind = "enemy", tab = "all" })
    local colors, layer = inspector.chips.colors, inspector.chips.layer
    local enabled = P.RuleEnabled
    P.RuleEnabled = function(id, rule, ...)
        if rule and (rule.key == "enemyNativeCastFillColor" or rule.key == "enemyNativeCastLockedColor") then return false, "Off" end
        return enabled(id, rule, ...)
    end
    Inspector.Refresh(ui, true)
    picked = nil
    colors:GetScript("OnClick")(colors)
    Check(colors.greyed and colors:GetAlpha() == 0.38 and not picked, "unavailable cast palette looks active or still opens")
    P.RuleEnabled, P.W.OpenContextColors = enabled, original
    local key, other = "enemyNativeCastFillColor", "neutralNativeCastFillColor"
    local old, otherOld = P.Get(ID, key), P.Get(ID, other)
    P.SetMany(ID, { [key] = "1234ab", [other] = "6789ac" })
    Inspector.Refresh(ui, true)
    local reset = inspector.colorReset
    if Check(reset and reset:IsVisible(), "missing Castbar color reset") then
        local x, lx = select(4, colors:GetPoint(1)), select(4, layer:GetPoint(1))
        Check(lx + colors:GetWidth() + reset:GetWidth() <= x, "Castbar color reset overlaps Layer")
        AllSettings.HighlightReset(ui, { key })
        Check(colors._msufResetMark and colors._msufResetMark:IsShown(), "reset missed header colors")
        AllSettings.HighlightReset(ui, nil)
        reset:GetScript("OnClick")(reset)
        Inspector.Refresh(ui, true)
        Check(P.Get(ID, key) == mod.rows.LookValue(key) and P.Get(ID, other) == "6789ac" and not reset:IsVisible(),
            "Castbar color reset did not stay within the shown palette")
    end
    local legacy = AllSettings.RevealGroup(ui, "colors")
    Check(legacy and legacy.frame == colors, "legacy color link missed Castbar header")
    P.SetMany(ID, { [key] = old, [other] = otherOld })
    P.Set(ID, "enemyCastEnabled", saved)
    Nav.SelectPart("health", { kind = "enemy", tab = "all" })
    Check(not inspector.chips.colors:IsShown(), "Castbar palette leaked to Health bar")
end

------------------------------------------------------------------ every placed setting is revealed in its home
local function Descends(frame, ancestor)
    while frame do
        if frame == ancestor then return true end
        frame = frame:GetParent()
    end
    return false
end
local revealed, holder = 0, inspector.allHolder
for _, scope in ipairs(Registry.KINDS) do
    local seen = {}
    for _, home in ipairs(homes.List()) do
        local focuses = { false }
        if home.picker then
            focuses = {}
            for _, part in ipairs(homes.PartsOn(home, scope)) do
                if homes.HomeOf(part, scope) == home then focuses[#focuses + 1] = part end
            end
        end
        for _, focus in ipairs(focuses) do
            for _, group in ipairs(homes.Sections(home.panel, scope, mod.rows.SuiteFont(), focus or nil)) do
                local dotted = {}
                for _, key in ipairs(group.dotColors and group.dotColors.keys or {}) do dotted[key] = true end
                for _, key in ipairs(group.keys) do
                    local record = Registry.Setting(key)
                    local overlay = record and record.editor and record.editor:match("^overlay:")
                    if not seen[key] and not overlay then
                        seen[key] = true
                        Check(Nav.Reveal(key, { kind = scope, quiet = true }), ("%s: Reveal failed for %s"):format(scope, key))
                        local current = Current()
                        local shown = current and current.groups[group.id]
                        -- The castbar's fill palette is pinned beside Layer. Other colors use their section heading.
                        local pinned = home.key == "cast" and group.id == "Color" and dotted[key]
                        -- A part's switch its section's heading carries has no row: the heading's switch is its place.
                        local row = pinned and inspector.chips.colors or dotted[key] and shown and shown.header.colorDots
                            or current and current.rowByKey[key]
                            or shown and shown.registry.switchKey == key and shown.header.homeSwitch
                        row = row and (row.frame or row)
                        Check(current and current.part.home == home, ("%s %s: revealed in %s, placed in %s"):format(scope, key,
                            current and current.part.home.key or "nothing", home.key))
                        if Check(row and row:IsVisible() and Descends(row, pinned and inspector or holder),
                            ("%s %s: no visible row in the column"):format(scope, key)) then
                            revealed = revealed + 1
                        end
                    end
                end
            end
        end
    end
end
Check(revealed > 900, "only " .. revealed .. " settings were revealed")
-- One switch per part: a heading's switch has no second switch row under it; the class resource's width and height
-- are sliders in its section as well (owner 2026-12-19).
for _, scope in ipairs(Registry.KINDS) do
    for _, home in ipairs(homes.List()) do
        for _, group in ipairs(homes.Sections(home.panel, scope, mod.rows.SuiteFont())) do
            for _, spec in ipairs(group.plan) do
                Check(not (spec.editor == "homeSwitch" and spec.keys[1] == group.switchKey),
                    ("%s %s: the heading's switch has a second row"):format(scope, group.id))
            end
        end
    end
end
do
    local rows = {}
    for _, group in ipairs(homes.Sections(homes.HomeOf(Registry.Part("classResource")).panel, "neutral", mod.rows.SuiteFont())) do
        for _, spec in ipairs(group.plan) do rows[#rows + 1] = group.id .. ":" .. spec.keys[1] end
    end
    Check(table.concat(rows, ",") == "Class resource:neutralTargetClassResourceWidth,Class resource:neutralTargetClassResourceHeight",
        "class resource rows: " .. table.concat(rows, ","))
end

------------------------------------------------------------------ a write while a home shows (MergedRows.Watch pages)
do
    local track, refresh = M.TrackRefresh, nil
    M.TrackRefresh = function(_, callback) refresh = callback end
    P.MergedRows.Watch({}, ID)
    M.TrackRefresh = track
    Nav.SelectPart("cast", { kind = "enemy" })
    Check(Current().part.home ~= nil and refresh ~= nil, "no home column to write under")
    local rowShown = mod.adapter.RowShown
    mod.adapter.RowShown = P.MergedRows.RowShown(ID)
    refresh()
    mod.adapter.RowShown = rowShown
    Check(Current().shownSignature ~= nil, "the watch did not read the home's rows")
end

------------------------------------------------------------------ mob color swatches, health tiles
Nav.SelectPart("health", { kind = "enemy" })
local healthPanel = Current()
local colorGroup = healthPanel and healthPanel.groups.Color
local tiles, swatches = nil, colorGroup and colorGroup.registry.dotColors
for _, row in ipairs(colorGroup and colorGroup.shown or {}) do
    if row.spec.editor == "homeTiles" then tiles = row end
    Check(row.spec.editor ~= "homeSwatches", "mob colors outside the picker")
end
if Check(tiles and #tiles.widgets == 3, "the health bar has no three color tiles") then
    local function Click(index) tiles.widgets[index]:GetScript("OnClick")(tiles.widgets[index]) end
    Click(2)
    Check(P.Get(ID, "enemyRoleColors") == false, "Like Blizzard did not turn the mob type fill off")
    Click(3)
    Check(P.Get(ID, "enemyRoleColors") == true and P.Get(ID, "enemyUnitFrameColors") == true, "Like unit frames did not write both")
    Click(1)
    Check(P.Get(ID, "enemyRoleColors") == true and P.Get(ID, "enemyUnitFrameColors") == false, "By mob type did not write both")
end
Check(swatches and #swatches.specs == 6 and colorGroup.header.colorDots:IsVisible(), "missing mob color picker")
Check(swatches and table.concat(swatches.keys, ",") ==
    "enemyBossColor,enemyMinibossColor,enemyCasterColor,enemyMeleeColor,enemyTrivialColor,enemyQuestColor",
    "the two rows of mob colors are out of order")
Check(mod.rows.Proxy(mod.rows.Rule("enemyMinibossColor")).label == "Miniboss", "the miniboss chip label will clip")
Check(Nav.Reveal("enemyBossColor", { kind = "enemy", quiet = true }) and Current().groups.Color.header.colorDots:IsVisible()
    and P.EditorHomesList.FlashColor(Current().groups.Color, "enemyBossColor", true), "a color hit missed its picker")

------------------------------------------------------------------ name-only plates
local friendlyMode = P.Get(ID, "friendlyNamesOnly")
P.Set(ID, "friendlyNamesOnly", 2)
local dimmed, plain = 0, 0
local nameOnlyRows = Shown("friendly")
CheckCaptions(nameOnlyRows)
for _, row in ipairs(nameOnlyRows) do
    if row.def.dim then
        dimmed = dimmed + 1
        Check(not row.switch and not model.Presence(ui, row.def) and not row.sub, "active dim row " .. row.label)
    else plain = plain + 1 end
end
Check(plain == 2 and dimmed > 0, ("name-only friendly plates list %d homes and %d under the line"):format(plain, dimmed))
Check(panel.headers.dimmed and panel.headers.dimmed:IsShown(), "no line over the homes that are off")
Nav.SelectPart("name", { kind = "friendly" })
local friendly = Current()
local looks = friendly.groups["Pick a look"]
Check(looks and #looks.shown[1].widgets == 4, "missing Friendly looks")
Check(friendly.groups.Color.shown[1].spec.editor == "homeTiles" and #friendly.groups.Color.shown[1].widgets == 2,
    "missing Friendly color modes")
Check(friendly.groups["When shown"] and #friendly.groups["When shown"].shown[1].widgets == 3, "missing Friendly locations")
local r, g, b = panel.headers.dimmed.title:GetTextColor()
local muted = P.T.colors.muted
Check(r == muted[1] and g == muted[2] and b == muted[3], "inactive heading is not muted")
do
    local before = { friendlyNamesOnly = friendlyMode, friendlyNameClassColor = P.Get(ID, "friendlyNameClassColor"),
        friendlyNameColorEnabled = P.Get(ID, "friendlyNameColorEnabled") }
    local function Pick(row, i)
        local button = row.widgets[i]
        button:GetScript("OnClick")(button)
        ui:Paint()
    end
    for i, mode in ipairs({ 2, 2, 4, 5 }) do
        Pick(looks.shown[1], i)
        Check(P.Get(ID, "friendlyNamesOnly") == mode, "wrong Friendly look " .. i)
        local sample = ui.samplesByPrefix.friendly
        Check(sample.peers and sample.peers[1]:IsShown() == (mode == 2), "peer names out of sync " .. i)
    end
    for i = 2, 1, -1 do
        Pick(friendly.groups.Color.shown[1], i)
        Check(P.Get(ID, "friendlyNameClassColor") == i + 1 and P.Get(ID, "friendlyNameColorEnabled") == (i == 2),
            "wrong Friendly color mode " .. i)
    end
    P.SetMany(ID, before)
end

------------------------------------------------------------------ "Show it as" chips change the sample
local Tools = P.NameplatesEditorTools
local function Chips(scope)
    Nav.SelectPart("plate", { kind = scope })
    ui:Paint()
    local shown = {}
    for _, button in ipairs(ui.showAs.chips) do
        if button:IsShown() then shown[button.chip.key] = button end
    end
    return shown
end
local function Click(button) button:GetScript("OnClick")(button) end
-- Lit: the active pill's fill shows. An unlit chip keeps its full alpha and the text color: it is a choice, not off.
local function Lit(button) return button.pill ~= nil and button.pill.colorTexture[4] > 0 end
local function Plain(button)
    local r, g, b = P.HM.GetControlLabel(button):GetTextColor()
    local text = P.T.colors.text
    return button:GetAlpha() == 1 and r == text[1] and g == text[2] and b == text[3]
end
local enemyChips = Chips("enemy")
for _, key in ipairs({ "showNormal", "showTarget", "showCasting", "showAggro", "showType" }) do
    Check(enemyChips[key] ~= nil, "enemy plates show no chip " .. key)
end
Check(enemyChips.showGroup == nil, "enemy plates show the In my group chip")
if enemyChips.showNormal and enemyChips.showTarget and enemyChips.showCasting and enemyChips.showAggro then
    Click(enemyChips.showNormal)
    Check(Lit(enemyChips.showNormal) and not Tools.SampleActive(ui, "targetSample") and not Tools.SampleActive(ui, "castingSample"),
        "Normal does not show the plain plate")
    for _, pair in ipairs({ { "showTarget", "targetSample" }, { "showCasting", "castingSample" }, { "showAggro", "aggroSample" } }) do
        Click(enemyChips[pair[1]])
        Check(Tools.SampleActive(ui, pair[2]) and Lit(enemyChips[pair[1]]), pair[1] .. " does not change the sample")
        Check(not Lit(enemyChips.showNormal), pair[1] .. " leaves Normal lit")
        Check(Plain(enemyChips.showNormal), pair[1] .. ": the unlit Normal chip looks turned off")
        Click(enemyChips[pair[1]])
        Check(not Tools.SampleActive(ui, pair[2]), pair[1] .. " does not turn off again")
    end
    local roles = P.Suite.NameplateStyle.Roles
    ui.previewRole = 4
    ui:Paint()
    Check(P.HM.GetControlLabel(enemyChips.showType):GetText() == roles[4].label, "the mob type chip does not name the type")
    Click(enemyChips.showNormal)
end
local friendlyChips = Chips("friendly")
Check(friendlyChips.showNormal and friendlyChips.showTarget and friendlyChips.showGroup and not friendlyChips.showCasting
    and not friendlyChips.showType, "friendly plates show the wrong chips")
if friendlyChips.showGroup then
    local before = ui.friendlyOutsider == true
    Click(friendlyChips.showGroup)
    Check((ui.friendlyOutsider == true) ~= before, "In my group does not change the sample")
end
Check(ui.partHint ~= nil, "no hint to click a part")

------------------------------------------------------------------ no long section
-- A section holds at most 12 rows (a tiles or swatch grid is one): a longer one gets an inner heading or a split.
local largest = { count = 0 }
for _, scope in ipairs(Registry.KINDS) do
    for _, home in ipairs(homes.List()) do
        local focuses = { false }
        if home.picker then
            focuses = {}
            for _, part in ipairs(homes.PartsOn(home, scope)) do
                if homes.HomeOf(part, scope) == home then focuses[#focuses + 1] = part end
            end
        end
        for _, focus in ipairs(focuses) do
            for _, group in ipairs(homes.Sections(home.panel, scope, mod.rows.SuiteFont(), focus or nil)) do
                local count = 0
                for _, spec in ipairs(group.plan) do count = count + (spec.note and 0 or 1) end
                local where = ("%s %s/%s%s"):format(scope, home.key, group.id, focus and " (" .. focus.key .. ")" or "")
                Check(count <= 12, where .. " holds " .. count .. " rows")
                if count > largest.count then largest = { count = count, where = where } end
            end
        end
    end
end

-- The review's fixes (nameplates_homes_review_checks.lua).
assert(loadfile(root .. "/tools/tests/nameplates_homes_review_checks.lua"))({ P = P, mod = mod, ui = ui, Check = Check, ID = ID, mw = mw })

do
    local menu, confirm, reset, accept = P.AnchoredContextMenu, P.Confirm
    P.AnchoredContextMenu = function(button, build)
        build(button, { CreateButton = function(_, label, action)
            if label == "Reset all nameplates" then reset = action end
        end })
    end
    P.Confirm = function(_, _, yes) accept = yes end
    local button = P.NameplatesWorkspace.ui.reset
    local defaults = Suite.Presets.PageDefaults().nameplates
    local expected = defaults.enemyCastEnabled
    local changed = expected == 3 and 2 or 3
    P.Set(ID, "enemyCastEnabled", changed)
    button:GetScript("OnClick")(button, "LeftButton")
    if reset then reset() end
    P.AnchoredContextMenu, P.Confirm = menu, confirm
    if Check(accept and P.Get(ID, "enemyCastEnabled") == changed, "missing confirmed full Nameplates reset") then
        accept()
        Check(P.Get(ID, "enemyCastEnabled") == expected, "full reset left shared castbar visibility changed")
    end
end

-- A style choice keeps its dropdown, but the heading is a real on/off switch.
do
    for _, scope in ipairs({ "friendly", "enemy" }) do
        local key = scope .. "IdentityIcons"
        local saved = P.Get(ID, key)
        P.SetMany(ID, { [scope .. "Look"] = 4, [key] = 6 })
        Nav.SelectPart("name", { kind = scope, tab = "all" })
        local function Toggle(expected, mode)
            local group = assert(Current().groups["Class icon"])
            P.EditorHomesList.PaintHeader(mod, group)
            local switch = group.header.homeSwitch
            assert(switch and switch:IsShown() and switch.on == expected, scope .. " class icon needs a heading switch")
            switch:GetScript("OnClick")(switch, "LeftButton")
            Check(P.Get(ID, key) == mode and switch.on ~= expected, scope .. " class switch lost the selected style")
        end
        Toggle(true, 1)
        Toggle(false, 6)
        P.Set(ID, key, 3)
        Toggle(false, 4)
        Toggle(true, 3)
        P.Set(ID, key, saved)
    end
end

-- A heading whose bar look follows MSUF shows what the plates draw, and its first click keeps MSUF's other values.
do
    local general = assert(Suite.HostBridge.CurrentFrameProfile()).general
    local function Heading(part, key)
        Nav.SelectPart(part, { kind = "enemy", tab = "all" })
        for _, group in pairs(Current().groups) do
            if group.registry.switchKey == key then
                P.EditorHomesList.PaintHeader(mod, group)
                return group.header.homeSwitch
            end
        end
    end
    for part, key in pairs({ health = "enemyHealthGradientEnabled", enemyPower = "enemyPowerGradientEnabled" }) do
        for _, shared in ipairs({ true, false }) do
            general.enableGradient, general.enablePowerGradient, general.gradientStrength = shared, shared, 0.45
            P.SetMany(ID, { enemyPowerEnabled = true, enemyBarsOverride = false, enemyBarsOverrideSaved = false,
                [key] = not shared, enemyHealthGradientStrength = 10 })
            local switch, steps = Heading(part, key), #M.historyUndo
            Check(switch.on == shared and switch.enabled, ("%s heading does not show MSUF's %s"):format(key, tostring(shared)))
            switch:GetScript("OnClick")(switch, "LeftButton")
            Check(P.Get(ID, "enemyBarsOverride") == true and P.Get(ID, key) == not shared and switch.on == not shared
                and P.Get(ID, "enemyHealthGradientStrength") == 45 and #M.historyUndo == steps + 1,
                ("one click on the %s heading did not turn %s into a custom look"):format(key, tostring(shared)))
            P.Set(ID, key, shared)
            general.enableGradient, general.enablePowerGradient = not shared, not shared
            Check(Heading(part, key).on == shared, key .. " heading ignores the custom look's own value")
        end
    end
end

-- Re-enabling a choice switch after a /reload restores default 1 when 1 is not "Keep Blizzard setting".
do
    local origConfig = P.S.Config
    local fresh = P.Suite.CopyValue(P.S.Config(ID))
    P.S.Config = function(id) return id == ID and fresh or origConfig(id) end
    local borderPart = assert(mod.registry.PartOf("enemyOutlineMode"))
    for _, scope in ipairs({ "enemy", "neutral", "friendly", "friendlyNpc" }) do
        local key = scope .. "OutlineMode"
        fresh[key] = 4
        Check(mod.rows.SetPresence(borderPart, scope, true) and fresh[key] == 1,
            ("%s re-enabled to %s, not default 1"):format(key, tostring(fresh[key])))
    end
    -- A choice whose 1 is "Keep Blizzard setting" still picks 2 so turning it on enables MSUF's control.
    local castPart = mod.registry.PartOf("enemyCastBarMode")
    if castPart then
        local rule = P.catalog[ID].rules.enemyCastBarMode
        if rule and rule.choices and rule.choices[1] == "Keep Blizzard setting" then
            fresh.enemyCastBarMode = 3
            Check(mod.rows.SetPresence(castPart, "enemy", true) and fresh.enemyCastBarMode == 2,
                "Keep Blizzard setting part did not switch on to 2: " .. tostring(fresh.enemyCastBarMode))
        end
    end
    P.S.Config = origConfig
end

if #failures > 0 then
    for index = 1, math.min(#failures, 60) do print("FAIL " .. failures[index]) end
    print(("%d failures"):format(#failures))
    os.exit(1)
end
print(("ok Nameplates homes (%s, %d settings revealed, page open %.3f s, longest section %d rows: %s)"):format(flavor, revealed,
    openCost, largest.count, tostring(largest.where)))
