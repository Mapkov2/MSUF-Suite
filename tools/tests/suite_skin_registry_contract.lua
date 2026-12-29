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
env.LOSS_OF_CONTROL_DISPLAY_STUN, env.LOSS_OF_CONTROL_SECONDS = "Stunned", "seconds"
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
env.C_GameRules = { IsGameRuleActive = function() return false end, GetGameRuleAsFloat = function() return 0 end }
env.MicroMenu = false -- without the game's menu the Micro Bar sample draws every button of this client
-- The checklists refresh open windows. An empty quest pool must finish enumerating.
env.QuestFrameGreetingPanel = { titleButtonPool = { EnumerateActive = function() return next, {} end } }
env.C_EventUtils = { IsEventValid = function() return true end }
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

local failures = dofile(root .. "/tools/tests/suite_homes_support.lua").Check(P, ID)
assert(#failures == 0, table.concat(failures, "\n"))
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
-- The Micro menu now sits on Style. Only its row and the whole skin have switches.
for _, part in ipairs(Registry.PartsFor("style")) do
    local switches = Registry.PresenceFor(part, "style")
    local expected = part == global and #switches == 1 and switches[1] == "skin:enabled"
        or part.key == "microBar" and #switches == 1 and switches[1] == "skin:skins.microMenu"
        or part ~= global and part.key ~= "microBar" and #switches == 0
    Check(expected and not part.locked, part.key .. " has incorrect Style switches or a lock")
end
for _, key in ipairs({ "skin:theme.shellOpacity", "skin:theme.panelOpacity", "skin:theme.controlOpacity",
    "skin:theme.borderOpacity" }) do
    local record = Registry.Setting(key)
    Check(record and Rowed(record) and not Registry.Dropped(key) and Store.Row(key),
        "opacity slider is missing or still marked as dropped: " .. key)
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

------------------------------------------------------------------ UX12: skin switches, corners, glyph texts, Micro Bar
-- SO-08: whether a window, an addon or the Micro Bar is skinned sits in the group "Skin", never under "When shown".
local switches = 0
for _, scope in ipairs(Registry.Scopes()) do
    for _, part in ipairs(Registry.PartsFor(scope)) do
        for _, group in ipairs(Registry.GroupsFor(part, scope)) do
            for _, key in ipairs(Registry.SettingsFor(part, group, scope)) do
                if key:find("^skin:") and (Registry.Setting(key).presence or part.checklist == true) and not group.checklist then
                    switches = switches + 1
                    Check(group.id == "skin" and group.title == "Skin",
                        ("%s: the skin switch %s sits under %s"):format(part.key, key, tostring(group.title)))
                end
            end
        end
    end
end
Check(switches > 30, "only " .. switches .. " skin switches were found")
-- An addon part's switch is its parts-list row only; a switch-only addon's toggle says what it does.
local addonPart
for _, entry in ipairs(P.Suite.AddonSkinDefinitions) do
    local part = Registry.Part(P.SkinningRegistryData.AddonPart(entry.id) or "")
    addonPart = addonPart or part
    for _, key in ipairs(part and Registry.PresenceFor(part, "addons") or {}) do
        Check(Registry.Setting(key).noControl == true, part.key .. ": its switch has a second row in the inspector")
    end
end
for id, label in pairs({ spoken = "Skin Spoken", restedXP = "Skin RestedXP", aceGUI = "Skin addon windows made with Ace" }) do
    local key = "skin:addonSkins." .. id
    Check(mod.adapter.HostLabels[key] == label and Store.Row(key).label == label, key .. " is not labelled " .. label)
end
-- Auctionator only fills Blizzard's auction house window: it has a switch and no look of its own.
Check(Registry.PartOf("skin:addonSkins.auctionator").key == "addons" and not Registry.Setting("skin:addonSkins.looks.auctionator.nativeFont")
    and not Registry.Setting("skin:addonSkins.looks.auctionator.softerWindow"), "Auctionator offers looks that change nothing")
Check(Registry.Setting("skin:addonSkins.looks.highFidelityMap.nativeFont"), "an addon with windows of its own lost its looks")
-- Old links to the groups that were "When shown" land on the group that holds those settings now.
local formerShown = { skin_shown = "skin", window_shown = "look", menus_shown = "look", categories_shown = "skin",
    windows_shown = "skin", addons_shown = "skin", worldMap_shown = "skin", damageMeter_shown = "skin" }
if Check(addonPart, "no addon part was found") then formerShown[addonPart.key .. "_shown"] = "skin" end
for id, groupId in pairs(formerShown) do
    local _, group = Registry.LegacySection("suite_skin_" .. id)
    Check(group and group.id == groupId, "the old link suite_skin_" .. id .. " lands on " .. tostring(group and group.id))
end
-- SO-09: the general corner and outline rows come first, each exception under it with the text of what it overrides.
local position = {}
for index, key in ipairs(Registry.SettingsFor("window", "look", "style")) do position[key] = index end
local function Before(first, second) return position[first] and position[second] and position[first] < position[second] end
Check(Before("skin:geometry.radius", "skin:geometry.roundWindows") and Before("skin:geometry.roundWindows", "skin:geometry.windowRadius")
    and Before("skin:geometry.border", "skin:theme.windowOutline")
    and Before("skin:theme.windowOutline", "skin:theme.windowOutlineMatchTooltip"), "the corner and outline rows are out of order")
for key, code in pairs({ ["skin:geometry.roundWindows"] = "roundWindows", ["skin:theme.windowOutlineMatchTooltip"] = "matchTooltip" }) do
    Check(Registry.Setting(key).hint == code and Registry.Hint(code), key .. " does not say what it overrides")
end
-- SO-13: one condition text per window-button inspector: the glyph offsets (edited in the preview, their texts
-- show above the groups) carry none, and Line weight's text is not the glyph size's.
for _, key in ipairs({ "skin:icons.windowActions.glyphOffsetX", "skin:icons.windowActions.glyphOffsetY" }) do
    Check(Registry.Setting(key).hint == nil, key .. " repeats a condition text")
end
Check(Registry.Hint("anyGlyph") ~= Registry.Hint("actionGlyph"), "Line weight repeats the glyph size's condition text")
-- SO-10: the Micro Bar anchors are the 3x3 grid of the other pages, with N16 names and anchor texts; its X and Y have
-- no row in the list (the preview and Edit Mode set them).
for key, label in pairs({ ["skin:icons.microMenu.layoutPoint"] = "Anchor on the bar",
    ["skin:icons.microMenu.layoutRelativePoint"] = "Anchor on screen" }) do
    local row = Store.Row(key)
    Check(row and row.label == label and mod.adapter.HostLabels[key] == label, key .. " is not named " .. label)
    Check(row and P.AnchorGrid.Usable(row), key .. " is no 3x3 anchor grid")
    for _, item in ipairs(row and P.AnchorGrid.Values(row) or {}) do
        Check(item.text ~= item.value, key .. " shows the raw point " .. tostring(item.value))
    end
end
for _, key in ipairs({ "skin:icons.microMenu.layoutX", "skin:icons.microMenu.layoutY" }) do
    Check(Registry.RowId(Registry.Setting(key), key) == nil, key .. " has a row in the list")
end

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
for _, label in ipairs({ "Style", "Window outline", "Micro Bar", "Loss of control alerts", "Save setup as…", "Restore chat colors" }) do
    Check(found[P.Tr(label)], "MSUF's search misses " .. label)
end
-- SO-10: a hit on the Micro Bar position (no row in the list) says where it is set.
local positionHits = 0
for _, row in ipairs(rows) do
    if row.settingKey == "msufsuite.skin.icons.microMenu.layoutX" or row.settingKey == "msufsuite.skin.icons.microMenu.layoutY" then
        positionHits = positionHits + 1
        Check(row.help == P.Tr("Set in the preview or in Edit Mode."), "the Micro Bar position hit does not say where it is set")
    end
end
Check(positionHits == 2, ("MSUF's search has %d hits for the Micro Bar position"):format(positionHits))

------------------------------------------------------------------ inspector: every row revealable
-- Exercise both ownership states across the two client runs.
if flavor == "Forever" then P.S.Config("damageMeter").enabled = false end
do
    local key = Suite.DB.suite.globalLook
    assert(key == "cleanModern" and skin.DB.theme.look == key)
    -- For the no-op test use a profile that actually wears the palette on
    -- every module. Factory XP and plate colors can differ from its name.
    local saved = assert(P.CaptureHistoryState())
    assert(Suite.SuiteLooks.StyleProfile(Suite.DB, key, true))
    local plates = Suite.CopyValue(P.S.Config("nameplates"))
    assert(M.SyncExternalHistoryState())
    local steps = #M.historyUndo
    P.SkinningStore.Row("skin:theme.look").set(key)
    for field, value in pairs(plates) do
        assert(P.Get("nameplates", field) == value, "re-picking Clean Modern changed " .. field)
    end
    assert(#M.historyUndo == steps, "re-picking the factory look made an undo step")
    if flavor == "Mainline" then
        assert(skin.MicroMenuSkin.ApplyPreset("modern"))
        local micro, xp = skin.DB.icons.microMenu, P.Get("xpBar", "look")
        assert(micro.spacing == 5 and micro.padding == 5 and M.SyncExternalHistoryState())
        steps = #M.historyUndo
        P.SkinningStore.Row("skin:theme.look").set(key)
        assert(#M.historyUndo == steps and P.Get("xpBar", "look") == xp,
            "re-picking Clean Modern after Micro Bar alignment rewrote the factory look")
        for field, value in pairs(plates) do assert(P.Get("nameplates", field) == value, field) end
    end
    assert(P.RestoreHistoryState(saved) and M.SyncExternalHistoryState(), "failed to restore the initial setup")
end
assert(skin.Theme.SetGeometry("radius", 8))
Check(M.SelectPage(mod.page), "the Skinning page did not open")
mw:RunTimers(500)
assert(loadfile(root .. "/tools/tests/skin_page_cases.lua"))(P, mod, skin, M, mw, flavor)
assert(loadfile(root .. "/tools/tests/skin_color_focus_cases.lua"))(P, mod, skin, M, mw, MenuWorld)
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
    if action[2] ~= "colors" then Check(buttons[label], "MSUF's search misses the button " .. label) end
end
-- D2: no Move button in the page's search; "move micro bar" and "move toast" find the position, whose hit says
-- where it is set (Edit Mode moves the Micro Bar with either layout engine).
Check(not buttons[P.Tr("Move in Edit Mode")], "MSUF's search still offers the Skinning page's Move in Edit Mode")
local function Finds(settingKey, words)
    for _, row in ipairs(rows) do
        local keywords = type(row.keywords) == "table" and table.concat(row.keywords, " ") or row.keywords or ""
        for _, set in ipairs(row.keywordSets or {}) do keywords = keywords .. " " .. table.concat(set, " ") end
        local hay = ((row.label or "") .. " " .. keywords):lower()
        local all = row.settingKey == settingKey
        for word in words:gmatch("%S+") do all = all and hay:find(word, 1, true) ~= nil end
        if all then return row end
    end
end
local microHit = Finds("msufsuite.skin.icons.microMenu.layoutX", "move micro bar")
Check(microHit and microHit.help == P.Tr("Set in the preview or in Edit Mode."),
    "searching move micro bar misses the Micro Bar's position or does not say where it is set")
local toastHit = Finds("msufsuite.bnetToast.x", "move toast")
Check(toastHit and toastHit.help == P.Tr("Set in the preview or in Edit Mode."),
    "searching move toast misses the toast position or does not say where it is set")
for _, label in ipairs({ "Reset window buttons", "Midnight Dark", "Reset Micro Bar", "Replay opening",
    "Reset Blizzard window positions and sizes", "Addon skin status", "Find open addon windows" }) do
    local row = buttons[P.Tr(label)]
    Check(row and Lands(row), "a search hit did not land on " .. label)
end
-- The Data Texts "Micro Bar skin" link names the Micro Bar part's switch key.
Check(Lands(P.Meta(mod.page, "skin", "skins.microMenu", "setting", "suite_skin_micro")), "the Data Texts Micro Bar link did not land")
Check(mod.nav.Current and select(2, mod.nav.Current()) == "microBar", "the Data Texts Micro Bar link did not select the Micro Bar")
-- A saved favourite of a former Auctionator look opens its switch.
local formerLook = P.Meta(mod.page, "skin", "addonSkins.looks.auctionator.nativeFont", "setting", "suite_skin_addonAuctionator_look")
Check(Lands(formerLook) and select(2, mod.nav.Current()) == "addons", "a saved link to an Auctionator look did not open its switch")

------------------------------------------------------------------ UX12: a reset of more than one setting asks first
-- SO-11 / N10: "Reset style" names what is replaced and waits for "Reset" / "Cancel" before it applies the style.
local confirm, asked = P.Confirm, nil
P.Confirm = function(_, text, accept, yes, no) asked = { text = text, accept = accept, yes = yes, no = no } end
local applyLook, applied = skin.Theme.ApplyLook, 0
skin.Theme.ApplyLook = function(...) applied = applied + 1 return applyLook(...) end
local restoreLabel, restore = P.SkinningEditors.Restore(skin)
restore()
Check(restoreLabel == "Reset style" and asked and applied == 0, "Reset style ran before the player answered")
Check(asked and asked.yes == "Reset" and asked.no == "Cancel" and asked.text:find("?", 1, true),
    "Reset style asks without a question or without the Reset / Cancel buttons")
if asked then asked.accept() end
Check(applied == 1, "the answered Reset style did not apply the style once")
skin.Theme.ApplyLook, P.Confirm = applyLook, confirm

------------------------------------------------------------------ UX12: a reset keeps the style it returns to
-- SO-12: a changed corner radius detaches the style ("Custom"); its reset brings every value back, so the Style
-- dropdown shows the style again.
local theme, styleRow = skin.DB.theme, Store.Row("skin:theme.look")
local style, otherRadius = theme.look, nil
for _, value in ipairs(skin.GeometryRadii) do
    if value ~= skin.DB.geometry.radius then otherRadius = otherRadius or value end
end
Check(style ~= "custom", "the profile wears no style before the corner radius test")
Store.Row("skin:geometry.radius").set(otherRadius)
Check(theme.look == "custom", "a changed corner radius kept the style " .. tostring(theme.look))
Check(mod.rows.Reset({ "skin:geometry.radius" }), "the corner radius reset did not run")
Check(styleRow.get() == style, ("after the corner radius reset the Style dropdown shows %s, not %s"):format(
    tostring(styleRow.get()), tostring(style)))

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
-- Settings the factory profile leaves unset reset to the value their row shows then; a factory
-- profile that sets them wins.
for key, edit in pairs({ ["skin:theme.windowAnimations"] = "extended", ["skin:theme.readableValues"] = true }) do
    local row, path = Store.Row(key), key:match("^skin:theme%.(.+)$")
    skin.DB.theme[path] = nil
    local default = row.get()
    row.set(edit)
    Check(row.get() == edit and mod.rows.Changed(key), "an edited setting has no changed mark: " .. key)
    Check(mod.rows.Reset({ key }) and row.get() == default and not mod.rows.Changed(key),
        ("the reset of %s left %s, not %s"):format(key, tostring(row.get()), tostring(default)))
end
local Default = P.SkinPageKit.SkinDefault
Check(Default({ theme = { menuAnimations = false } }, "theme.windowAnimations") == "off"
    and Default({ theme = { windowAnimations = "extended", menuAnimations = false } }, "theme.windowAnimations") == "extended"
    and Default({ theme = { readableValues = true } }, "theme.readableValues") == true, "a factory choice was ignored")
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
-- D2: the preview toolbar has no Move button; the host toolbar's Edit Mode Off/On is the one way in.
local toolbar = ui and ui.skinToolbar
Check(toolbar and toolbar.actions.moveMicro == nil and toolbar.actions.moveToast == nil,
    "the Skinning preview toolbar still has its own Move in Edit Mode")
-- A dimming switch shows what it dims for its own change; the next change shows the picked sample again. The Sample menu
-- names that state, and none once an edit brought a minimized window back.
do
    local preview, sample = ui.skinPreview, toolbar.spec.sample
    methods.LockHighlight = methods.LockHighlight or function() end
    methods.UnlockHighlight = methods.UnlockHighlight or function() end
    MenuWorld.FireScript(preview.section, "OnShow")
    local dimming = skin.DB.theme
    local function Edit(key, value)
        assert(skin.Theme.SetAppearance(key, value) ~= false, key)
    end
    local function State(when, inactive, dropdown, name)
        Check(preview.focusVeil:IsShown() == inactive and preview.menu:IsShown() == dropdown and sample.get() == name,
            ("%s: dimmed %s, dropdown %s, the Sample menu says %s"):format(when, tostring(preview.focusVeil:IsShown()),
                tostring(preview.menu:IsShown()), tostring(sample.get())))
    end
    preview.SetSample("active")
    State("active window", false, false, nil)
    for _, key in ipairs({ "windowFocusDimming", "dropdownDimming" }) do
        local inactive = key == "windowFocusDimming"
        local name = inactive and "inactive" or "dropdown"
        Edit(key, false)
        Edit(key, true)
        State(key .. " on", inactive, not inactive, name)
        Edit("materialDepth", dimming.materialDepth == .5 and .6 or .5)
        State("an edit after " .. key, false, false, nil)
        -- A state the player picked stays through the switch and the edit after it.
        preview.SetSample(name)
        Edit(key, false)
        Edit(key, true)
        Edit("materialDepth", dimming.materialDepth == .5 and .6 or .5)
        State(name .. " picked, then " .. key .. " and an edit", inactive, not inactive, name)
        preview.SetSample("active")
    end
    preview.SetSample("minimized")
    State("minimized", false, false, "minimized")
    Edit("materialDepth", dimming.materialDepth == .5 and .6 or .5)
    Check(preview.panel:IsShown(), "an edit left the sample minimized")
    State("an edit of the minimized sample", false, false, nil)
    Edit("dropdownDimming", false)
    Edit("dropdownDimming", true)
    MenuWorld.FireScript(preview.menu, "OnClick", "RightButton")
    State("the demonstrated dropdown closed by a click", false, false, nil)
    MenuWorld.FireScript(preview.search, "OnClick", "RightButton")
    Edit("materialDepth", dimming.materialDepth == .5 and .6 or .5)
    State("a dropdown opened by a click, then an edit", false, true, nil)
    preview.SetSample("active")
end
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
        -- Cursor coordinates are screen pixels, offsets are units in the fitted preview.
        local scale = glyph:GetEffectiveScale()
        cursorX, cursorY = cursorX + 3 * scale, cursorY - 2 * scale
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
        -- An automatic width starts from the live bar's own width: a drag outward never shrinks the bar.
        local grips, cursorX, count = ui.grips, 100, skin.MicroMenuMaxButtonsPerLine
        local getCursor, buttonDown = env.GetCursorPosition, env.IsMouseButtonDown
        env.GetCursorPosition, env.IsMouseButtonDown = function() return cursorX, 100 end, function() return true end
        micro.buttonsPerLine, micro.spacing, micro.padding, micro.scale = count, -2, 6, 1
        for _, look in ipairs({ { "theme", "line", 0 }, { "forever", "bold", 48 } }) do
            micro.barMaterial, micro.iconStyle, micro.layoutWidth = look[1], look[2], 0
            P.Refresh()
            preview.Paint()
            grips:Attach(preview.micro.bar)
            local grip
            for _, candidate in ipairs(grips.grips) do
                if candidate.gx == 1 and candidate.gy == .5 then grip = candidate end
            end
            cursorX = 100
            grips:Begin(grip, "LeftButton")
            cursorX = 100 + 20 * preview.micro.bar:GetEffectiveScale()
            grips:Update()
            grips:Finish(true)
            local live = 32 * count - 2 * (count - 1) + 12 + look[3]
            Check(math.abs(micro.layoutWidth - live - 20) <= 1, ("%s: a drag of 20 outward made a bar %d wide %s wide")
                :format(look[1], live, tostring(micro.layoutWidth)))
        end
        env.GetCursorPosition, env.IsMouseButtonDown = getCursor, buttonDown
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
            local expected = Meta[id].part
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
    -- Every skin color now lives in its section, with the original profile-aware color target.
    local colors = 0
    local owned = {}
    EachKey(function(part, key, scope)
        local row = Store.Row(key)
        local own = owned[part.key .. scope]
        if not own then own = { part = part, scope = scope } owned[part.key .. scope] = own end
        if row and row.kind == "color" and not Registry.Dropped(key) then
            colors, own[#own + 1] = colors + 1, row
            Check(Registry.Setting(key).color == true, "a skin color lacks the registry flag color: " .. key)
            Check(mod.nav.Reveal(key, { quiet = true }), "a color hit did not open its section: " .. key)
            local panel = mod.allSettings.Current(ui)
            local built = panel and panel.rowByKey[key]
            -- A palette color also has its Class color switch beside it.
            local widgets = skin.Defaults.theme.colors[key:match("^skin:color%.(.+)$") or ""] and 2 or 1
            Check(built and built.frame:IsVisible() and #built.widgets == widgets, "a color has no single visible row: " .. key)
        elseif row then
            Check(not Registry.Setting(key).color, "a setting that is no color has the color flag: " .. key)
        end
    end)
    for _, own in pairs(owned) do
        local part = own.part
        if #own > 0 then
            local rules, _, targets = P.EditorChips.DefaultColors(mod, part, own.scope)
            local list = rules and targets and targets() or {}
            Check(#list == #own, ("%s: the color provider holds %d of its %d colors"):format(part.key, #list, #own))
            local target = list[1]
            if target then
                local r, g, b, a = target.get()
                target.set(0.25, 0.5, 0.75, 1)
                local nr, ng = own[1].get()
                Check(math.abs(nr - 0.25) < 0.01 and math.abs(ng - 0.5) < 0.01, part.key .. ": the color provider did not write")
                target.set(r, g, b, a)
            end
        end
    end
    Check(colors >= 40, "only " .. colors .. " skin colors were found")
    Check(mod.nav.Reveal("skin:color.accent"), "a skin color hit did not open the Accent section")
    local accent = mod.allSettings.Current(ui).rowByKey["skin:color.accent"]
    Check(accent and accent.frame:IsVisible(), "the Accent color is hidden")
    local swatch = assert(accent.widgets[1])
    local accentRow = Store.Row("skin:color.accent")
    local r, g, b, alpha = accentRow.get()
    swatch._msuf2OnColorChanged(.23, .42, .61, .8)
    local red, green, blue, opacity = accentRow.get()
    Check(math.abs(red - .23) < .01 and math.abs(green - .42) < .01 and math.abs(blue - .61) < .01
        and opacity and math.abs(opacity - .8) < .01, "inline color did not retain opacity")
    accentRow.set(r, g, b, alpha)

    Store.Row("skin:theme.look").set("cleanModern")
    skin.DB.menuEdits = nil
    assert(skin.DB.theme.look == "cleanModern" and M.SyncExternalHistoryState())
    local palette, steps, original = skin.DB.theme.preset, #M.historyUndo, { accentRow.get() }
    local open, owner = M.Widgets.OpenColorContextPicker
    M.Widgets.OpenColorContextPicker = function(_, owners) owner = owners[1] end
    swatch:GetScript("OnClick")(swatch, "LeftButton")
    M.Widgets.OpenColorContextPicker = open
    M.RunWithHistory("Accent", "suite:skin.color.accent", function()
        local saved = owner._msuf2CaptureColorState and owner:_msuf2CaptureColorState()
        owner._msuf2OnColorChanged(.23, .42, .61, .8)
        assert(skin.DB.menuEdits["color.accent"])
        if saved then owner:_msuf2RestoreColorState(saved) else owner._msuf2OnColorChanged(unpack(original)) end
        return true
    end)
    Check(skin.DB.theme.look == "cleanModern" and skin.DB.theme.preset == palette and skin.DB.menuEdits == nil
        and #M.historyUndo == steps and accentRow.get() == original[1], "inline Accent Cancel changed the look or history")
end

do
    skin.DB.menuEdits = nil
    assert(M.SyncExternalHistoryState())
    assert(P.Set("chat", "copyMessages", not P.Get("chat", "copyMessages")) and M.Undo())
    assert(M.SyncExternalHistoryState())
    local steps = #M.historyUndo
    local row = P.SkinPageKit.SkinColorRow(skin, "blizzardYellow", "System messages")
    local target = P.SkinColorTarget(skin, row, row.id)
    M.RunWithHistory("System messages", "suite:skin.color.blizzardYellow", function()
        local saved = target.captureState()
        target.set(.2, .4, .6, 1)
        assert(skin.DB.menuEdits["color.blizzardYellow"])
        target.restoreState(saved)
        return true
    end)
    assert(#M.historyUndo == steps and skin.DB.menuEdits == nil and M.Redo(), "first Chat color Cancel changed history")
end
-- Show Micro Bar "Never": every other Micro Bar row is inert, the visibility row and the presence switch stay usable.
do
    local micro = skin.DB.icons.microMenu
    local saved = micro.visibility
    micro.visibility = "never"
    for _, key in ipairs({ "layoutPoint", "layoutX", "orientation", "loadHideInCombat", "buttonSize" }) do
        local row = Store.Row("skin:icons.microMenu." .. key)
        Check(row and row.unavailable and row.unavailable() ~= nil, key .. " stays usable while Show Micro Bar is Never")
    end
    for _, key in ipairs({ "skin:icons.microMenu.visibility", "skin:skins.microMenu" }) do
        local row = Store.Row(key)
        Check(row and not (row.unavailable and row.unavailable()), key .. " is locked while Show Micro Bar is Never")
    end
    micro.visibility = "always"
    Check(Store.Row("skin:icons.microMenu.layoutX").unavailable() == nil, "layoutX stays locked after Never")
    micro.visibility = saved
end
-- The hidden Edit Mode alert has to be ready before the first CC in combat.
do
    local hud, key = skin.SemanticHUD, "skin:hud.lossOfControl"
    local frame = env.CreateFrame("Frame", nil, env.UIParent)
    env.LossOfControlFrame = frame
    frame:SetSize(256, 58)
    frame:Hide()
    for _, name in ipairs({ "blackBg", "RedLineTop", "RedLineBottom", "Icon" }) do
        frame[name] = frame:CreateTexture()
    end
    frame.blackBg:SetAlpha(.6)
    frame.Icon:SetSize(48, 48)
    frame.Icon:SetTexture(135860)
    frame.AbilityName = frame:CreateFontString()
    frame.TimeLeft = env.CreateFrame("Frame", nil, frame)
    frame.TimeLeft.NumberText, frame.TimeLeft.SecondsText = frame.TimeLeft:CreateFontString(), frame.TimeLeft:CreateFontString()
    for _, label in ipairs({ frame.AbilityName, frame.TimeLeft.NumberText, frame.TimeLeft.SecondsText }) do
        label:SetTextColor(.8, .7, .6, 1)
    end
    frame.AbilityName:SetText("Stunned")
    frame.TimeLeft.NumberText:SetText("4.2")
    frame.TimeLeft.NumberText:SetPoint("LEFT", frame.TimeLeft, "LEFT", 0, 0)
    frame.TimeLeft.SecondsText:SetPoint("LEFT", frame.TimeLeft, "CENTER", -64, 0)
    local function Untouched() error("alert skin accessed Blizzard timing or animation") end
    frame.Cooldown, frame.Anim = setmetatable({}, { __index = Untouched }), setmetatable({}, { __index = Untouched })
    skin.DB.skinCategories.hud = true
    local owns = skin.SuiteOwnership.Owns
    skin.SuiteOwnership.Owns = function(surface) return surface == "cooldownViewers" or owns(surface) end
    assert(skin.Cosmetics.Fade(frame.RedLineTop, "other"))
    hud.Apply()
    assert(not skin.Registry.GetSurface(frame) and frame.blackBg:GetAlpha() == .6 and frame.RedLineBottom:GetAlpha() == 1,
        "a foreign decoration owner left a partial alert skin")
    skin.Cosmetics.RestoreOwner("other")
    assert(hud.Apply())
    local surface, border = skin.Registry.GetSurface(frame), skin.IconSkin.GetState(frame)
    assert(surface and surface.visible and not surface.motion and border and border.enabled and border.icon == frame.Icon
        and frame.blackBg:GetAlpha() == 0 and frame.RedLineTop:GetAlpha() == 0 and frame.RedLineBottom:GetAlpha() == 0,
        "Loss of Control did not replace the alert art and style its icon")
    local row = assert(Store.Row(key))
    assert(row.get() and Registry.PartOf(key).key == "lossOfControl" and row.settingKey == "msufsuite.skin.hud.lossOfControl")
    local hit
    for _, result in ipairs(rows) do if result.settingKey == row.settingKey then hit = result end end
    assert(hit and hit.sectionId == "suite_skin_lossOfControl_skin")
    local saved = {}
    for k, v in pairs(hit) do saved[k] = v end
    saved.sectionId = "suite_skin_windows_skin"
    for _, target in ipairs({ hit, saved }) do
        local opened, _, focused = M.SearchBridge.OpenSearchTarget(mod.page, "", nil, nil, {}, target)
        assert(opened and focused and ui.skinPreview.stage == "lossOfControl")
    end
    local preview, edit = ui.skinPreview.lossOfControl, assert(Suite.API.GetLossOfControlPreview())
    assert(preview:IsShown() and preview:GetWidth() == 256 and preview:GetHeight() == 58
        and preview ~= edit and edit ~= frame and not edit:IsShown() and not frame:IsShown())
    for _, sample in ipairs({ preview, edit }) do
        assert(skin.Registry.GetSurface(sample).visible and skin.IconSkin.GetState(sample).icon:GetTexture() == 135860)
    end
    local paths = {}
    local function Set(option, value)
        local path = "skin:controlAlert." .. option
        local control = assert(Store.Row(path), path)
        assert(Registry.PartOf(path).key == "lossOfControl")
        control.set(value)
        assert(control.get() == value, option)
    end
    for option in pairs(skin.Defaults.controlAlert) do
        local path = "skin:controlAlert." .. option
        paths[#paths + 1] = path
        assert(mod.nav.Reveal(path, { quiet = true }) and ui.skinPreview.stage == "lossOfControl", path)
    end
    for _, look in ipairs(skin.AlertChoices.look) do
        Set("look", look)
        for _, target in ipairs({ frame, preview, edit }) do
            local spec = skin.Registry.GetSurface(target).spec
            assert(spec.fillVisible == (look ~= "minimal") and spec.motion == false, look)
            if look == "minimal" then assert(spec.border == 0) end
            if look == "success" then assert(target.AbilityName:GetTextColor() == skin.Theme.GetColor("success")) end
        end
    end
    local function Sizes(target, icon, label, clock)
        local texture = target.Icon
        assert(math.abs(texture:GetWidth() * texture:GetScale() - icon) < .01 and texture:GetHeight() == texture:GetWidth())
        assert(math.abs(target.AbilityName:GetScale() * 22 - label) < .01)
        assert(math.abs(target.TimeLeft:GetScale() * 20 - clock) < .01)
    end
    for _, values in ipairs({ { 20, 12, 10 }, { 52, 26, 24 }, { 34, 24, 14 } }) do
        Set("iconSize", values[1])
        Set("fontSize", values[2])
        Set("countdownSize", values[3])
        for _, target in ipairs({ frame, preview, edit }) do Sizes(target, unpack(values)) end
    end
    for _, target in ipairs({ frame, preview, edit }) do
        local time = target.TimeLeft
        local point, parent, side, x, y = time.NumberText:GetPoint(1)
        assert(point == "LEFT" and parent == target.AbilityName and side == "LEFT" and x == 0)
        assert(math.abs(y * 14 / 20 + 11 * 24 / 22 + 12 * 14 / 20) < .001)
        local _, number, edge = time.SecondsText:GetPoint(1)
        assert(number == time.NumberText and edge == "RIGHT")
    end
    for _, scale in ipairs({ .5, 2, 1 }) do
        frame:SetScale(scale)
        assert(Suite.API.GetLossOfControlPreview():GetScale() == scale)
    end
    assert(hud.SetLossOfControlEnabled(false))
    local _, clock = frame.TimeLeft.NumberText:GetPoint(1)
    local _, unit, side, dx = frame.TimeLeft.SecondsText:GetPoint(1)
    assert(clock == frame.TimeLeft and unit == clock and side == "CENTER" and dx == -64)
    Sizes(frame, 48, 22, 20)
    assert(hud.SetLossOfControlEnabled(true))
    Sizes(frame, 34, 24, 14)
    Set("look", "accent")
    Set("border", "bold")
    Set("shape", "square")
    Set("opacity", 45)
    Set("glow", true)
    Set("iconBorder", false)
    Set("label", "warning")
    Set("countdown", "accentBright")
    for _, target in ipairs({ frame, preview, edit }) do
        local spec = skin.Registry.GetSurface(target).spec
        assert(spec.border == 2 and spec.shape == "square" and select(4, spec.resolveFill(spec)) == .45)
        assert(target.RedLineTop:GetAlpha() == 1 and target.RedLineBottom:GetAlpha() == 1 and target.blackBg:GetAlpha() == 0)
        assert(not skin.IconSkin.GetState(target).enabled)
        assert(target.AbilityName:GetTextColor() == skin.Theme.GetColor("warning"))
        assert(target.TimeLeft.NumberText:GetTextColor() == skin.Theme.GetColor("accentBright"))
    end
    assert(mod.rows.Reset(paths))
    for _, target in ipairs({ frame, preview, edit }) do Sizes(target, 48, 22, 20) end
    assert(surface.spec.resolveFill == nil and surface.spec.border == nil and surface.spec.shape == nil)
    assert(frame.RedLineTop:GetAlpha() == 0 and border.enabled and skin.IconSkin.GetState(preview).enabled)
    local normalized = skin.Database.Normalize({ controlAlert = { opacity = 113, label = "bad", iconBorder = false,
        iconSize = 100, fontSize = -3, countdownSize = 15.8 } })
    assert(normalized.controlAlert.iconSize == 52 and normalized.controlAlert.fontSize == 12
        and normalized.controlAlert.countdownSize == 16)
    assert(normalized.controlAlert.opacity == 100 and normalized.controlAlert.label == "default"
        and normalized.controlAlert.iconBorder == false and normalized.controlAlert.look == "theme")
    local combat, api = Suite.InCombat, env.MSUF_EditModeAPI
    local entered
    env.MSUF_EditModeAPI = { EnterEditMode = function(owner, id) entered = owner .. "." .. id return true end }
    assert(not hud.CanMoveAlert() and not hud.EnterAlertEditMode() and not entered)
    local mock, refreshes = env.MSUF_EditModeAPI, 0
    mock.GetElementCapabilities = function() return { available = hud.AlertActive(), drag = true } end
    mock.IsActive = function() return true end
    mock.RefreshOwner = function(owner)
        assert(owner == "MSUF.Blizzard")
        refreshes = refreshes + 1
    end
    assert(hud.EnterAlertEditMode() and entered == "MSUF.Blizzard.lossOfControl")
    assert(hud.SetLossOfControlEnabled(false) and not hud.CanMoveAlert())
    assert(hud.SetLossOfControlEnabled(true) and hud.CanMoveAlert() and refreshes == 2)
    env.MSUF_EditModeAPI = api
    Suite.InCombat = function() return true end
    assert(not hud.SetAlertOption("iconSize", 28) and skin.DB.controlAlert.iconSize == 48)
    assert(not hud.SetAlertOption("look", "minimal") and skin.DB.controlAlert.look == "theme")
    assert(not hud.EnterAlertEditMode() and not hud.SetLossOfControlEnabled(false) and row.get() and surface.visible and border.enabled)
    Suite.InCombat = combat
    assert(skin.Theme.SetColor("danger", .23, .42, .61, 1))
    skin.Registry.FlushStartupLayout()
    assert(math.abs(frame.AbilityName:GetTextColor() - .23) < .01, "the alert did not follow the danger color")
    assert(frame.TimeLeft.NumberText:GetTextColor() == skin.Theme.GetColor("text")
        and frame.TimeLeft.SecondsText:GetTextColor() == skin.Theme.GetColor("text"))
    edit:Show()
    row.set(false)
    ui.skinPreview.Paint()
    assert(not edit:IsShown() and not preview:IsShown() and not Suite.API.GetLossOfControlPreview() and not hud.EnterAlertEditMode())
    assert(not row.get() and not surface.visible and not border.enabled and frame.blackBg:GetAlpha() == .6
        and frame.RedLineTop:GetAlpha() == 1 and frame.RedLineBottom:GetAlpha() == 1
        and frame.AbilityName:GetTextColor() == .8 and frame.TimeLeft.NumberText:GetTextColor() == .8,
        "the individual switch did not restore Blizzard's alert")
    assert(mod.rows.Reset({ key }) and row.get() and surface.visible and border.enabled
        and skin.IconSkin.GetState(frame) == border and skin.Registry.GetSurface(frame) == surface)
    ui.skinPreview.Paint()
    assert(preview:IsShown() and Suite.API.GetLossOfControlPreview() == edit and not edit:IsShown())
    skin.DB.skinCategories.hud = false
    hud.Apply()
    assert(not surface.visible and not border.enabled and frame.RedLineTop:GetAlpha() == 1 and not Suite.API.GetLossOfControlPreview())
    skin.DB.skinCategories.hud = true
    hud.Apply()
    assert(surface.visible and border.enabled)
    Set("fontSize", 16)
    frame.AbilityName:SetScale(.9)
    frame.AbilityName:SetTextColor(.5, .4, .3, 1)
    hud.Disable()
    assert(math.abs(frame.AbilityName:GetScale() - .9) < .001, "disable overwrote a newer label scale")
    assert(not surface.visible and not border.enabled and frame.RedLineBottom:GetAlpha() == 1
        and frame.AbilityName:GetTextColor() == .5, "disable overwrote a newer text color")
    assert(not frame:IsShown() and frame.AbilityName:GetText() == "Stunned"
        and frame.TimeLeft.NumberText:GetText() == "4.2" and frame.Icon:GetTexture() == 135860)
    skin.SuiteOwnership.Owns = owns
end
if #failures > 0 then
    for index = 1, math.min(#failures, 60) do print("FAIL " .. failures[index]) end
    error(("%d failures"):format(#failures))
end
print(("ok skinning registry (%s): %d declared keys, %d parts, %d revealed"):format(flavor, count, #Registry.Parts(), revealed))
