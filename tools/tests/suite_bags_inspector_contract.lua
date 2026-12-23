-- Bags inspector contract (Suite editor pattern v2) on the real menu host:
--   lua suite_bags_inspector_contract.lua <root> <flavor> <host> [geometry]
-- (a) every registry setting with a row on this client is revealable: Nav.Reveal
--     lands on its part's All settings (geometry keys select the element in
--     the preview); a setting of another catalog module ("<module>:<rule>")
--     is built on THAT module (its control's meta names it), never on bags;
-- (b) each tool is a group of the one tools part, its switch row writes its own module;
-- (c) a tool row's marker and reset read and write that module;
-- (d) the reagent window part is greyed with the setting that blocks it;
-- (e) top bar actions keep their ids; Open bags clicks Blizzard's bag button
--     through the secure overlay under the Gamepad UI and never calls
--     OpenAllBags from the page there; the finance part's currency row has
--     Choose currencies and Clear saved character gold.
-- With "geometry" as 4th argument it runs suite_bags_preview_geometry checks
-- instead (shared world, see suite_bags_preview_geometry_contract.lua).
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
local mw = MenuWorld.Open(host, flavor, { locale = "enUS", clientScriptBindings = true, nativeButtonLifecycle = true, beforeCore = InstallLineMethods })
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
Suite.Suite.Config("bags").enabled = true
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

local mod = assert(P.EditorRegistry.Modules().bags, "Bags registered no editor module")
local Registry, Rows, Nav, AllSettings, Inspector = mod.registry, mod.rows, mod.nav, mod.allSettings, mod.inspector
assert(M.SelectPage("suite_bags"), "the Bags page did not open")
mw:RunTimers(1000)
local ui = assert(Nav.ui, "the Bags page did not attach the editor")
ui.body:SetSize(1500, 700)
ui:Layout()
local inspector = ui.inspector
inspector:ClearAllPoints()
inspector:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, 0)
inspector:SetSize(Inspector.WIDTH, 760)
inspector.allHolder:SetSize(Inspector.WIDTH - 2, 636)
inspector.allHolder.clip:SetSize(Inspector.WIDTH - 2, 636)
inspector.clip:SetSize(Inspector.WIDTH - 2, 636)
inspector:Show()
local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
    return ok
end
local function Click(button, mouse) button:GetScript("OnClick")(button, mouse or "LeftButton") end
local function Walk(frame, visit, depth)
    depth = depth or 0
    if depth > 30 or not frame or not frame.GetChildren then return end
    visit(frame)
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, visit, depth + 1) end
end
local client = Suite.Client.isForever and "forever" or "retail"
-- The MSUF control id a widget registered with (Menu2 ControlCatalog).
local function ControlId(frame) return frame._msuf2RuntimeControlId or frame._msuf2ControlId end
-- Control ids spell camelCase names as dotted lower case (currencyGoals -> currency.goals).
local function Dotted(name) return (name:gsub("%u", function(c) return "." .. c:lower() end)) end
local Shared = { fire = MenuWorld.FireScript, env = env, M = M, P = P, Suite = Suite, mw = mw, mod = mod, ui = ui, Check = Check, Click = Click,
    Walk = Walk, client = client, flavor = flavor, failures = failures }

if arg[4] == "geometry" then
    assert(loadfile(root .. "/tools/tests/suite_bags_preview_geometry_contract.lua"))(Shared)
