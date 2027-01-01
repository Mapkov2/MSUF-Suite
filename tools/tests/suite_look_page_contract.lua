-- The generic look page (MSUF_Suite_Options/Menu/LookPage.lua, LOOKS-SEAM.md) on the real Suite controller:
--   1. Current look first and marked before a pick; a page without looks has no cards;
--   2. every card applies its values as one undo step "<scope>, Look: <card>", is marked, and undoes;
--   3. Current look brings back exactly what the keys held before the first pick;
--   4. a tile writes its values as one undo step and is marked while they hold;
--   5. chips and switch cards switch their one setting, a mixed chip is drawn as mixed and turns on, a switch
--      card's picture opens its thing;
--   6. combat refuses every click; card columns follow the width (3, 2, 1), nothing leaves the column;
--   7. Place: the look column takes the room of the list and settings, the preview stands first when the
--      order puts it first.
local root, mode = assert(arg[1]):gsub("\\", "/"), arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))({ nativeUnitInputs = true })
arg[4] = mode
local env, M, P = F.env, F.M, F.P
local checks = 0
local function Check(ok, message)
    checks = checks + 1
    assert(ok, message)
end
assert(P.LoadEditors(), "the editor content did not load")
-- The menu takes the Suite's undo baseline when it opens; this world opens no menu.
assert(M.SyncExternalHistoryState(), "no undo baseline")
local Page, Tr = assert(P.LookPage, "LookPage.lua is not in the editor content"), P.Tr
local methods = F.world.widgets.Methods
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
-- The simulated host does not run OnShow on Show.
local function Show(page)
    page.frame:Show()
    if not page.built then F.MenuWorld.FireScript(page.frame, "OnShow") end
end

