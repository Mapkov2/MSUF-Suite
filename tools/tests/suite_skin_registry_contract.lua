-- Registry contract of the Skinning page (pattern v2), in the real host world
-- with the real skin engine. Usage:
--   lua suite_skin_registry_contract.lua <root> <flavor> <host>
-- It checks, on this client: every row the page declares (Kit.CollectRows),
-- every palette color and every Battle.net toast rule is mapped exactly once
-- or dropped with a reason; every registry key that gets a row has its store
-- row and a label; the global part has at most 25 rows in at most 4 groups;
-- basics <= 8 per part; every old section id (accordion sections, tabs, the
-- QoL toast section, MSUF Colors) lands on a part and group; old favourites
-- (msufsuite.skin.<path>) resolve to their key; MSUF's search has a row for
-- every setting; every setting with a row is revealable (inspector contract).
-- The world setup below is the generic shell contract's (skinning).
local root = assert(arg[1]):gsub("\\", "/")
local flavor = arg[2] or "Mainline"
local host = arg[3] or (root .. "/../MidnightSimpleUnitFrames-7.0")
local ID = "skinning"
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
-- A module with a store of its own (STORES below) has no Suite config.
if Suite.Suite.Config(ID) then Suite.Suite.Config(ID).enabled = true end
dofile(root .. "/tools/tests/suite_test_support.lua").InstallEditorLoader(env.C_AddOns, Load)
Load("MSUF_Suite_Options", P)

-- What a module needs on before its parts can show (its look, its skins).
local PREPARE = {
    nameplates = function() assert(P.SetMany("nameplates", { look = 4, enemy = true, friendly = true })) end,
    -- The skin engine (load-on-demand in the game) with its real files.
    skinning = function()
        for _, name in ipairs({ "SetTextureSliceMargins", "SetTextureSliceMode", "SetSnapToPixelGrid", "SetTexelSnappingBias",
            "SetDataProvider" }) do
            methods[name] = methods[name] or function() end
        end
        env.MSUFSuiteSkinDB = {}
        -- The world's PixelUtil answers stubs; the window glyph layout needs a number.
        rawset(env.PixelUtil, "GetNearestPixelSize", function(value) return value end)
        Load("MSUF_Suite_Skin", {})
        assert(Suite.Skin.EnsureEngine() and env.MapkoSkin and env.MapkoSkin.DB, "the skin engine did not load")
    end,
}
if PREPARE[ID] then PREPARE[ID]() end

local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
    return ok
end
local mod = assert(P.EditorRegistry.Modules()[ID], "skinning is not registered")
local Registry, Store, skin = mod.registry, P.SkinningStore, env.MapkoSkin
local client = Suite.Client.isForever and "forever" or "retail"

------------------------------------------------------------------ the rule universe
local universe = {}
P.SkinPageKit.CollectRows({ collect = function(_, list, context)
    for _, rows in ipairs({ list or {}, context or {} }) do
        for _, row in ipairs(rows) do
            local path = type(row.settingKey) == "string" and row.settingKey:match("^msufsuite%.skin%.(.+)$")
            if path then universe["skin:" .. path] = true end
        end
    end
end }, skin)
for _, entry in ipairs(skin.ColorOrder) do universe["skin:color." .. entry[1]] = true end
for name, rule in pairs(P.catalog.bnetToast.rules) do
    if not rule.hidden then universe["bnetToast:" .. name] = true end
end
local count = 0
for key in pairs(universe) do
    count = count + 1
    local record = Registry.Setting(key)
    Check(record or Registry.Dropped(key), "not mapped and not dropped: " .. key)
