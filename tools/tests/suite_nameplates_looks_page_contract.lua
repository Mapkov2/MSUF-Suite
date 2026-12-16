-- The All nameplates tab (NameplatesLooks.lua, NameplatesWorkspace.lua, NameplatesMultiPreview.lua,
-- NameplatesTopBar.lua) on the real host:
--   1. the first visit opens All nameplates: tabs All, Enemy, Neutral, Friendly, Friendly NPC; the look column and
--      every plate type at once, no parts list or settings; Layout at the edge, Reset and Copy only on a plate type;
--   2. the cards: Current look, MSUF Default, Modern Dark, Candies, MSUF Blizzard, Blizzard (setup presets read through
--      the preset reader; a layout the client lacks gives no card); a look writes appearance only;
--   3. every card applies as one undo step "All nameplates, Look: <card>", is marked, and undoes; Current look
--      brings back the first values;
--   4. every friendly tile applies as one undo step, is the only one marked, and undoes; own changes mark none;
--   5. the preview: seven labelled plates, a click opens that plate type's tab; "For all nameplates" opens the
--      Whole nameplate part; a jump leaves the tab;
--   6. the Layout orders (8.0 host): looks and preview never overlap, the preview stands first when the order
--      puts it first; narrow, the cards drop to one column inside the look column.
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