else
    ------------------------------------------------------------------ (a) every setting revealable
    local selected = {}
    local selectInPreview = mod.adapter.SelectInPreview
    mod.adapter.SelectInPreview = function(partKey, key, ...)
        selected[#selected + 1] = { part = partKey, key = key }
        return selectInPreview(partKey, key, ...)
    end
    local revealed, foreign = 0, 0
    for _, part in ipairs(Registry.Parts()) do
        for _, group in ipairs(Registry.GroupsFor(part)) do
            for _, key in ipairs(Registry.SettingsFor(part, group)) do
                local record = Registry.Setting(key)
                -- A row that comes and goes with a value (showWhen) has nothing to reveal while it is hidden.
                local hidden = mod.adapter.RowShown({ record = record, keys = { key } }, nil) == false
                if Registry.SwitchOnly(record, key) then
                    if Check(Nav.Reveal(key, { quiet = true }), "Part switch cannot be revealed: " .. key) then
                        revealed = revealed + 1
                        local _, partKey = Nav.Current()
                        local owner = Registry.HomeOf(key)
                        Check(owner and partKey == owner.key, "Part switch opened the wrong item: " .. key)
                    end
                elseif Registry.RowId(record, key) and hidden then
                    local blocker = P.MergedRows.HiddenBy(mod.id, record, key)
                    if Check(blocker and Nav.Reveal(key, { quiet = true }), "Hidden setting cannot reveal its prerequisite: " .. key) then
                        revealed = revealed + 1
                        local _, partKey = Nav.Current()
                        local parent = Registry.PartOf(blocker)
                        Check(parent and partKey == parent.key, "Hidden setting opened the wrong prerequisite: " .. key)
                    end
                elseif Registry.RowId(record, key) then
                    selected = {}
                    if Check(Nav.Reveal(key, { quiet = true }), "Reveal failed: " .. key) then
                        revealed = revealed + 1
                        local _, partKey, tab = Nav.Current()
                        Check(partKey == part.key and tab == "all", "Reveal " .. key .. " landed on " .. tostring(partKey))
                        if Registry.PreviewEdited(record) then
                            Check(selected[1] and selected[1].key == key, key .. " did not select its element in the preview")
                        end
                        local row = AllSettings.Current(ui).rowByKey[key]
                        local module = key:match("^(%a+):")
                        if module and Check(row, "no row for " .. key) then
                            foreign = foreign + 1
                            local named, ids = false, {}
                            for _, widget in ipairs(row.widgets) do
                                local id = ControlId(widget)
                                ids[#ids + 1] = tostring(id)
                                if type(id) == "string" and id:find("." .. Dotted(module) .. ".", 1, true) then named = true end
                            end
                            Check(#row.widgets > 0 and named,
                                key .. " has no control of its own module: " .. table.concat(ids, " "))
                        end
                    end
                end
            end
        end
    end
    mod.adapter.SelectInPreview = selectInPreview
    Check(revealed > 100 and foreign >= (client == "retail" and 16 or 12),
        ("revealed %d settings, %d of other modules"):format(revealed, foreign))

    ------------------------------------------------------------------ (b) tool switches, (c) tool rows
    local tools = Registry.Part("tools")
    for _, tool in ipairs({ "inventoryArchive", "restockPlanner", "inventoryProtection", "cheapestItem" }) do
        Check(Registry.PartOf(tool .. ":enabled") == tools, tool .. " is not a group of the tools part")
        Check(Registry.RowId(Registry.Setting(tool .. ":enabled"), tool .. ":enabled"), tool .. " has no switch row")
    end
    -- A tool row's changed marker and reset read and write its own module; a tool's switch is
    -- never "changed" (a part reset keeps the tool running, as the old card's section reset).
    local rule = P.catalog.inventoryArchive.rules.characters
    local archiveConfig = Suite.Suite.Config("inventoryArchive")
    local keep = archiveConfig.characters
    archiveConfig.characters = rule.default == rule.max and rule.min or rule.max
    Nav.Reveal("inventoryArchive:characters", { quiet = true })
    local toolRow = AllSettings.Current(ui).rowByKey["inventoryArchive:characters"]
    if Check(toolRow, "no row for inventoryArchive:characters") then mod.rows.Refresh(toolRow) end
    Check(toolRow and toolRow.reset:IsShown() and mod.rows.Changed("inventoryArchive:characters")
        and not mod.rows.Changed("inventoryArchive:enabled"), "a tool row does not mark its own module's change")
    Check(toolRow and toolRow.reset:GetScript("OnClick")(toolRow.reset) ~= false and archiveConfig.characters == rule.default
        and Suite.Suite.Config("bags")["inventoryArchive:characters"] == nil, "a tool row reset missed its own module")
    archiveConfig.characters = keep
    -- Turned off later in the session (registry built): its rows are greyed with the reason; with the
    -- addon off when the registry builds, the tool has no group (geometry contract f).
    local available = P.Available
    P.Available = function(id)
        if id == "inventoryArchive" then return false, "Unavailable on this client." end
        return available(id)
    end
    local enabled, why = P.RuleEnabled("inventoryArchive", P.catalog.inventoryArchive.rules.characters, nil, true)
    Check(enabled == false and why ~= nil, "an unavailable tool's row is not greyed with its reason")
    P.Available = available

    ------------------------------------------------------------------ (d) reagent window blocker
    local bags = Suite.Suite.Config("bags")
    local view, merged = bags.inventoryView, bags.combineReagentBag
    bags.inventoryView, bags.combineReagentBag = Suite.BagsView.CATEGORIES, true
    -- The homes list has no part rows: the Reagent bag home holds the merge switch itself, and the part still
    -- names it as its blocker.
    local reagentPart, homes = Registry.Part("reagentWindow"), P.EditorHomes.Of(mod)
    Check(mod.adapter.Blocker(ui, reagentPart) == "combineReagentBag", "the reagent window part is not blocked by the merge setting")
    local _, mergeHome = homes.Place(Registry.Part("items"), "combineReagentBag")
    Check(mergeHome == homes.HomeOf(reagentPart), "the merge setting is not in the reagent window's home")
    local markRule = P.catalog.bags.rules.markReagentBagOrigin
    if client == "retail" then
        for _, v in ipairs({ Suite.BagsView.ALL, Suite.BagsView.BY_BAG, Suite.BagsView.CATEGORIES,
            Suite.BagsView.BLIZZARD_GRID, Suite.BagsView.SINGLE, Suite.BagsView.REAGENT_SECTION }) do
            for _, combine in ipairs({ false, true }) do
                bags.inventoryView, bags.combineReagentBag = v, combine
                local want = v ~= Suite.BagsView.BLIZZARD_GRID and (Suite.BagsViewsWithReagents[v] == true or combine)
                local ok, _, needKey = P.RuleEnabled("bags", markRule, nil, true)
                Check(ok == want, ("markReagentBagOrigin view=%d combine=%s: got %s, want %s"):format(
                    v, tostring(combine), tostring(ok), tostring(want)))
                if not want then
                    local wantKey = v == Suite.BagsView.BLIZZARD_GRID and "inventoryView" or "combineReagentBag"
                    Check(needKey == wantKey, ("markReagentBagOrigin blocker view=%d combine=%s: got %s, want %s"):format(
                        v, tostring(combine), tostring(needKey), wantKey))
                end
            end
        end
        bags.inventoryView, bags.combineReagentBag = Suite.BagsView.SINGLE, false
        local gamepad = P.S.GamepadUI
        P.S.GamepadUI = function() return true end
        Check(P.RuleEnabled("bags", markRule, nil, true) == false,
            "markReagentBagOrigin stayed enabled under the Gamepad UI")
        P.S.GamepadUI = gamepad
    else
        Check(markRule.hidden == true, "markReagentBagOrigin is not hidden on Forever")
    end
    bags.inventoryView, bags.combineReagentBag = view, merged

    ------------------------------------------------------------------ (e) actions
    local controls = {}
    Walk(env.UIParent, function(frame)
        local id = ControlId(frame)
        if type(id) == "string" then controls[id] = frame end
    end)
    local function Action(name)
        local wanted = ".bags.action." .. Dotted(name)
        for id, frame in pairs(controls) do if id:sub(-#wanted) == wanted then return frame end end
    end
    local open = Action("open")
    if Check(open, "the top bar has no Open bags action") then
        Check(open.secureClick ~= nil, "Open bags has no secure click for the Gamepad UI")
        local previous, openAll, opens = P.S.OpenBagsMacro, env.OpenAllBags, 0
        P.S.OpenBagsMacro = function() return "/click Probe" end
        Check(type(open.secureMacro) == "function" and open.secureMacro() == "/click Probe",
            "Open bags does not run the shared macro of Blizzard's bag buttons")
        env.OpenAllBags = function() opens = opens + 1 end
        Click(open)
        Check(opens == 0, "Open bags ran OpenAllBags from the page")
        P.S.OpenBagsMacro, env.OpenAllBags = previous, openAll
    end
    -- Bag windows move in MSUF Edit Mode: the menu's own toolbar button is the one way in (owner D2,
    -- as on Damage Meter), so the page has no Move in Edit Mode of its own.
    local toolbar = M.dashboardToolbarEditModeButton
    Check(not Action("move") and Action("categories"), "the Bags top bar still has its own Move in Edit Mode")
    if toolbar then
        local _, neighbor = M.frame.status.seeNewFeaturesButton:GetPoint(1)
        Check(neighbor == toolbar and toolbar:IsShown(), "the native toggle is missing beside See New Features")
        local state, moved = assert(env.MSUF_EditState), {}
        local toggle, open = M.ToggleDashboardEditMode, P.S.OpenEditMode
        local nativeClicks = 0
        M.ToggleDashboardEditMode = function()
            nativeClicks = nativeClicks + 1
            state.active = not state.active
        end
        P.S.OpenEditMode = function(id, element)
            state.active = true
            moved[#moved + 1] = id .. "." .. element
            return true
        end
        Nav.SelectPart("bank")
        toolbar:Click()
        Check(state.active and nativeClicks == 1 and #moved == 0, "the toolbar did not open MSUF Edit Mode itself")
        state.active = false
        M.ToggleDashboardEditMode, P.S.OpenEditMode = toggle, open
    end
    -- A tool keeps its own Open action (the old tool card's id) under its switch.
    Nav.Reveal("inventoryArchive:enabled", { quiet = true })
    local toolOpen
    Walk(inspector, function(frame)
        local id = ControlId(frame)
        if type(id) == "string" and id:find(".inventory.archive.action.open", 1, true) then toolOpen = frame end
    end)
    Check(toolOpen ~= nil, "the Inventory archive part lost its Open action")
    Nav.Reveal("currencyIDs", { quiet = true })
    controls = {}
    Walk(inspector, function(frame)
        local id = ControlId(frame)
        if type(id) == "string" then controls[id] = frame end
    end)
    Check(Action("currencies") and Action("clearGold"), "the currency row lost Choose currencies or Clear saved character gold")
end

if #failures > 0 then
    for index = 1, math.min(#failures, 40) do print("FAIL " .. failures[index]) end
    error(#failures .. " failures")
end
print(("ok bags %s (%s)"):format(arg[4] == "geometry" and "preview geometry" or "inspector", flavor))