end
Check(count > 150, "the page declared only " .. count .. " rows")
Check(#Registry.Duplicates() == 0, "keys listed twice: " .. table.concat(Registry.Duplicates(), ", "))

------------------------------------------------------------------ every row has its store
local function Rowed(record)
    if record.noControl or record.previewOnly or Registry.PreviewEdited(record) or record.editor then return false end
    if record.client and record.client ~= client then return false end
    return record.control ~= "placement"
end
local global = Registry.Part(mod.spec.global)
-- The registry answers per scope (the top tabs): every (scope, part) pair, and its keys.
local function EachKey(visit, enter)
    for _, scope in ipairs(Registry.Scopes()) do
        for _, part in ipairs(Registry.PartsFor(scope)) do
            if enter then enter(part, scope) end
            for _, group in ipairs(Registry.GroupsFor(part, scope)) do
                for _, key in ipairs(Registry.SettingsFor(part, group, scope)) do visit(part, key, scope) end
            end
        end
    end
end
local basicsOf = {}
EachKey(function(part, key, scope)
    local record = Registry.Setting(key)
    local here = not part.row.client or part.row.client == client
    if record.basics then basicsOf[part.key .. scope] = (basicsOf[part.key .. scope] or 0) + 1 end
    if here and Rowed(record) and not Registry.Dropped(key) and mod.adapter.HostAvailable(key) then
        local available = key:find("^bnetToast:") and Store.ToastRule(key) or Store.Row(key)
        Check(available, part.key .. ": no row for " .. key)
    end
    local label = mod.adapter.HostLabels[key]
    Check(type(label) == "string" and label ~= "", "no label for " .. key)
end)
for id, basics in pairs(basicsOf) do Check(basics <= 8, id .. " has " .. basics .. " basics") end
for _, scope in ipairs(Registry.Scopes()) do
    Check(Registry.Count(global, scope) <= 25, "the global part has " .. Registry.Count(global, scope) .. " rows on " .. scope)
    Check(#Registry.GroupsFor(global, scope) <= 4, "the global part has more than 4 groups on " .. scope)
end
-- Only the whole-skin row carries the engine switch on Style.
for _, part in ipairs(Registry.PartsFor("style")) do
    local switches = Registry.PresenceFor(part, "style")
    local expected = part == global and #switches == 1 and switches[1] == "skin:enabled"
        or part ~= global and #switches == 0
    Check(expected and not part.locked, part.key .. " has incorrect Style switches or a lock")
end
for _, key in ipairs({ "skin:theme.shellOpacity", "skin:theme.panelOpacity", "skin:theme.controlOpacity",
    "skin:theme.borderOpacity" }) do
    local reason = Registry.Dropped(key)
    Check(reason and not reason:find("%.lua"), "dropped without a user-facing reason: " .. key)
end

------------------------------------------------------------------ old ids and favourites
local OLD = { "frame_basic", "basic", "colors", "editor", "micro", "micro_load_conditions", "micro_details", "hud",
    "material", "shape", "fonts", "icons", "window_controls", "windows", "quests", "coverage", "addon_skins", "style",
    "addons", "notifications" }
for _, id in ipairs(OLD) do
    local part, group = Registry.LegacySection("suite_skin_" .. id)
    Check(part and group, "the old section suite_skin_" .. id .. " lands nowhere")
end
for _, id in ipairs({ "suite_qualityOfLife:suite_qualityOfLife_bnetToast_bnet_toast", "opt_colors:colors_suite_skin" }) do
    local part, group = Registry.LegacySection(id)
    Check(part and group, "the old link " .. id .. " lands nowhere")
end
Check(mod.adapter.TargetKey({ settingKey = "msufsuite.skin.theme.look" }) == "skin:theme.look", "an old favourite lost its key")
Check(mod.adapter.TargetKey({ settingKey = "msufsuite.bnetToast.scale" }) == "bnetToast:scale", "a toast favourite lost its key")

------------------------------------------------------------------ changed on a fresh profile
-- No key reads as changed on the factory profile ("Skin Suite windows" is off
-- in this world: Suite.Skin is not enabled here).
for _, entry in ipairs(mod.search.Entries()) do
    local key = entry.key
    if key ~= "skin:suiteEnabled" or Suite.Skin.enabled then
        Check(not mod.rows.Changed(key), "changed on a fresh profile: " .. key)
    end
end

------------------------------------------------------------------ search before the page
local rows, own = P.SkinSearchRows(), 0
for _, row in ipairs(rows) do if row.suiteModuleId == "skin" or row.suiteModuleId == "bnetToast" then own = own + 1 end end
Check(own >= #mod.search.Entries(), ("MSUF's search has %d Skinning rows for %d settings"):format(own, #mod.search.Entries()))
local found = {}
for _, row in ipairs(rows) do found[row.label or ""] = true end
for _, label in ipairs({ "Style preset", "Window outline", "Micro Bar", "Save setup as…", "Restore chat colors" }) do
    Check(found[P.Tr(label)], "MSUF's search misses " .. label)
end

------------------------------------------------------------------ inspector: every row revealable
Check(M.SelectPage(mod.page), "the Skinning page did not open")
mw:RunTimers(500)
local revealed = 0
EachKey(function(_, key)
    local record = Registry.Setting(key)
    if Registry.RowId(record, key) and not Registry.Dropped(key) then
        if Check(mod.nav.Reveal(key, { quiet = true }), "not revealable: " .. key) then revealed = revealed + 1 end
    end
end)

------------------------------------------------------------------ sidebar hits land
-- Every page button of the action table is in MSUF's search (the Colors chip
-- is no button); hits land through MSUF's real search target, focused.
local function Lands(target)
    local opened, _, focused = M.SearchBridge.OpenSearchTarget(mod.page, "", nil, nil, {}, target)
    return opened and focused
end
local buttons = {}
for _, row in ipairs(rows) do if row.kind == "button" then buttons[row.label] = buttons[row.label] or row end end
for _, action in ipairs(mod.spec.actions()) do
    local label = action[2] == "look.default" and (P.SkinningEditors.Restore(skin)) or P.Tr(action[3])
    if action[2] ~= "colors" and action[1] ~= "bnetToast" then Check(buttons[label], "MSUF's search misses the button " .. label) end
end
for _, label in ipairs({ "Reset window buttons", "Midnight Dark", "Reset Micro Bar to client default", "Replay opening",
    "Reset Blizzard window positions and sizes", "Addon skin status", "Find open addon windows" }) do
    local row = buttons[P.Tr(label)]
    Check(row and Lands(row), "a search hit did not land on " .. label)
end
-- The Data Texts "Micro Bar skin" link names the Micro Bar part's switch key.
Check(Lands(P.Meta(mod.page, "skin", "skins.microMenu", "setting", "suite_skin_micro")), "the Data Texts Micro Bar link did not land")
Check(mod.nav.Current and select(2, mod.nav.Current()) == "microBar", "the Data Texts Micro Bar link did not select the Micro Bar")

------------------------------------------------------------------ reset: one undo step
local changedKeys = {}
for _, key in ipairs({ "skin:theme.windowFocusDimming", "skin:theme.gradient", "skin:skins.settings", "skin:font.applyChat" }) do
    local row = Store.Row(key)
    row.set(not row.get())
    Check(mod.rows.Changed(key), "a toggled setting is not changed: " .. key)
    changedKeys[#changedKeys + 1] = key
end
local depth, steps, run = 0, 0, M.RunWithHistory
M.RunWithHistory = function(label, source, fn)
    if depth == 0 then steps = steps + 1 end
    depth = depth + 1
    local result = run(label, source, fn)
    depth = depth - 1
    return result
end
Check(mod.rows.Reset(changedKeys), "the reset did not run")
M.RunWithHistory = run
Check(steps == 1, ("one reset made %d undo steps"):format(steps))
for _, key in ipairs(changedKeys) do Check(not mod.rows.Changed(key), "the reset left " .. key) end
-- Retail: a Micro Bar moved off the look's panel spot resets its scale and
-- buttons per line to the Retail look's values (0.7 and 6), not the style's.
if not Suite.Client.isForever then
    local micro = skin.DB.icons.microMenu
    local panelX = micro.layoutX
    micro.layoutX, micro.scale, micro.buttonsPerLine = -100, 1, 4
    Check(mod.rows.Reset({ "skin:icons.microMenu.scale", "skin:icons.microMenu.buttonsPerLine" }), "the Micro Bar reset did not run")
    Check(micro.scale == 0.7 and micro.buttonsPerLine == 6,
        ("the Micro Bar reset wrote scale %s and %s per line"):format(tostring(micro.scale), tostring(micro.buttonsPerLine)))
    micro.layoutX = panelX
end

------------------------------------------------------------------ preview geometry
-- Geometry keys are edited in the preview: no row, never a slider. The window-button
-- glyphs (every cell, both clients), the Micro Bar and the Battle.net toast
-- have grips; the glyph offset is nudged with the arrow keys.
local ui = mod.nav.ui
Check(ui and ui.skinPreview, "the editor has no Skinning preview")
EachKey(function(_, key)
    local record = Registry.Setting(key)
    local row = Registry.PreviewEdited(record) and Store.Row(key)
    if row then Check(Registry.RowId(record, key) == nil, "a geometry key has a row in the inspector: " .. key) end
end)
local Meta = P.SkinningPreviewMeta.handles
local function Selects(key, handles)
    Check(mod.nav.Reveal(key, { quiet = true }), "not revealable: " .. key)
    local selected = ui.skinPreview.selected
    Check(handles:find(" " .. tostring(selected) .. " ", 1, true), key .. " selected " .. tostring(selected) .. " in the preview")
    return ui.grips and ui.grips.spec
end
local function Grip(key, handles, value, read)
    local spec = Selects(key, handles)
    if not Check(spec and spec.mode == "uniform", key .. " has no resize grips") then return nil end
    Check(ui.fieldBar and ui.fieldBar:IsShown(), key .. ": the preview shows no exact values")
    spec.write((spec.clamp(value)))
    Check(math.abs(read() - value) < 0.000001, key .. " was not written by its grip")
    return spec
end
if ui then
    local preview, actions = ui.skinPreview, skin.DB.icons.windowActions
    -- The window buttons: every cell has grips on its glyph, on both clients.
    Store.Row("skin:icons.windowActions.style").set("soft")
    Store.Row("skin:icons.windowActions.closeStyle").set("global")
    local spec = Grip("skin:icons.windowActions.glyphSize", " actionMinimize actionMaximize ", 15,
        function() return actions.glyphSize end)
    if spec then Check(spec.clamp(40) == 18 and spec.clamp(2) == 8, "the grip ignores the glyph size range") end
    Grip("skin:icons.windowActions.closeGlyphSize", " actionClose ", 12, function() return actions.closeGlyphSize end)
    for _, record in ipairs(preview.captions) do
        preview.links[record.cell]()
        Check(preview.selected == record.id and ui.grips.handle == record.glyph, record.id .. ": no grips on its glyph")
    end
    -- The glyph offset: arrow keys (and the drag's write) inside the cell.
    local kit = ui.glyphKit
    if Check(kit, "the window-button glyph cannot be dragged or nudged") then
        actions.glyphOffsetX, actions.glyphOffsetY = 0, 0
        kit:Select(preview.captions[1].glyph)
        Check(kit:Nudge(1, 0) and actions.glyphOffsetX == 1, "an arrow key did not nudge the glyph offset")
        Check(kit:Nudge(0, -2) and actions.glyphOffsetY == -2, "an arrow key did not nudge the glyph offset down")
        kit:Nudge(20, 0)
        Check(actions.glyphOffsetX <= 4, "the glyph offset left its range")
        -- A drag of the glyph (press, move, release) writes its offset once.
        local glyph, cursorX, cursorY = preview.captions[2].glyph, 100, 100
        local getCursor, buttonDown = env.GetCursorPosition, env.IsMouseButtonDown
        env.GetCursorPosition = function() return cursorX, cursorY end
        env.IsMouseButtonDown = function() return true end
        actions.glyphOffsetX, actions.glyphOffsetY = 0, 0
        glyph:GetScript("OnMouseDown")(glyph, "LeftButton")
        cursorX, cursorY = 103, 98
        local follow = glyph:GetScript("OnUpdate")
        if follow then follow(glyph) end
        glyph:GetScript("OnMouseUp")(glyph, "LeftButton")
        Check(actions.glyphOffsetX == 3 and actions.glyphOffsetY == -2,
            ("a glyph drag wrote %s, %s"):format(tostring(actions.glyphOffsetX), tostring(actions.glyphOffsetY)))
        env.GetCursorPosition, env.IsMouseButtonDown = getCursor, buttonDown
    end
    -- The Micro Bar sample: its scale, width, button and icon sizes are grips.
    skin.DB.skins.microMenu = true
    local micro = skin.DB.icons.microMenu
    micro.orientation = "horizontal"
    mod.nav.SelectPart("microBar")
    P.Refresh()
    preview.Paint()
    Check(preview.micro and preview.micro.bar:IsShown(), "the preview has no Micro Bar sample")
    Grip("skin:icons.microMenu.buttonSize", " microButton ", 30, function() return micro.buttonSize end)
    Grip("skin:icons.microMenu.iconSize", " microIcon ", 16, function() return micro.iconSize end)
    spec = Grip("skin:icons.microMenu.scale", " microBar ", 1.2, function() return micro.scale end)
    if Check(spec and spec.edges, "the Micro Bar has no width grip") then
        spec.edges.write((spec.edges.clamp(320)))
        Check(micro.layoutWidth == 320, "the width grip did not write the Micro Bar width")
    end
    -- The Battle.net toast sample (while this page hosts the toast).
    if Store.ToastHere() then
        P.Set("bnetToast", "enabled", true)
        mod.nav.SelectPart("bnetToast")
        P.Refresh()
        preview.Paint()
        Check(preview.toast and preview.toast.frame:IsShown(), "the preview has no Battle.net toast sample")
        Grip("bnetToast:scale", " toast ", 120, function() return P.Get("bnetToast", "scale") end)
    end
    -- Every element of the preview selects its part on a click; empty stage
    -- space selects the whole skin.
    for id, frame in pairs(preview.handles) do
        local link = preview.links[frame]
        if Check(link, id .. " has no click") and frame:IsVisible() then
            local scope = P.EditorRegistry.Scope(mod)
            local target = Registry.Part(Meta[id].part)
            local expected = target and Registry.HasScope(target.applies, scope) and target.key or mod.spec.global
            if id == "addonLook" then expected = preview.stagePart end
            link()
            Check(select(2, mod.nav.Current()) == expected, id .. ": a click did not select " .. expected)
        end
    end
    -- MSUF's sidebar hit on a size the preview edits selects its element.
    local hit
    for _, row in ipairs(rows) do
        if row.settingKey == "msufsuite.skin.icons.microMenu.buttonSize" then hit = row end
    end
    preview.Select("stage")
    Check(hit and Lands(hit) and preview.selected == "microButton", "a sidebar hit on Button size did not select its element")
    -- A part row under the pointer outlines its element in the preview.
    mod.adapter.Hover(ui, "microIcons", true)
    local edges = preview.handles.microIcon._suitePreviewSelectionEdges
    Check(edges and edges.selected == true, "hovering a part did not outline its element")
    mod.adapter.Hover(ui, "microIcons", false)
    -- Colors (owner rule 1): every setting whose store row is a color has the
    -- rule color = true, no row of its own, and the part's ::: picker holds
    -- exactly its colors with working get/set; a hit lands on the :::.
    local colors, flashed = 0, 0
    local flash = P.EditorChips.Flash
    P.EditorChips.Flash = function(inspector, id) if id == "colors" then flashed = flashed + 1 end return flash(inspector, id) end
    local owned = {}
    EachKey(function(part, key, scope)
        local row = Store.Row(key)
        local own = owned[part.key .. scope]
        if not own then own = { part = part, scope = scope } owned[part.key .. scope] = own end
        if row and row.kind == "color" and not Registry.Dropped(key) then
            colors, own[#own + 1] = colors + 1, row
            Check(Registry.Setting(key).color == true, "a skin color lacks the registry flag color: " .. key)
            Check(Registry.RowId(Registry.Setting(key), key) == nil, "a skin color has a row of its own: " .. key)
        elseif row then
            Check(not Registry.Setting(key).color, "a setting that is no color has the color flag: " .. key)
        end
    end)
    for _, own in pairs(owned) do
        local part = own.part
        if #own > 0 then
            local rules, _, targets = P.EditorChips.DefaultColors(mod, part, own.scope)
            local list = rules and targets and targets() or {}
            Check(#list == #own, ("%s: the ::: holds %d of its %d colors"):format(part.key, #list, #own))
            local target = list[1]
            if target then
                local r, g, b, a = target.get()
                target.set(0.25, 0.5, 0.75, 1)
                local nr, ng = own[1].get()
                Check(math.abs(nr - 0.25) < 0.01 and math.abs(ng - 0.5) < 0.01, part.key .. ": the ::: color did not write")
                target.set(r, g, b, a)
            end
        end
    end
    Check(colors >= 40, "only " .. colors .. " skin colors were found")
    local before = flashed
    Check(mod.nav.Reveal("skin:color.accent") and flashed == before + 1, "a skin color hit did not land on the :::")
    P.EditorChips.Flash = flash
end

if #failures > 0 then
    for index = 1, math.min(#failures, 60) do print("FAIL " .. failures[index]) end
    error(("%d failures"):format(#failures))
end
print(("ok skinning registry (%s): %d declared keys, %d parts, %d revealed"):format(flavor, count, #Registry.Parts(), revealed))
