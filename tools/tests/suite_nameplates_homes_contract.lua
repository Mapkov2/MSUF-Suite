-- Real-host contract of the Nameplates homes (Menu/EditorHomes.lua, NameplatesHomesData.lua): every setting the
-- settings column shows sits in exactly one home and section on every plate kind and font variant (red when a rule
-- is removed or an unknown setting is named), the parts list is one flat row per home (no headings, filter or pinned
-- row), a home opens whole (no Basics | Full list, no :::), every placed setting is revealed inside the column of its
-- home (a color: its section's :::), the mob colors are swatches, the health tiles write the real settings in one step, name-only plates list the other homes
-- under their line, and the "Show it as" chips change the preview sample.
-- Args: root flavor host [open|nohomes] (the page-open cost only, with or without homes, on a cold start).
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local openOnly, noHomes = arg[4] ~= nil, arg[4] == "nohomes"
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
local ENEMY = { "Whole nameplate", "Health bar", "Threat", "Name", "Health text", "Castbar", "Debuffs", "Buffs",
    "Target and focus", "Power bar", "Icons and texts", "Border and shadow" }
local rows = Shown("enemy")
local names = {}
for _, row in ipairs(rows) do names[#names + 1] = row.label end
Check(table.concat(names, "|") == table.concat(ENEMY, "|"), "enemy homes: " .. table.concat(names, "|"))
Check(not (panel.headers.homes and panel.headers.homes:IsShown()), "the homes list shows a group heading")
for _, row in ipairs(rows) do
    local home = row.def.home
    Check((home.sub == nil) == (row.sub == nil), "sub-line missing on " .. row.label)
    if home.switch == nil then
        Check((row.status:GetText() or ""):find("on$") ~= nil, "no count on " .. row.label .. ": " .. tostring(row.status:GetText()))
    end
end

------------------------------------------------------------------ homes open whole
local function Current() return AllSettings.Current(ui) end
for _, scope in ipairs(Registry.KINDS) do
    for _, row in ipairs(Shown(scope)) do
        local home = row.def.home
        model.Inspect(ui, row.def, true)
        local shown = Current()
        Check(shown and shown.part.home == home, ("%s: the list row %s does not open its home"):format(scope, home.key))
        Check(not inspector.basicsTab:IsShown() and not inspector.allTab:IsShown(), scope .. " " .. home.key .. ": Basics tabs show")
        Check(not inspector.chips.colors:IsShown(), scope .. " " .. home.key .. ": the ::: chip shows")
        Check(inspector.crumbLabel == home.label, ("%s %s: the column is titled %s"):format(scope, home.key, tostring(inspector.crumbLabel)))
    end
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
                if homes.HomeOf(part) == home then focuses[#focuses + 1] = part end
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
                        -- A color behind the section's ::: lands on its heading, the dots in view.
                        local row = dotted[key] and shown and shown.header.colorDots or current and current.rowByKey[key]
                        row = row and (row.frame or row)
                        Check(current and current.part.home == home, ("%s %s: revealed in %s, placed in %s"):format(scope, key,
                            current and current.part.home.key or "nothing", home.key))
                        if Check(row and row:IsVisible() and Descends(row, holder),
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
local tiles, swatches
for _, row in ipairs(colorGroup and colorGroup.shown or {}) do
    if row.spec.editor == "homeTiles" then tiles = row end
    if row.spec.editor == "homeSwatches" then swatches = row end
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
Check(swatches and #swatches.widgets >= 6, "the mob color swatches are not shown")
Check(Nav.Reveal("enemyBossColor", { kind = "enemy", quiet = true }) and Current().rowByKey.enemyBossColor ~= nil,
    "a color hit does not land on its swatch row")

------------------------------------------------------------------ name-only plates
local friendlyMode = P.Get(ID, "friendlyNamesOnly")
P.Set(ID, "friendlyNamesOnly", 2)
local dimmed, plain = 0, 0
for _, row in ipairs(Shown("friendly")) do
    if row.def.dim then dimmed = dimmed + 1 else plain = plain + 1 end
end
Check(plain == 2 and dimmed > 0, ("name-only friendly plates list %d homes and %d under the line"):format(plain, dimmed))
Check(panel.headers.dimmed and panel.headers.dimmed:IsShown(), "no line over the homes that are off")
P.Set(ID, "friendlyNamesOnly", friendlyMode)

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
                if homes.HomeOf(part) == home then focuses[#focuses + 1] = part end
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

if #failures > 0 then
    for index = 1, math.min(#failures, 60) do print("FAIL " .. failures[index]) end
    print(("%d failures"):format(#failures))
    os.exit(1)
end
print(("ok Nameplates homes (%s, %d settings revealed, page open %.3f s, longest section %d rows: %s)"):format(flavor, revealed,
    openCost, largest.count, tostring(largest.where)))