-- A real look of the catalog: the enemy plate look and every visual setting it governs.
local ID = "nameplates"
local look = P.catalog[ID].look
local KEYS = { "enemyLook" }
for key in pairs(look.visualKeys) do
    if key ~= "enemyLook" and look.keyFor(key) == "enemyLook" then KEYS[#KEYS + 1] = key end
end
table.sort(KEYS)
local function Values(choice)
    local preset = look.presets[choice]
    if not preset then return nil end
    local values = { enemyLook = choice }
    for _, key in ipairs(KEYS) do
        local value = preset[key]
        if value == nil then value = P.catalog[ID].rules[key].default end
        values[key] = value
    end
    return values
end
local BOOL = "friendlyNpcPlateNameTypeColor"
assert(type(P.Get(ID, BOOL)) == "boolean", "no on/off setting for the chips")
local painted, opened = {}, 0
local switchOn, every = true, "mixed"
local spec = {
    id = ID, page = "suite_nameplates", scope = "Enemy", title = "Pick a look", caption = "Test", columns = 3,
    looks = { { key = 4, name = "MSUF Default" }, { key = 1, name = "Candies" }, { key = 2, name = "Blizzard" },
        { key = 99, name = "Missing" } },
    keys = function() return KEYS end,
    values = Values,
    paint = function(card, _, values) painted[card.key] = values or "live" end,
    rows = {
        { kind = "tiles", title = "Friendly", items = { { key = "on", name = "On", values = { [BOOL] = true } },
            { key = "off", name = "Off", values = { [BOOL] = false } },
            { key = "never", name = "Never", values = { [BOOL] = true }, available = function() return false end } } },
        { kind = "chips", title = "Handy extras", items = { { key = BOOL, name = "Chip" },
            { name = "On every button", get = function() return every end, set = function(on) every = on end } } },
        { kind = "switches", items = { { name = "Switch", get = function() return switchOn end,
            set = function(on) switchOn = on end, open = function() opened = opened + 1 end } } },
    },
    wide = { title = "For all", caption = "size", click = function() opened = opened + 10 end },
}
local parent = env.CreateFrame("Frame", nil, env.UIParent)
parent:SetSize(900, 700)
-- Opening on a named palette must not let the baseline hide it, even after Undo.
do
    P.S.Config("dataTexts").enabled = true
    assert(M.SelectPage("suite_dataTexts"))
    F.mw:RunTimers(1000)
    local ui = P.EditorRegistry.Module("dataTexts").nav.ui
    ui.body:SetSize(1440, 800)
    ui:Layout()
    local palette = ui.dataTextLooks
    palette.frame.clip:SetWidth(660)
    Show(palette)
    palette:Layout()
    palette:Refresh()
    local current, dark, blue, clean = unpack(palette.cards)
    Check(clean.selected and current.note:GetText() == Tr("As it was before"), "the active Data Bars palette lost to Current look")
    Click(dark)
    local history, labels = P.WithHistory, {}
    P.WithHistory = function(label, ...)
        labels[#labels + 1] = label
        return history(label, ...)
    end
    Click(blue)
    P.WithHistory = history
    Check(#labels == 1 and labels[1] == M.historyUndo[#M.historyUndo].label, "the footer received competing look labels")
    Check(blue.selected and not dark.selected and not current.selected, "the second pick did not move the mark")
    Check(M.historyUndo[#M.historyUndo].label == Tr("%s, Look: %s"):format(Tr("All data bars"), blue.name:GetText()),
        "Last change uses a different card name")
    Check(M.Undo(), "second palette did not undo")
    Check(dark.selected and not blue.selected, "Undo did not mark the first palette")
    Check(M.Undo(), "first palette did not undo")
    Check(clean.selected and not current.selected, "Undo to the starting palette lost its mark")

    -- Add bar stays open across tabs. Back must respect the view now occupying the settings column.
    local overlay, tabs = ui.mod.overlay, ui.selector.buttons
    local function AddBar()
        Click(ui.topActions.addBar)
        Check(overlay.IsOpen() and not ui.inspector:IsShown(), "Add bar did not replace the inspector")
    end
    local function Back()
        Click(overlay.frame.back)
        Check(not overlay.IsOpen(), "Back left the gallery open")
    end
    Click(tabs[2])
    AddBar()
    Back()
    Check(ui.scope == "bar1" and ui.inspector:IsShown(), "Back lost the individual bar inspector")
    AddBar()
    Click(tabs[1])
    Check(overlay.IsOpen() and palette.active and not ui.inspector:IsShown(), "All data bars lost the open gallery")
    Back()
    Check(palette.frame:IsShown() and not ui.elementPanel:IsShown() and not ui.inspector:IsShown(),
        "gallery Back restored the inspector over All data bars")
    AddBar()
    Back()
    Check(palette.active and not ui.inspector:IsShown(), "Back did not return to the opening palette")
    Click(palette.wide)
    AddBar()
    Back()
    Check(ui.scope == "allBars" and not palette.active and ui.inspector:IsShown(), "Back lost shared bar settings")
    palette.frame:Hide()
end
local page = Page.New(parent, spec)
page.frame.clip:SetWidth(660)
Show(page)
page:Layout()
page:Refresh(true)

-- 1. cards: Current look, the three looks the catalog has (99 is missing), Current look marked.
Check(#page.cards == 4 and page.cards[1].card.key == Page.CURRENT and page.cards[4].card.key == 2,
    "the cards are not Current look then the client's looks")
Check(Page.Selected(page) == Page.CURRENT and page.cards[1].selected and page.cards[1].note:GetText() == Tr("Selected"),
    "Current look is not marked before a pick")
-- Current look draws what the look keys held when the page first showed.
Check(type(painted[Page.CURRENT]) == "table" and painted[Page.CURRENT].enemyLook == P.Get(ID, "enemyLook")
    and painted[4] and painted[4].enemyLook == 4, "the card pictures were not painted")
Check(#page.rows[1].items == 2, "a tile the client lacks is shown")
local bare = Page.New(parent, { id = ID, scope = "HUD", title = "What do you want on your screen?",
    rows = { { kind = "switches", items = { { name = "Switch", get = function() return true end, set = function() end } } } } })
bare.frame.clip:SetWidth(660)
Show(bare)
bare:Layout()
Check(#bare.cards == 0 and #bare.rows[1].items == 1 and bare.rows[1].items[1].switch, "a page without looks shows cards")
bare.frame:Hide()

-- 2 and 3. every card: one undo step, marked, undone; Current look restores the first snapshot.
local before = {}
for _, key in ipairs(KEYS) do before[key] = P.Get(ID, key) end
local function Same(values)
    for _, key in ipairs(KEYS) do
        if P.Get(ID, key) ~= values[key] then return false, key end
    end
    return true
end
for index = 2, #page.cards do
    local frame = page.cards[index]
    local key, steps = frame.card.key, #M.historyUndo
    local values = Values(key)
    local already = Same(values)
    Click(frame)
    local same, wrong = Same(values)
    Check(same, "card " .. frame.card.name .. " did not write " .. tostring(wrong))
    -- A look that is already set writes nothing and adds no step.
    Check(already and #M.historyUndo == steps or #M.historyUndo == steps + 1 and M.historyUndo[#M.historyUndo].label
        == Tr("%s, Look: %s"):format(Tr("Enemy"), Tr(frame.card.name)), "card " .. frame.card.name .. " is not one named undo step")
    Check(Page.Selected(page) == key and frame.selected and frame.note:GetText() == Tr("Selected")
        and not page.cards[1].selected and page.cards[1].note:GetText() == Tr("As it was before"),
        "card " .. frame.card.name .. " is not marked")
    local undone = already or M.Undo()
    local back, wrongBack = Same(before)
    Check(undone and back, "card " .. frame.card.name .. " did not undo " .. tostring(wrongBack))
    page:Refresh()
    Check(Page.Selected(page) == Page.CURRENT and page.cards[1].selected, "Current look is not marked after the undo")
end
Click(page.cards[3])
Click(page.cards[2])
Check(Same(Values(4)), "the second pick did not write")
-- Undo and Redo replace the module's table (ProfileWorkbenchBridge RestoreSuite): the profile keeps its memory.
local modules = P.Suite.DB.suite.modules
modules[ID] = P.Suite.CopyValue(modules[ID])
Check(Page.Selected(page) == 4 and P.Get(ID, "enemyLook") == 4, "a replaced module table dropped the picked look")
Click(page.cards[1])
Check(Same(before) and Page.Selected(page) == Page.CURRENT, "Current look did not bring back the first values")
Click(page.cards[3])
P.Set(ID, "enemyLook", 3)
page:Refresh()
Check(Page.Selected(page) == nil and not page.cards[3].selected and not page.cards[1].selected,
    "a card stays marked after the player changed its look")
Click(page.cards[1])

-- 4. tiles.
local tiles = page.rows[1].items
local steps, start = #M.historyUndo, P.Get(ID, BOOL)
local target = start and tiles[2] or tiles[1]
Click(target)
Check(P.Get(ID, BOOL) == not start and #M.historyUndo == steps + 1
    and M.historyUndo[#M.historyUndo].label == Tr("%s: %s"):format(Tr("Friendly"), Tr(target.item.name)),
    "a tile is not one named undo step")
Check(target.selected and not (start and tiles[1] or tiles[2]).selected, "the tile that matches is not marked")
-- The tile draws that mark itself: a skinned menu drops the backdrop's border color.
local function Marked(tile)
    local edges = tile._suitePreviewSelectionEdges
    return tile.choiceTint ~= nil and tile.choiceTint:IsShown() and edges ~= nil and edges[1]:IsShown()
end
Check(Marked(target) and not Marked(start and tiles[1] or tiles[2]), "the chosen tile has no mark of its own")
Check(M.Undo() and P.Get(ID, BOOL) == start, "a tile did not undo")

-- 5. chips and switch cards.
local chip = page.rows[2].items[1]
Click(chip)
Check(P.Get(ID, BOOL) == not start and chip.tick:IsShown() == not start, "a chip did not switch its setting " .. BOOL
    .. " " .. tostring(P.Get(ID, BOOL)) .. " " .. tostring(chip.tick:IsShown()) .. " " .. tostring(P.feedback[ID]))
Click(chip)
Check(P.Get(ID, BOOL) == start, "a chip did not switch back " .. tostring(start) .. " " .. tostring(P.feedback[ID]))
local mixed = page.rows[2].items[2]
page:Refresh()
Check(mixed.mixed and mixed.dash:IsShown() and not mixed.tick:IsShown() and not mixed.selected,
    "a mixed chip is not drawn as mixed")
Click(mixed)
Check(every == true and not mixed.mixed and mixed.tick:IsShown() and not mixed.dash:IsShown() and mixed.selected,
    "a click on a mixed chip did not turn it on")
Click(mixed)
Check(every == false and not mixed.tick:IsShown(), "an on chip did not turn off")
local card = page.rows[3].items[1]
Click(card.switch)
Check(switchOn == false and card.switch.knob:GetPoint(1) == "LEFT", "a switch card did not switch off")
Click(card)
Check(opened == 1 and switchOn == false, "a click on a switch card's picture did not open its thing")
Click(page.wide)
Check(opened == 11, "the wide button did not run its click")

-- 6. combat and widths.
local combat = P.Combat
P.Combat = function() return true end
steps = #M.historyUndo
Click(page.cards[2])
Click(tiles[1])
Click(chip)
Click(card.switch)
Check(#M.historyUndo == steps and P.Get(ID, BOOL) == start and switchOn == false, "a click wrote in combat")
P.Combat = combat
for _, case in ipairs({ { 900, 3 }, { 520, 2 }, { 260, 1 } }) do
    page.frame.clip:SetWidth(case[1])
    page:Layout()
    local columns = math.floor((case[1] - 32 + 10) / (page.cardWidth + 10) + 0.5)
    Check(columns == case[2], "width " .. case[1] .. " gives " .. columns .. " card columns")
    for _, list in ipairs({ page.cards, tiles }) do
        for _, frame in ipairs(list) do
            local _, _, _, x = frame:GetPoint(1)
            Check(x >= 16 and x + frame:GetWidth() <= case[1] - 16 + 0.5, "a card leaves the column at width " .. case[1])
        end
    end
    Check(page.frame.contentHeight > 0, "no scroll height")
end

-- 7. Place.
local columns = { list = 280, inspector = 360, preview = 420, gap = 8, listX = 0, inspectorX = 288, previewX = 656 }
local x, width, previewX = page:Place(columns)
Check(x == 0 and width == 648 and previewX == 656, "the look column does not take the list and settings room")
columns.previewX, columns.listX, columns.inspectorX = 0, 428, 716
x, width, previewX = page:Place(columns)
Check(x == 428 and width == 648 and previewX == 0, "the preview does not stand first when the order puts it first")

-- 8. AttachShell on a real shell page (Bags): the looks stand in for list and settings, the preview stays.
M.SelectPage("suite_bags")
local ui = assert(P.EditorRegistry.Module("bags").nav.ui, "Bags is not on the editor shell")
-- A page with its own look tab (Bags) gives the shell back first: one look page at a time.
if ui.lookPage then ui.lookPage:SetActive(false) end
-- Counts the shell's own paint (parts list and settings) under the look page's wrapper.
local shellPaints, shellPaint = 0, ui.Paint
function ui:Paint(...)
    shellPaints = shellPaints + 1
    return shellPaint(self, ...)
end
local shell = Page.AttachShell(ui, { id = "bags", scope = "Bags", title = "Pick a look for your bags",
    rows = { { kind = "chips", items = { { name = "Chip", get = function() return true end, set = function() end } } } } })
ui.body:SetSize(1260, 640)
shell:SetActive(true)
F.MenuWorld.FireScript(shell.frame, "OnShow")
Check(shell.frame:IsShown() and not ui.elementPanel:IsShown() and not ui.inspector:IsShown(),
    "the look column did not replace the parts list and the settings")
local function Edge(frame) return select(4, frame:GetPoint(1)) end
local cols = ui.columns
cols = { list = cols.list, inspector = cols.inspector, gap = cols.gap or cols.previewX - cols.list }
Check(Edge(ui.previewColumn) == cols.list + cols.gap + cols.inspector + cols.gap and Edge(shell.frame) == 0
    and shell.frame:GetWidth() == cols.list + cols.gap + cols.inspector, "the preview does not stand beside the looks")
ui:Layout()
Check(not ui.elementPanel:IsShown() and Edge(ui.previewColumn) == cols.list + cols.gap + cols.inspector + cols.gap,
    "a layout brought the parts list back while the looks show")
shellPaints = 0
ui:Paint()
Check(shellPaints == 0, "the hidden parts list and settings painted under the looks")
shell:SetActive(false)
Check(not shell.frame:IsShown() and ui.elementPanel:IsShown() and ui.inspector:IsShown(), "the parts list did not come back")
Check(shellPaints >= 1, "the parts list did not paint when it came back")
-- A shell that has no size yet lays out nothing (Shell.Layout returns early): the list still hides at once.
local layout = ui.Layout
ui.Layout = function() end
shell:SetActive(true)
Check(not ui.elementPanel:IsShown() and not ui.inspector:IsShown(), "the parts list stayed under the looks before a layout")
ui.Layout = layout
-- A scope change paints right after: coming back lays out without its own paint.
shellPaints = 0
shell:SetActive(false, true)
Check(shellPaints == 0 and ui.elementPanel:IsShown(), "a tab change painted the parts list twice")
ui:Paint()
Check(shellPaints == 1, "the paint after a tab change did not paint the parts list")
-- A Layout order change (8.0 host) slides the columns without a layout: the looks follow it.
local view = M.GetPersistentMenuStateTable and M.GetPersistentMenuStateTable("editorView")
local function Choose(order)
    local choose, open = nil, M.Widgets.OpenDropdown
    M.Widgets.OpenDropdown = function(_, items, _, callback)
        Check(#items == 2 and items[2].value == "center", "looks must offer two visible panels")
        choose = callback
    end
    Click(ui.layoutButton)
    M.Widgets.OpenDropdown = open
    choose(order)
    if ui.orderMotion then M.Widgets.PlayLayoutMotion(ui.orderMotion, true) end
end
if ui.layoutButton and view then
    local initial = view.order
    shell:SetActive(true)
    local button, widgets = ui.layoutButton, M.Widgets
    local isOpen = widgets.IsDropdownOpen
    widgets.IsDropdownOpen = function(owner) return owner == button end
    local after, preview = M.MenuTimer.After
    M.MenuTimer.After = function(_, callback) preview = callback return { Cancel = function() preview = nil end } end
    button._msuf2DropdownFocus({ value = "center" })
    M.MenuTimer.After = after
    assert(preview, "missing hover callback")()
    local motion = assert(ui.orderMotion, "hover did not start a motion")
    widgets.PlayLayoutMotion(motion, true)
    ui:Paint()
    Check(view.order == initial and Edge(ui.previewColumn) == 0 and Edge(shell.frame) > 0,
        "repaint lost the temporary preview or hover changed the saved order")
    button._msuf2DropdownFocus(nil)
    widgets.PlayLayoutMotion(motion, true)
    widgets.IsDropdownOpen = isOpen
    Check(view.order == initial and Edge(shell.frame) == 0 and Edge(ui.previewColumn) > 0, "cancel lost the original layout")
    Choose("center")
    Check(Edge(ui.previewColumn) == 0 and Edge(shell.frame) == ui.columns.preview + cols.gap,
        "a Layout order change left the looks under the preview")
    Choose("right")
    Check(Edge(shell.frame) == 0 and Edge(ui.previewColumn) == cols.list + cols.gap + cols.inspector + cols.gap,
        "the looks did not follow the order back")
    view.order = initial
    shell:SetActive(false)
end

-- 9. A page with its own store (spec.get / spec.write, Tooltips): cards and tiles read and write only through it.
-- The look page's own frame steps (the world's timers also run core apply jobs this world cannot run).
local queue, timer = {}, env.C_Timer
env.C_Timer = setmetatable({ After = function(_, fn) queue[#queue + 1] = fn end }, { __index = timer })
local function RunFrames()
    while #queue > 0 do table.remove(queue, 1)() end
end
local store, writes, pictures, clicked = { a = 0, b = 0 }, {}, 0, 0
local ownKeys, fadeSet = { "a", "b" }, false
local LOOKS = { { key = "one", name = "One" }, { key = "two", name = "Two" } }
for index = 3, 9 do LOOKS[index] = { key = "n" .. index, name = "Look " .. index } end
local own = Page.New(parent, { id = "lookPageOwnStore", scope = "Tooltips", title = "Pick a look", columns = 2,
    looks = LOOKS,
    keys = function() return ownKeys end,
    values = function(key) return key == "one" and { a = 1, b = 1 } or key == "two" and { a = 2, b = 0, z = 1 } or { a = 9 } end,
    paint = function(card, picture)
        pictures = pictures + 1
        if card.key == Page.CURRENT then
            local button = picture:GetParent()
            Check(picture:GetNumPoints() == 1 and math.abs(picture:GetWidth() - (button:GetWidth() - 12)) < 0.1
                and math.abs(picture:GetHeight() - (button:GetHeight() - 40)) < 0.1, "Current look painted before sizing")
        end
    end,
    get = function(key) return store[key] end,
    write = function(label, values, cardKey)
        writes[#writes + 1] = { label = label, cardKey = cardKey }
        for key, value in pairs(values) do store[key] = value end
        return true
    end,
    rows = { { kind = "tiles", title = "Rows", items = { { key = "t", name = "Tile", values = { b = 5 } },
        { key = "c", name = "Sort now", click = function() clicked = clicked + 1 end } } },
        { kind = "chips", items = { { key = "b", name = "Bee", on = 7, off = 0 },
            { name = "Fade", get = function() return false end, set = function() fadeSet = true end,
                blocked = function() return "Reduced motion is on" end } } } } })
own.frame.clip:SetWidth(660)
Show(own)
own:Layout()
-- 10 card pictures: 6 now, the rest on the next frames; a newer paint drops the older chain; hidden stops.
Check(#own.cards == 10 and pictures == 6, "the first batch of pictures is not 6 of 10 (" .. pictures .. ")")
RunFrames()
Check(pictures == 10, "the later pictures were not painted (" .. pictures .. ")")
pictures = 0
own:Refresh(true)
own:Refresh(true)
RunFrames()
Check(pictures == 16, "a newer paint did not drop the older chain (" .. pictures .. ")")
pictures = 0
own:Refresh(true)
own.frame:Hide()
RunFrames()
Check(pictures == 6 and own.paintPending, "a hidden page kept painting pictures")
own.frame:Show()
own:Refresh()
RunFrames()
Check(pictures == 16, "a page shown again did not paint its pictures")
-- A resize that changes the card size repaints the pictures once; the same width does not.
pictures = 0
own.frame.clip:SetWidth(400)
own:Layout()
RunFrames()
own:Layout()
RunFrames()
Check(pictures == 10, "a resize did not repaint the pictures once (" .. pictures .. ")")
own.frame.clip:SetWidth(660)
own:Layout()
RunFrames()
pictures = 0
Click(own.cards[2])
Click(own.cards[3])
Check(own.cards[3].selected and pictures == 2 and #queue == 1, "rapid picks missed Current look or queued duplicate batches")
table.remove(queue, 1)()
Check(pictures == 4, "a warm frame did not paint two siblings")
RunFrames()
Check(pictures == 11, "a superseded pick painted stale pictures")
Click(own.cards[1])
RunFrames()
writes = {}
env.C_Timer = timer
-- Current look is what the keys held when the page first showed: an own edit made after that (another tab) goes back.
store.b = 7
Check(Page.Selected(own) == nil and Page.Apply(own, Page.CURRENT) and store.b == 0 and writes[1].cardKey == Page.CURRENT,
    "Current look did not bring back the values from the first show")
for index = #writes, 1, -1 do writes[index] = nil end
steps = #M.historyUndo
Check(Page.Selected(own) == Page.CURRENT and Page.Apply(own, "one") and store.a == 1 and store.b == 1
    and writes[1].cardKey == "one" and writes[1].label == Tr("%s, Look: %s"):format(Tr("Tooltips"), Tr("One"))
    and Page.Selected(own) == "one" and #M.historyUndo == steps, "an own-store card did not write through spec.write")
Check(Page.Apply(own, "one") and #writes == 1, "an own-store card that already holds wrote again")
Check(Page.Apply(own, Page.CURRENT) and store.a == 0 and store.b == 0 and writes[2].cardKey == Page.CURRENT,
    "Current look did not bring back the own store")
Check(Page.ApplyTile(own, own.spec.rows[1], own.spec.rows[1].items[1]) and store.b == 5 and writes[3].cardKey == nil
    and own.rows[1].items[1].selected, "an own-store tile did not write through spec.write")
local clicks = #writes
Check(Page.ApplyTile(own, own.spec.rows[1], own.spec.rows[1].items[2]) and clicked == 1 and #writes == clicks
    and not own.rows[1].items[2].selected, "a tile with click() wrote values or was marked")
Check(Page.Apply(own, "two") and store.a == 2 and store.z == nil, "a card wrote a setting outside spec.keys()")
Click(own.rows[2].items[1])
Check(store.b == 7 and writes[#writes].label == Tr("Bee"), "a keyed chip on an own-store page did not write through spec.write")
-- A chip that cannot be used now: muted, a click writes nothing, the reason is its tooltip.
local fade = own.rows[2].items[2]
-- The simulated tooltip lacks the game's IsOwned.
local tip = env.GameTooltip
if tip and not tip.IsOwned then tip.IsOwned = function() return true end end
do
    local other, owned = {}, {}
    function owned:SetOwner(owner) self.owner = owner end
    function owned:IsOwned(owner) return self.owner == owner end
    function owned:IsForbidden() return self.blocked end
    function owned:SetText() end
    function owned:AddLine() end
    function owned:Show() end
    function owned:Hide() self.owner = nil end
    own:Refresh()
    Click(fade)
    env.GameTooltip = owned
    F.MenuWorld.FireScript(fade, "OnEnter")
    Check(not fadeSet and fade.reason == "Reduced motion is on" and fade:GetAlpha() < 1, "a blocked chip was usable")
    Check(owned.owner == fade, "blocked chip lost its reason tooltip")
    owned.owner = other
    F.MenuWorld.FireScript(fade, "OnHide")
    Check(owned.owner == other, "a hidden chip closed another control's tooltip")
    owned.blocked = true
    F.MenuWorld.FireScript(fade, "OnEnter")
    Check(owned.owner == other, "chip claimed a forbidden tooltip")
    owned.blocked = false
    F.MenuWorld.FireScript(fade, "OnEnter")
    F.MenuWorld.FireScript(fade, "OnLeave")
    Check(owned.owner == nil, "leaving a chip kept its tooltip")
    F.MenuWorld.FireScript(fade, "OnEnter")
    F.MenuWorld.FireScript(fade, "OnHide")
    Check(owned.owner == nil, "hiding a chip kept its tooltip")
    env.GameTooltip = tip
end
-- An Undo back to an earlier pick marks that card.
Check(Page.Apply(own, "one") and Page.Apply(own, "two") and Page.Selected(own) == "two", "the second pick is not marked")
store.a, store.b = 1, 1
own:Refresh()
Check(Page.Selected(own) == "one", "no card is marked after undoing the second pick")
-- A key added later (Data Bars: a new bar): the others keep their first values, the new one keeps its own.
ownKeys[#ownKeys + 1] = "c"
store.c = 3
Page.Forget("lookPageOwnStore")
own:Refresh()
Check(Page.Apply(own, Page.CURRENT) and store.a == 0 and store.b == 0 and store.c == 3,
    "Current look forgot the first look after a key was added")
do
    local old = P.Suite.DB
    P.Suite.DB = P.Suite.CopyValue(old)
    store.a = 9
    own:Refresh()
    store.a = 2
    Check(Page.Apply(own, Page.CURRENT) and store.a == 9, "a new profile with the same name inherited the old Current look")
    P.Suite.DB = old
end
own.frame:Hide()
do
    local bag = P.S.Config("bags")
    local variant = assert(M.pages.suite_bags.variantKey)
    local before = bag.enabled
    bag.enabled = false
    local off = variant("suite_bags")
    bag.enabled = true
    Check(variant("suite_bags") ~= off, "module switch did not declare separate editor and card views")
    assert(M.SelectPage("suite_bags"))
    local editor = M.cache.suite_bags
    bag.enabled = false
    P.Refresh()
    local card = M.cache.suite_bags
    bag.enabled = true
    P.Refresh()
    Check(card ~= editor and M.cache.suite_bags == editor and not M.PageRebuildsItself("suite_bags"),
        "switching off and on made ordinary Undo rebuild the editor")
    bag.enabled = before
end
do
    local defaults = P.CollectResetValues("nameplates", nil, nil, { "enemyLook" })
    for _, key in ipairs({ "enemyBarsOverride", "enemyBarsOverrideSaved", "enemyHighlightAggroOverride" }) do
        Check(defaults[key] == false, "reset opted into " .. key)
    end
    local db, looks = P.Suite.DB.suite, P.Suite.SuiteLooks
    local records = looks.Records(db)
    for id, key in pairs({ cooldownManager = "cdColor", actionbars = "bar1BackgroundColor",
        flightTimer = "barColor", buffReminders = "borderColor", nameplates = "enemyBorderColor" }) do
        local config = P.S.Config(id)
        for _, name in ipairs({ "cleanModern", "classColor" }) do
            looks.ApplyToConfig(id, config, name)
            records[id] = name
            local rule = assert(P.catalog[id].rules[key], key)
            Check(P.LookValue(id, key) == config[key], id .. " did not report the Suite palette color")
            local old = config[key]
            config[key] = "ff00ff"
            Check(P.ResetRules(id, { rule }) and config[key] == old, id .. " reset the swatch to the wrong palette")
            if P.catalog[id].rules.classStyle and name == "classColor" then
                Check(config.classStyle, id .. " reset disabled Class Style")
            end
        end
    end
end
-- A reset brings back the look the player picked on the module's own page, not the suite-wide one.
do
    local S, looks, db = P.S, P.Suite.SuiteLooks, P.Suite.DB.suite
    local ess, border = P.Suite.CDM.KEYS.ess.borderColor, "borderColor"
    local function Changed(id)
        for key, rule in pairs(P.catalog[id].rules) do
            if rule.color and P.Get(id, key) ~= P.LookValue(id, key) then return key end
        end
    end
    local function ResetsTo(id, key, color, name)
        Check(P.Get(id, key) == color and P.LookValue(id, key) == color, name .. " is marked as changed right after the pick")
        Check(P.Set(id, key, "ff00ff") and P.ResetRules(id, nil, nil, { key }) and P.Get(id, key) == color,
            name .. " reset to " .. P.Get(id, key) .. " instead of its own " .. color)
    end
    looks.StyleProfile(P.Suite.DB, "cleanModern")
    for _, kind in ipairs(P.Suite.NameplateKinds.List) do P.Set("nameplates", P.Suite.NameplateKinds.Key(kind, "look"), 4) end
    Check(P.Get("nameplates", "enemyBorderColor") == "000000" and P.LookValue("nameplates", "enemyBorderColor") == "000000",
        "the plate look's own border counts as changed")
    Check(S.ApplyGlobalLook("midnightDark") and not Changed("cooldownManager"), "the suite-wide look counts as changed")
    Check(P.LookValue("nameplates", "enemyBorderColor") == P.Suite.DataTextLooks[2].border, "plates lost the suite-wide palette")
    P.Set("nameplates", "enemyLook", 1)
    Check(P.LookValue("nameplates", "enemyBorderColor") == "000000", "a picked plate look resets to the suite-wide palette")
    -- The real card declaration, without building the whole editor around it.
    local page, attach = { values = {}, byKey = {}, Refresh = function() end }, Page.AttachShell
    Page.AttachShell = function(_, declared)
        page.spec = declared
        return { frame = parent }
    end
    P.CDMPage.AttachLooks({})
    Page.AttachShell = attach
    for _, name in ipairs({ "foreverGlass", "classColor" }) do
        local index = looks.indexes[name]
        Check(Page.Apply(page, name) and Page.Selected(page) == name and not Changed("cooldownManager"), name .. " did not stay picked")
        ResetsTo("cooldownManager", ess, P.Suite.DataTextLooks[index].border, name)
    end
    Check(Page.Apply(page, "foreverGlass") and M.Undo(), "the card did not undo")
    Check(P.LookValue("cooldownManager", ess) == P.Suite.DataTextLooks[6].border, "Undo kept the look of the undone card")
    Check(S.ApplyGlobalLook("midnight", { cooldownManager = true }), "the look was refused")
    Check(P.LookValue("cooldownManager", ess) == P.Suite.DataTextLooks[6].border, "a kept module resets to the new suite-wide look")
    for _, tile in ipairs(P.BuffRemindersHomes().tiles["icons/Border"]) do
        Check(P.SetMany("buffReminders", tile.set), tile.label .. " was refused")
        ResetsTo("buffReminders", border, tile.set.borderColor, tile.label)
    end
    -- A profile from before the look was recorded shows it in its colors.
    local old = { suite = { schema = 1, revision = S.MigrationRevision, moduleLooks = { cooldownManager = "midnight" }, modules = { cooldownManager = {} } } }
    looks.ApplyToConfig("cooldownManager", old.suite.modules.cooldownManager, "foreverGlass")
    old.suite.modules.cooldownManager.palette = nil
    S.Normalize(old)
    db.modules.cooldownManager, db.moduleLooks.cooldownManager = old.suite.modules.cooldownManager, "midnight"
    P.Refresh()
    ResetsTo("cooldownManager", ess, P.Suite.DataTextLooks[3].border, "a look picked in an older release")
end
-- A delayed page refresh may land between a native thumb sample and
-- the host's next-frame write. Keep the sample and its label together.
do
    local function Text(v) return "Step " .. v end
    local box = Page.Slider({ key = M.activeKey, refreshers = {} }, parent,
        { id = "shapes", key = "roundness", page = "suite_shapes", text = Text, scope = false })
    local slider = box.slider
    box:Refresh()
    local before = P.Get("shapes", "roundness")
    local target = before == 3 and 4 or 3
    F.MenuWorld.FireScript(slider, "OnMouseDown", "LeftButton")
    slider:SetValue(target)
    F.MenuWorld.FireScript(slider, "OnValueChanged", target)
    Check(P.Get("shapes", "roundness") == before, "native slider saved before its scheduled pass")
    Check(box.text:GetText() == Text(target), "pending thumb and value label disagree")
    box:Refresh()
    Check(slider:GetValue() == target and box.text:GetText() == Text(target), "page refresh reverted the native drag")
    F.MenuWorld.FireScript(slider, "OnMouseUp", "LeftButton")
    Check(P.Get("shapes", "roundness") == target, "page refresh dropped the final value")
    F.mw:RunTimers()
    -- Combat can start between the host's input check and the Suite setter.
    -- The outer event still carries the rejected value after the thumb resets.
    P.Combat = function() return true end
    slider:SetValue(before)
    F.MenuWorld.FireScript(slider, "OnValueChanged", before)
    P.Combat = combat
    Check(P.Get("shapes", "roundness") == target and slider:GetValue() == target, "combat did not restore the thumb")
    Check(box.text:GetText() == Text(target), "combat left the rejected value on the slider label")
end

print(("suite look page contract (%s): %d checks"):format(arg[2] or "Mainline", checks))