-- The setup presets are compact strings this world cannot decode (CBOR and Deflate are the client's): the two
-- layouts come as factory modules with a nameplate look of their own. The decode is the installer's path.
local layouts = {}
for _, layout in ipairs({ "modernDark", "blizzard" }) do
    local modules = Suite.Database.CreateFactoryProfile().suite.modules
    modules.nameplates = modules.nameplates or {}
    modules.nameplates.enemyLook, modules.nameplates.neutralLook = 3, 3
    modules.nameplates.enemyBorderEnabled = layout == "blizzard"
    layouts[layout] = modules
end
local layoutReads = 0
Suite.Presets.LayoutModules = function(layout)
    layoutReads = layoutReads + 1
    return layouts[layout]
end
-- Class Style on: a card's color batch clears it (Suite.lua StoreValues), Current look must bring it back.
assert(P.SetMany(ID, { enemyLook = 4, neutralLook = 4, friendlyLook = 4, friendlyNpcLook = 4, enemy = true, friendly = true,
    classStyle = true }))
Check(M.SelectPage("suite_nameplates"), "the Nameplates page did not open")
mw:RunTimers(1000)
-- The menu takes the Suite's undo baseline when it opens; this world opens no window.
assert(M.SyncExternalHistoryState(), "no undo baseline")
local Workspace, Looks, Multi = P.NameplatesWorkspace, P.NameplatesLooks, P.NameplatesMultiPreview
local ui = assert(Workspace.ui, "the Nameplates page has no workspace")
local preview = assert(ui.preview, "the workspace does not know its editor")
preview.body:SetSize(1300, 640)
preview:Layout()

-- 1. the first visit.
local tabs = {}
for _, button in ipairs(ui.selector.buttons or {}) do tabs[#tabs + 1] = button._msuf2Value end
Check(table.concat(tabs, " ") == "all enemy neutral friendly friendlyNpc", "the tabs are " .. table.concat(tabs, " "))
Check(Workspace.Tab() == "all" and preview.groupPreviewEnabled, "the first visit did not open All nameplates")
local page = assert(preview.looksPage, "All nameplates has no look column")
if not page.built then MenuWorld.FireScript(page.frame, "OnShow") end
page.frame.clip:SetWidth(page.frame:GetWidth())
page:Layout()
page:Refresh(true)
Check(page.frame:IsShown() and not preview.elementPanel:IsShown() and not preview.inspector:IsShown(),
    "All nameplates shows the parts list or the settings")
Check(not ui.copy:IsShown() and not ui.reset:IsShown() and select(2, ui.copyAnchor:GetPoint(1)) == ui.copyAnchor:GetParent(),
    "All nameplates shows Reset or Copy, or Layout is not at the edge")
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

-- 2. the cards and what they write.
local names = {}
for _, frame in ipairs(page.cards) do names[#names + 1] = frame.card.name end
Check(table.concat(names, ", ") == "Current look, MSUF Default, Modern Dark, Candies, MSUF Blizzard, Blizzard",
    "the cards are " .. table.concat(names, ", "))
-- Card pictures: the enemy with its cast and the neutral, drawn by the preview painters with the card's values.
-- (The world's securecallfunction calls straight through: a painter error fails this contract.)
page:Refresh(true)
for _, frame in ipairs(page.cards) do
    local scene = frame.picture.scene
    Check(scene and #scene.plates == 2 and scene.plates[1].sample.cell:IsShown() and scene.plates[2].editor.scope == "neutral",
        frame.card.name .. " has no picture of an enemy and a neutral")
end
-- The plates fill the picture of a card of the usual size (309 x 118).
page.cards[2].picture:SetSize(309, 118)
page:Refresh(true)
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
for _, key in ipairs(KEYS) do
    local section = rules[key].section or ""
    -- Class Style belongs to no plate type: the whole module's colors follow it.
    Check((key == "classStyle" or owners[look.keyFor(key)]) and not KEEP[section] and not section:match("Filter") and not key:match("Range")
        and not key:match("Clickbox") and not key:match("NamesOnly") and key ~= "friendlyNPCs",
        "a look writes " .. key .. " (" .. section .. ")")
    -- Appearance only: no position, size, part switch, visibility or timing.
    local size = key:match("Size$") and not key:match("BorderSize$") and not key:match("FrameSize$")
    Check(not (size or key:match("Offset") or key:match("%l[XY]$") or key:match("Width") or key:match("Height")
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

-- 5. the preview of every plate type, its clicks, the wide button, a jump.
local group = assert(preview.groupPreview, "All nameplates has no preview of every plate type")
Check(#group.samples == 7, "the preview shows " .. #group.samples .. " plates")
local labels = {}
for _, record in ipairs(group.samples) do labels[#labels + 1] = P.HM.GetControlLabel(record.button):GetText() end
Check(table.concat(labels, ", ") == "Enemy, your target, Enemy, Enemy, another mob, Enemy player, Neutral, Friendly, Friendly NPC",
    "the plate labels are " .. table.concat(labels, ", "))
Click(group.samples[5].hit)
Check(Workspace.Tab() == "neutral" and Workspace.Kind() == "neutral" and not preview.groupPreviewEnabled
    and preview.inspector:IsShown() and not page.frame:IsShown() and ui.reset:IsShown(), "a click on Neutral did not open its tab")
Workspace.Open("all")
Click(group.samples[7].button)
Check(Workspace.Tab() == "friendlyNpc", "a click on the Friendly NPC label did not open its tab")
Workspace.Open("all")
Click(page.wide)
Check(Workspace.Tab() == "friendlyNpc" and not preview.groupPreviewEnabled and preview.inspectedKey == nil,
    "For all nameplates did not open the Whole nameplate part")
-- Its size, font, distance and stacking apply to every plate type, its look to the one shown: "Applies to" says so.
local applies = preview.inspector.chip and preview.inspector.chip.text:GetText()
Check(applies == Tr("Applies to: %s plates, some settings to every type"):format(Tr("Friendly NPC")),
    "the Whole nameplate says it applies to " .. tostring(applies))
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
    for _, order in ipairs({ "right", "center", "first", "settingsPreviewParts", "previewPartsSettings", "previewSettingsParts" }) do
        local choose, open = nil, M.Widgets.OpenDropdown
        M.Widgets.OpenDropdown = function(_, _, _, callback) choose = callback end
        Click(ui.layoutButton)
        M.Widgets.OpenDropdown = open
        choose(order)
        -- The 8.0 host slides the columns without a layout: no preview:Layout() here.
        local step = preview.orderMotion and preview.orderMotion:GetScript("OnUpdate")
        if step then step(preview.orderMotion, 1) end
        local lx, cx = NoOverlap(order)
        local left = order == "previewPartsSettings" or order == "previewSettingsParts"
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
print(("ok Nameplates looks page (%s, %s): %d checks"):format(flavor,
    view and ui.layoutButton and "six Layout orders" or "host without Layout orders", checks))
