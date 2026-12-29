local P, mod, skin, M, mw, flavor = ...
local registry, ui = mod.registry, mod.nav.ui
local data = assert(mod.spec.homes, "Skinning has no homes")()
local function Inventory()
    local homes, rules, sectionsOf = {}, {}, {}
    for _, home in ipairs(data.homes) do
        local sections = {}
        for _, name in ipairs(home.sections) do sections[name:gsub("^%+", "")] = true end
        sectionsOf[home.key] = sections
    end
    for _, home in ipairs(data.homes) do
        for _, part in ipairs(home.parts) do
            assert(not homes[part] and registry.Part(part), "unknown or duplicate part " .. part)
            homes[part] = home
            for section, keys in pairs(data.rules[part]) do
                -- "<home>/<section>" places the keys in another home (the Colors list).
                local into, name = section:match("^([^/]+)/(.+)$")
                assert((sectionsOf[into or home.key] or {})[name or section], "unknown section " .. section)
                for key in keys:gmatch("%S+") do
                    assert(registry.PartOf(key) == registry.Part(part) and not rules[key], "wrong or duplicate setting " .. key)
                    rules[key] = section
                end
            end
        end
    end
    for part in pairs(data.rules) do assert(homes[part], "unknown part " .. part) end
    for _, scope in ipairs(registry.Scopes()) do
        local seen, count = {}, 0
        for _, part in ipairs(registry.PartsFor(scope)) do
            local home = assert(homes[part.key], "no home for " .. part.key)
            for _, group in ipairs(registry.GroupsFor(part, scope)) do
                for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
                    local record = registry.Setting(key)
                    assert(not seen[key], "duplicate " .. scope .. " " .. key)
                    seen[key] = true
                    if record.presence then
                        assert(home.switch == part.key and not rules[key], "missing or duplicated switch " .. key)
                    elseif registry.PreviewEdited(record) or record.keep then
                        assert(not rules[key], "duplicate preview or stored field " .. key)
                    else
                        assert(rules[key], "missing section for " .. key)
                    end
                    count = count + 1
                end
            end
        end
        print("Skinning inventory", flavor, scope, count)
    end
end
Inventory()
assert(ui.skinLooks and ui.skinLooks.active, "Looks did not open first")
assert(not ui.skinPreview.micro and not ui.skinPreview.meter and not ui.skinPreview.toast, "opened unused preview stages")
local page = ui.skinLooks
ui.body:SetSize(1340, 680)
ui:Layout()
if not page.built then page.frame:GetScript("OnShow")(page.frame) end
page.frame.clip:SetWidth(670)
page:Layout()
page:Refresh(true)
mw:RunTimers()
assert(page.cards[1].selected and page.cards[1].picture.window, "Current look did not paint")
assert(page.cardHeight == 158, "Skinning cards must match the two-column Looks pages")
local picture = mw.env.CreateFrame("Frame", nil, page.cards[1])
picture:SetSize(280, 118)
picture:Hide()
page.spec.paint(page.cards[1].card, picture)
local height = picture.window:GetScale() * picture.window:GetHeight()
assert(height > 110 and height <= 118, "character sample does not fit the picture")
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
local function Orders()
    if not ui.expandedLayout then return end
    local paired = page.active and P.HM.EditorShell and P.HM.EditorShell.PairPosition
    local view = M.GetPersistentMenuStateTable("editorView")
    local saved, before, dropdown = view.order, view.beforePreview, M.Widgets.OpenDropdown
    local orders = paired and { "right", "center" }
        or { "right", "center", "first", "settingsPreviewParts", "previewPartsSettings", "previewSettingsParts" }
    print("Checking column orders at both widths", page.active and "Looks" or "Style", #orders)
    for _, width in ipairs({ 1340, 612 }) do
        ui.body:SetSize(width, 870)
        ui:Layout()
        for i, order in ipairs(orders) do
            local choices, choose
            M.Widgets.OpenDropdown = function(_, items, _, callback) choices, choose = items, callback end
            Click(assert(ui.layoutButton, "Layout button missing"))
            M.Widgets.OpenDropdown = dropdown
            assert(choices and #choices == #orders and choices[i].value == order, "missing layout " .. order)
            choose(order)
            local driver = ui.orderMotion
            if driver and driver.order then
                driver.foldClock.GetSmoothProgress = function() return 0 end
                driver.foldGroup:Finish()
                driver:GetScript("OnUpdate")(driver, 0)
            end
            assert(view.order == order, "layout preference not saved " .. order)
            local columns = ui.columns
            local _, _, _, px = ui.previewColumn:GetPoint(1)
            local _, _, _, x, top = page.frame:GetPoint(1)
            -- Like every Suite page on the shared shell (EditorShell noStack), narrow keeps three columns.
            do
                assert(columns.order == order and not columns.stacked and columns.preview > 0, "layout " .. order .. " at " .. width)
                if page.active then
                    assert(x + page.frame:GetWidth() <= px or px + columns.preview <= x, "overlap " .. order)
                    local previewFirst = paired and order == "center" or i >= 5
                    assert((px == 0) == previewFirst, "Looks ignored preview order " .. order)
                else
                    local _, _, _, list = ui.elementPanel:GetPoint(1)
                    local _, _, _, inspector = ui.inspector:GetPoint(1)
                    assert(list == columns.listX and inspector == columns.inspectorX and px == columns.previewX, "misplaced " .. order
                        .. " " .. table.concat({ list, columns.listX, inspector, columns.inspectorX, px, columns.previewX }, "/"))
                end
            end
        end
    end
    view.order, view.beforePreview = saved, before
    ui.body:SetSize(1340, 680)
    ui:Layout()
end
Orders()
-- A module that is off while a look is picked adopts that look when it is switched on (Suite.lua AdoptLook).
local offId
for _, id in ipairs(P.Suite.SuiteOrder) do
    if id ~= "bags" and P.Suite.SuiteLooks.Supports(id) and P.S.Config(id) then offId = id break end
end
local offConfig = P.S.Config(assert(offId, "no module follows the looks"))
local offEnabled = offConfig.enabled
offConfig.enabled = false
local offBefore = P.Suite.CopyValue(offConfig)
local offRecord = P.Suite.DB.suite.moduleLooks and P.Suite.DB.suite.moduleLooks[offId]
local db = P.Suite.DB.suite
local bags = P.S.Config("bags")
local prevEnabled, prevColor, prevGlobal = bags.enabled, bags.backgroundColor, db.globalLook
bags.enabled, bags.backgroundColor = true, "345678"
assert(M.SyncExternalHistoryState(), "missing history baseline")
local order = { "current", "midnightDark", "midnight", "cleanModern", "classColor", "foreverGlass", "modernUI2010" }
assert(#page.cards == #order)
local offered = {}
for _, entry in ipairs(P.SkinningStore.Row("skin:theme.look").values) do offered[entry.value] = true end
for key in pairs(skin.LookPresets) do
    assert(offered[key], "missing style preset " .. key)
    if key ~= "custom" then assert(skin.Theme.ValidateLook(key), "unusable style preset " .. key) end
end
local initialRadius = skin.DB.geometry.radius
skin.Theme.SetGeometry("radius", 6)
page:Refresh(true)
assert(not page.cards[1].selected, "Current hid a custom style edit")
Click(page.cards[1])
assert(skin.DB.geometry.radius == initialRadius, "Current missed a custom edit before the first card")
local dropdown = P.SkinningStore.Row("skin:theme.look")
-- Exercise the real popup generator. A checkbox refreshes its rows without committing.
local anchored, prompt = P.AnchoredContextMenu
local function Choices()
    local menu = { checks = {}, actions = {}, titles = {} }
    function menu:CreateCheckbox(label, read, toggle) self.checks[label] = { read = read, toggle = toggle } end
    function menu:CreateTitle(label) table.insert(self.titles, label) end
    function menu:CreateDivider() end
    function menu:CreateButton(label, run) self.actions[label] = run end
    prompt(menu)
    return menu
end
local function ReplaceAll(menu)
    for label, item in pairs(menu.checks) do
        if label ~= "Replace all" and not item.read() then item.toggle() end
    end
    for label, run in pairs(Choices().actions) do if label ~= "Cancel" then run() return end end
    error("missing apply")
end
local autoAccept = false
P.AnchoredContextMenu = function(owner, generator)
    assert(owner)
    prompt = function(menu) generator(owner, menu) end
    if autoAccept then ReplaceAll(Choices()) end
end
dropdown.set("cleanStudio")
assert(skin.DB.theme.look == "cleanStudio" and not prompt, "legacy dropdown did not apply directly")
Click(page.cards[1])
assert(skin.DB.geometry.radius == initialRadius, "Current missed a legacy preset")
autoAccept = true
dropdown.set("midnightDark")
Click(page.cards[1])
assert(P.S.Config("bags").backgroundColor == "345678", "Current missed a module changed by the Style dropdown")
local original, apply, calls = skin.DB.theme.look, skin.Theme.ApplyLook, 0
skin.Theme.ApplyLook = function(...) calls = calls + 1 return apply(...) end
for index = 2, #order do
    local button, steps = page.cards[index], #M.historyUndo
    assert(button.card.key == order[index] and button.picture.window, "missing card " .. order[index])
    Click(button)
    assert(calls == index - 1 and skin.DB.theme.look == order[index], "did not apply " .. order[index])
    if order[index] == "modernUI2010" then
        assert(skin.DB.geometry.family == "square" and skin.DB.geometry.controlShape == "square"
            and skin.DB.geometry.border == 1 and skin.DB.theme.gradient == false,
            "ModernUI2010 card did not apply square flat 1px style")
    end
    assert(button.selected, "missing selection " .. order[index])
    assert(#M.historyUndo == steps + 1 and M.historyUndo[#M.historyUndo].label == "Skinning, Look: " .. button.card.name,
        "expected one undo step for " .. order[index])
    Click(button)
    assert(calls == index - 1, "repeated a skin pass")
    assert(M.Undo() and skin.DB.theme.look == original, "undo failed " .. order[index])
    page:Refresh(true)
    assert(page.cards[1].selected, "Current look not marked after undo")
end
skin.Theme.ApplyLook = apply
local radius, color = skin.DB.geometry.radius, skin.DB.theme.colors.accent[1]
local previous = skin.DB.geometry.roundWindows
local beforeModules = P.Suite.CopyValue(P.Suite.DB.suite.modules)
local beforeRecords = P.Suite.CopyValue(P.Suite.DB.suite.moduleLooks or {})
local savedTheme = P.Suite.CopyValue(skin.DB.theme)
local savedMicro = P.Suite.CopyValue(skin.DB.icons.microMenu)
local function SameFields(saved, live, prefix)
    for field, value in pairs(saved) do
        if type(value) == "table" then SameFields(value, live[field], prefix .. field .. ".")
        else assert(live[field] == value, "Current missed " .. prefix .. field) end
    end
    for field in pairs(live) do assert(saved[field] ~= nil, "Current added " .. prefix .. field) end
end
Click(page.cards[2])
Click(page.cards[3])
assert(M.Undo(), "second look did not undo")
page:Refresh(true)
assert(page.cards[2].selected, "undo lost previous card mark")
assert(M.Redo(), "second look did not redo")
assert(P.S.Config("bags").backgroundColor ~= "345678", "named look did not reach enabled modules")
skin.DB.geometry.roundWindows = not previous
local before = #M.historyUndo
Click(page.cards[1])
assert(#M.historyUndo == before + 1 and page.cards[1].selected and skin.DB.theme.look == original, "Current did not restore")
assert(skin.DB.geometry.radius == radius and skin.DB.theme.colors.accent[1] == color, "lost custom style")
SameFields(beforeRecords, P.Suite.DB.suite.moduleLooks or {}, "moduleLooks.")
for id, config in pairs(beforeModules) do SameFields(config, P.S.Config(id), id .. ".") end
SameFields(savedTheme, skin.DB.theme, "theme.")
SameFields(savedMicro, skin.DB.icons.microMenu, "icons.microMenu.")
assert(skin.DB.geometry.roundWindows == not previous, "Current reset an unrelated switch")
assert(P.S.Config("bags").backgroundColor == "345678" and P.Suite.DB.suite.globalLook == prevGlobal, "lost module colors")
assert(M.Undo() and skin.DB.theme.look == "midnight", "Current did not undo")
assert(M.Redo() and skin.DB.theme.look == original, "Current did not redo")
bags = P.S.Config("bags")
bags.enabled, bags.backgroundColor = prevEnabled, prevColor
skin.DB.geometry.roundWindows = previous
local chips, names = 0, {}
-- The Shape row's link opens STYLE > Shapes and holds no skin setting (Pages/Shapes/Shapes.lua); the Windows and
-- menus and Buttons and switches rows are Shape rows over the shapes module (Menu/ShapeRow.lua).
local link, shapeRows = nil, {}
local function Chips(row)
    local list = {}
    for _, button in ipairs(row.items) do
        if button.item == P.ShapesLink then link = button
        elseif button.item.target then shapeRows[button.item.target] = row
        else list[#list + 1] = button end
    end
    return list
end
-- Tooltips take the look through their module's own switch, not a skin row.
local tooltipRow = { get = function() return P.Get("tooltipAppearance", "enabled") end }
assert(P.Available("tooltipAppearance") == true, "the test world has no Tooltips module")
for _, row in ipairs(page.rows) do
    for _, button in ipairs(Chips(row)) do
        local item, count = button.item, #M.historyUndo
        names[#names + 1] = item.name
        local was = item.get()
        local row = item.key and P.SkinningStore.Row(item.key) or item.name == "Tooltips" and tooltipRow
        assert(row, "chip has no setting " .. item.name)
        if item.key == "skin:theme.iconBorderStyle" then
            local key = flavor == "Forever" and "foreverGlass" or "cleanModern"
            dropdown.set(key)
            local preset = skin.DB.icons.microMenu.preset
            assert(item.get(), "quality must start on")
            Click(button)
            assert(skin.DB.theme.look == key and skin.DB.icons.microMenu.preset == preset, "SK-1/F-2 quality detached a preset")
            assert(M.Undo() and M.Undo())
        end
        local beforeValue = row.get()
        Click(button)
        assert(item.get() ~= was and button.selected == not was, "chip did not toggle " .. item.name)
        assert(beforeValue ~= row.get(), "chip did not change its store row " .. item.name)
        assert(#M.historyUndo == count + 1, "chip undo step " .. item.name)
        assert(M.Undo() and item.get() == was and row.get() == beforeValue, "chip did not undo " .. item.name)
        chips = chips + 1
    end
end
local want = "Blizzard's windows|My addons|Tooltips|Micro menu|" .. (P.S.OwnsBlizzardSurface("damageMeter") and "" or "Damage meter|")
    .. "Round all windows|Fade in windows|Quality color on item icons"
assert(table.concat(names, "|") == want, "wrong chips " .. table.concat(names, "|"))
assert(link and link.text:GetText():find(P.Tr("Shapes"), 1, true), "the Shape row has no link to STYLE > Shapes")
-- The Suite's windows and buttons take an own shape here: one undo step each in the shapes module, never turned on.
for target, key in pairs({ windows = "windowsShape", controls = "controlsShape" }) do
    local row = assert(shapeRows[target], "Skinning has no Shape row for " .. target)
    local rounded, count = row.items[3], #M.historyUndo
    assert(row.row.title == P.Suite.Shape.Target(target).label, "the " .. target .. " Shape row is not titled by its label")
    Click(rounded)
    assert(P.Get("shapes", key) == 3 and #M.historyUndo == count + 1 and rounded.selected,
        "the " .. target .. " row did not write Rounded in one undo step")
    -- The chip draws its mark itself: a skinned menu drops the backdrop's border color.
    local function Marked(chip) return chip.choiceTint ~= nil and chip.choiceTint:IsShown() end
    assert(Marked(rounded) and not Marked(row.items[1]), "the " .. target .. " row's choice has no mark of its own")
    assert(M.Undo() and P.Get("shapes", key) == 1, "the " .. target .. " shape did not undo")
    -- The Shapes page's › lands here: the search's preparation of the row's control scrolls the column to it.
    local prepare = P.HM.GetSearchTargetPrepare(row.items[1])
    assert(prepare and prepare(row.items[1]) == true and page.holder.offset, "a landing does not reveal the " .. target .. " row")
end
-- The page's Reset takes the shapes picked here back with the skin, in its one undo step: they win over the skin's
-- own geometry. The page's shape, which STYLE > Shapes owns, stays.
do
    local saved, applyAll = assert(P.CaptureHistoryState()), skin.Adapters.ApplyAll
    skin.Adapters.ApplyAll = function() end -- the world has no Blizzard windows to paint
    assert(P.Set("shapes", "family", 2))
    Click(shapeRows.windows.items[4])
    Click(shapeRows.controls.items[4])
    assert(P.Suite.Shape.Family("windows") == "slanted" and P.Suite.Shape.Family("controls") == "slanted")
    local count = #M.historyUndo
    assert(M.ResetPageToDefaults("suite_skin"), "the Skinning page did not reset")
    assert(P.Get("shapes", "windowsShape") == 1 and P.Get("shapes", "controlsShape") == 1,
        "the page reset kept the shapes picked on the page")
    assert(P.Suite.Shape.Family("windows") == "rounded" and P.Get("shapes", "family") == 2, "the page reset took the page's shape")
    assert(#M.historyUndo == count + 1 and M.Undo() and P.Get("shapes", "windowsShape") == 4
        and P.Get("shapes", "controlsShape") == 4, "the page reset is not one undo step")
    assert(P.RestoreHistoryState(saved) and M.SyncExternalHistoryState())
    skin.Adapters.ApplyAll = applyAll
end
-- Round all windows shows as the windows' Rounded; a picked Square wins over it and leaves the Skin's switch on.
local roundWindows, windowsRow = skin.DB.geometry.roundWindows, shapeRows.windows
skin.DB.geometry.roundWindows = true
page:Refresh()
assert(windowsRow.items[3].selected, "Round all windows does not show as the windows' Rounded")
Click(windowsRow.items[2])
assert(P.Get("shapes", "windowsShape") == 2 and skin.DB.geometry.roundWindows == true and windowsRow.items[2].selected,
    "a picked Square did not win over Round all windows, or turned it off")
assert(M.Undo() and P.Get("shapes", "windowsShape") == 1, "the picked Square did not undo")
skin.DB.geometry.roundWindows = roundWindows
page:Refresh()
-- Reduced motion stops the fades: "Fade in windows" shows off then.
local motion = skin.DB.theme.reduceMotion
skin.DB.theme.reduceMotion = true
for _, row in ipairs(page.rows) do
    for _, button in ipairs(row.items) do
        if button.item.name == "Fade in windows" then
            assert(button.item.get() == false, "Fade in windows shows on under Reduced motion")
            local mode = skin.DB.theme.windowAnimations
            Click(button)
            assert(skin.DB.theme.windowAnimations == mode, "Fade in windows wrote under Reduced motion")
            assert(button.item.blocked and button.item.blocked() == "Disabled while Reduced motion is on.", "Fade in windows not blocked")
        end
    end
end
skin.DB.theme.reduceMotion = motion
-- ... and Current look takes that back too, without switching the module off again.
Click(page.cards[2])
assert(P.Set(offId, "enabled", true) and P.S.Config(offId).enabled == true, "could not switch on " .. offId)
local adopted
for field, value in pairs(offBefore) do
    if field ~= "enabled" and type(value) ~= "table" and P.S.Config(offId)[field] ~= value then adopted = field end
end
assert(adopted, offId .. " did not adopt the look when switched on")
-- An edit in a styled module unmarks the picked card; a click on it applies the look there again.
local worn = P.S.Config(offId)[adopted]
P.S.Config(offId)[adopted] = offBefore[adopted]
page:Refresh(true)
assert(not page.cards[2].selected, "the picked card stayed marked after " .. offId .. "." .. adopted .. " changed")
Click(page.cards[2])
assert(P.S.Config(offId)[adopted] == worn and page.cards[2].selected, "the picked card did not apply again")
Click(page.cards[1])
local offNow = P.S.Config(offId)
for field, value in pairs(offBefore) do
    if field ~= "enabled" and type(value) ~= "table" then
        assert(offNow[field] == value, "Current missed " .. offId .. "." .. field .. " of a module switched on after the pick")
    end
end
assert(offNow.enabled == true and (P.Suite.DB.suite.moduleLooks and P.Suite.DB.suite.moduleLooks[offId]) == offRecord,
    "Current switched " .. offId .. " off or kept its look record")
offNow.enabled = offEnabled
P.S.Config("bags").backgroundColor = prevColor
autoAccept, prompt = false, nil
do
    local steps, original = #M.historyUndo, skin.DB.theme.look
    local db, bags = P.Suite.DB.suite, P.S.Config("bags")
    local old = P.Suite.CopyValue(db)
    bags.enabled, bags.backgroundColor = true, "345678"
    local meter, chat = P.S.Config("damageMeter"), P.S.Config("chat")
    chat.enabled = true
    P.Suite.SuiteLooks.Records(db).damageMeter = "cleanModern"
    db.globalLook = "cleanModern"
    P.Suite.SuiteLooks.ApplyToConfig("damageMeter", meter, "midnight")
    chat.look, chat.panelColor = 4, "abcdef"
    assert(M.SyncExternalHistoryState())
    Click(page.cards[2])
    assert(prompt and skin.DB.theme.look == original and #M.historyUndo == steps, "look changed before override approval")
    local menu = Choices()
    local meterRow, chatRow
    for label, item in pairs(menu.checks) do
        assert(not item.read(), "opted in to replace without a choice")
        if label:find("Midnight Blue", 1, true) and label:find("Damage", 1, true) then meterRow = item end
        if label:find("Chat", 1, true) and label:find("Custom", 1, true) then chatRow = item end
    end
    assert(menu.titles[1] == "Midnight Dark" and meterRow and chatRow, "missing individual looks")
    menu.checks["Replace all"].toggle()
    assert(chatRow.read() and meterRow.read())
    menu.actions.Cancel()
    ReplaceAll(Choices()) -- A stale callback after dismissal is inert.
    assert(db.globalLook == "cleanModern" and meter.look == 1 and chat.look == 4 and #M.historyUndo == steps)
    Click(page.cards[2])
    local combat = P.Combat
    P.Combat = function() return true end
    Choices().actions["Apply and keep mine"]()
    P.Combat = combat
    assert(skin.DB.theme.look == original and #M.historyUndo == steps, "committed during combat")
    dropdown.set("midnightDark")
    menu = Choices()
    for label, item in pairs(menu.checks) do if label:find("Damage", 1, true) then item.toggle() end end
    assert(meter.look == 1 and chat.look == 4 and skin.DB.theme.look == original)
    Choices().actions["Apply and replace (1)"]()
    page:Refresh(true)
    assert(meter.look == 2 and chat.look == 4 and chat.panelColor == "abcdef" and bags.backgroundColor == "345678")
    assert(db.moduleLooks.chat == "midnightDark", "lost Chat's record")
    assert(meter.enabled == old.modules.damageMeter.enabled, "changed the enabled switch")
    assert(#M.historyUndo == steps + 1, "wrong undo count " .. #M.historyUndo .. " vs " .. steps)
    assert(page.spec.get() == "midnightDark", "missing card selection")
    assert(M.Undo() and P.S.Config("damageMeter").look == 1 and P.S.Config("chat").look == 4)
    assert(M.Redo() and P.S.Config("damageMeter").look == 2 and P.S.Config("chat").look == 4)
    prompt = nil
    dropdown.set("classColor")
    assert(prompt and Choices().checks["Chat (Custom)"], "dropdown silently excluded Chat after Redo")
    Choices().actions["Apply and keep mine"]()
    assert(skin.DB.theme.look == "classColor", "confirmed exceptions prevented the dropdown change")
    assert(P.S.Config("chat").panelColor == "abcdef" and P.S.Config("bags").backgroundColor == "345678")
    assert(M.Undo() and skin.DB.theme.look == "midnightDark")
    assert(M.Undo())
    page:Refresh(true)
    Click(page.cards[2])
    Choices().actions["Apply and keep mine"]()
    assert(P.S.Config("damageMeter").look == 1 and P.S.Config("chat").look == 4 and skin.DB.theme.look == "midnightDark")
    assert(P.Suite.DB.suite.moduleLooks.damageMeter == "midnightDark", "kept style would be lost on enable")
    prompt = nil
    Click(page.cards[2])
    assert(prompt, "cannot change the override decision for the selected look")
    Choices().actions.Cancel()
    prompt = nil
    Click(page.cards[1])
    assert(prompt and Choices().checks["Chat (Custom)"], "Current hid a retained Chat that would change")
    Choices().actions["Apply and keep mine"]()
    assert(page.spec.get() == "current" and P.S.Config("chat").look == 4 and P.S.Config("damageMeter").look == 1)
    assert(M.Undo() and skin.DB.theme.look == "midnightDark")
    page:Refresh(true)
    Click(page.cards[2])
    ReplaceAll(Choices())
    assert(P.S.Config("chat").look == 2 and P.S.Config("damageMeter").look == 2)
    prompt = nil
    Click(page.cards[3])
    assert(not prompt and skin.DB.theme.look == "midnight", "ordinary global change asked for confirmation")
    assert(M.Undo() and M.Undo())
    assert(M.Undo())
    P.Suite.DB.suite = old
    assert(M.SyncExternalHistoryState())
    page:Refresh(true)
end
-- Replace only Action Bars. The kept Chat must stay independent even across a
-- temporary match with the global palette. A fresh edit warrants a new choice.
do
    local db = P.Suite.DB.suite
    local original = assert(P.CaptureHistoryState())
    local bars, chat = P.S.Config("actionbars"), P.S.Config("chat")
    bars.enabled, chat.enabled = true, true
    assert(P.S.ApplyGlobalLook("cleanModern"))
    -- Setup can supply art and bar colours that differ from its global palette.
    local defaults = P.Suite.Presets.PageDefaults
    local reset = db.resetPreset
    db.resetPreset = { layout = "modernDark", look = "cleanModern" }
    bars.bar1BackgroundColor = "456789"
    local installed = P.Suite.CopyValue(db.modules)
    P.Suite.Presets.PageDefaults = function() return installed, "modernDark", nil, "cleanModern" end
    prompt = nil
    local applied
    P.SkinningLooks.Pick(skin, "midnightDark", page.frame, function() applied = true end)
    assert(applied and not prompt, "untouched setup styled as personal overrides")
    assert(P.Set("actionbars", "look", 1))
    -- The Action Bars card sets its buttons. A global pick also colours the
    -- bar backgrounds. Inherited backgrounds alone must not trigger a question.
    applied = false
    P.SkinningLooks.Pick(skin, "midnight", page.frame, function() applied = true end)
    assert(applied and not prompt, "asked to replace matching Action Bars because of an inherited background")
    bars.bar1BackgroundColor = "123456"
    P.SkinningLooks.Pick(skin, "midnight", page.frame, function() error("lost a personal background") end)
    assert(Choices().checks["Action Bars (Midnight Blue)"])
    Choices().actions.Cancel()
    P.Suite.Presets.PageDefaults, db.resetPreset = defaults, reset
    assert(P.Set("chat", "look", 1))
    prompt = nil
    Click(page.cards[2])
    local menu = Choices()
    assert(menu.checks["Chat (Midnight Blue)"])
    menu.checks["Action Bars (Midnight Blue)"].toggle()
    Choices().actions["Apply and replace (1)"]()
    assert(bars.look == 2 and chat.look == 1)
    for _, index in ipairs({ 5, 6, 7, 3, 4 }) do
        prompt = nil
        Click(page.cards[index])
        assert(prompt and Choices().checks["Chat (Midnight Blue)"], "hidden exception on " .. order[index])
        assert(not Choices().checks["Chat (Midnight Blue)"].read(), "previous exception was not offered")
        Choices().actions["Apply and keep mine"]()
        assert(bars.look == P.Suite.SuiteLooks.indexes[order[index]] and chat.look == 1, "kept choice lost on " .. order[index])
        if index == 7 then
            assert(bars.look == 5, "ModernUI2010 missed its flat module palette")
            db.moduleLooks.bags = "midnight"
            prompt = nil
            Click(page.cards[index])
            Choices().actions["Apply and keep mine"]()
            assert(chat.look == 1 and db.moduleLooks.bags == "modernUI2010", "keeping Chat skipped another module on reselect")
        end
        if index == 3 or index == 7 then
            assert(page.cards[index].note:GetText() == P.Tr("Review"), "no visible way to review the retained Chat")
            Click(page.cards[index])
            assert(prompt and Choices().checks["Chat (Midnight Blue)"], "existing exception missing on review")
            local replace = assert(Choices().checks["Replace all"], "Replace all missing for the only retained module")
            replace.toggle()
            assert(Choices().checks["Chat (Midnight Blue)"].read())
            Choices().actions.Cancel()
            assert(chat.look == 1 and db.keptLooks.chat, "Cancel discarded the saved Chat exception")
        end
    end
    assert(P.Set("actionbars", "slotColor", "123456"))
    dropdown.set("midnightDark")
    menu = Choices()
    local keptChat = assert(menu.checks["Chat (Midnight Blue)"], "Replace all excluded a previously kept Chat")
    assert(menu.checks["Action Bars (Custom)"] and not keptChat.read(), "kept Chat opted in automatically")
    menu.checks["Replace all"].toggle()
    assert(keptChat.read() and menu.checks["Action Bars (Custom)"].read() and chat.look == 1)
    menu.checks["Replace all"].toggle()
    assert(not keptChat.read() and not menu.checks["Action Bars (Custom)"].read())
    menu.checks["Replace all"].toggle()
    Choices().actions["Apply and replace (2)"]()
    assert(bars.look == 2 and chat.look == 2 and chat.panelColor == P.Suite.ChatLookPresets[2].panelColor,
        "Replace all left Chat on the previously kept palette")
    assert(not db.keptLooks or not db.keptLooks.chat)
    prompt = nil
    Click(page.cards[6])
    assert(not prompt and chat.look == 3, "Chat did not follow the next pick after Replace all")
    assert(M.Undo() and M.Undo())
    chat = P.S.Config("chat")
    assert(chat.look == 1 and P.Suite.DB.suite.keptLooks.chat, "undo lost the previous Chat exception")
    prompt = nil
    Click(page.cards[2])
    menu = Choices()
    assert(menu.checks["Chat (Midnight Blue)"] and menu.checks["Action Bars (Custom)"])
    menu.checks["Action Bars (Custom)"].toggle()
    Choices().actions["Apply and replace (1)"]()
    assert(chat.look == 1 and P.Suite.DB.suite.keptLooks.chat, "a partial replacement discarded Chat")
    prompt = nil
    -- After a reload, Current may be marked even though the saved named look is active.
    P.SkinningLooks.Pick(skin, "midnightDark", page.frame, function() error("skipped review on first click") end, false)
    assert(Choices().checks["Chat (Midnight Blue)"], "active look did not offer to replace Chat after reload")
    Choices().actions.Cancel()
    prompt = nil
    assert(P.Set("chat", "panelColor", "123456"))
    Click(page.cards[6])
    assert(prompt and Choices().checks["Chat (Custom)"], "silenced a genuine edit to a kept look")
    Choices().actions.Cancel()
    assert(P.RestoreHistoryState(original))
    assert(M.SyncExternalHistoryState())
    page:Refresh(true)
end
do
    local saved, key = assert(P.CaptureHistoryState()), "skin:theme.look"
    local default = skin.Database.CreateFactoryProfile().theme.look
    for _, custom in ipairs({ false, true }) do
        P.S.Config("chat").enabled = true
        prompt = nil
        dropdown.set("midnight")
        if prompt then ReplaceAll(Choices()) end
        prompt = nil
        if custom then assert(P.SetMany("chat", { look = 4, panelColor = "abcdef" })) end
        local expected = {}
        assert(P.Suite.SuiteLooks.ApplyToConfig("bags", expected, default))
        local previous = M.historyUndo[#M.historyUndo]
        assert(mod.rows.Changed(key) and mod.rows.Reset({ key }))
        assert(skin.DB.theme.look == default and not prompt and not mod.rows.Changed(key), "Style reset stalled")
        assert(P.S.Config("bags").backgroundColor == expected.backgroundColor, "Style reset skipped a follower")
        assert(not custom or P.S.Config("chat").panelColor == "abcdef", "Style reset replaced a personal look")
        assert(M.Undo() and skin.DB.theme.look == "midnight" and M.historyUndo[#M.historyUndo] == previous, "Style reset undo")
    end
    assert(P.RestoreHistoryState(saved) and M.SyncExternalHistoryState())
    page:Refresh(true)
end
-- Every visible global card must reach the Chat module, including a switch
-- from Clean Modern to ModernUI2010. The latter has a distinct blue accent.
do
    local saved = assert(P.CaptureHistoryState())
    local chat = P.S.Config("chat")
    chat.enabled, chat.windowWidth, chat.windowX = true, 517, 123
    assert(P.S.ApplyGlobalLook("midnightDark") and M.SyncExternalHistoryState())
    autoAccept = true
    for _, pair in ipairs({ { 3, 1 }, { 5, 6 }, { 6, 3 }, { 4, 5 }, { 7, 11 }, { 2, 2 } }) do
        local index, choice = pair[1], pair[2]
        Click(page.cards[index])
        local name = order[index]
        assert(P.Suite.DB.suite.globalLook == name and P.Suite.DB.suite.moduleLooks.chat == name and chat.look == choice,
            name .. " did not reach Chat")
        local preset = P.Suite.ChatLookPresets[choice]
        for _, field in ipairs({ "panelColor", "borderColor", "accentColor", "tabActiveColor", "inputColor" }) do
            assert(chat[field] == preset[field], name .. " left the old Chat " .. field)
        end
        assert(chat.windowWidth == 517 and chat.windowX == 123 and chat.enabled, name .. " changed Chat layout")
    end
    autoAccept = false
    assert(P.RestoreHistoryState(saved) and M.SyncExternalHistoryState())
    page:Refresh(true)
end
-- A stored record can name the requested palette while the module's actual
-- colors are still different. Check the real settings of every supported
-- module on every card, both enabled and disabled, without enabling it.
do
    local saved = assert(P.CaptureHistoryState())
    local looks, db = P.Suite.SuiteLooks, P.Suite.DB.suite
    local ids = {}
    for _, id in ipairs(P.Suite.SuiteOrder) do
        if looks.Supports(id) then ids[#ids + 1] = id end
    end
    -- HUD modules choose a source, not a numbered palette. Rejoin the skin
    -- without erasing the colors users can switch back to in the HUD page.
    local tracker, banner = P.S.Config("objectives"), P.S.Config("announcements")
    tracker.colorStyle, banner.colorStyle = 2, 2
    tracker.textColor, banner.subtitleColor = "776655", "224466"
    db.keptLooks = nil
    assert(M.SyncExternalHistoryState())
    local pageDefaults, authored = P.Suite.Presets.PageDefaults, P.Suite.CopyValue(db.modules)
    authored.announcements.subtitleColor = "112233"
    P.Suite.Presets.PageDefaults = function() return authored, "modernDark", nil, db.globalLook end
    prompt = nil
    Click(page.cards[2])
    P.Suite.Presets.PageDefaults = pageDefaults
    assert(prompt, "HUD custom sources bypassed the exceptions dialog")
    local hud = Choices()
    assert(hud.checks["Objective Tracker (Custom colors)"] and hud.checks["Announcements (Custom colors)"],
        "custom HUD source missing from replacement list")
    hud.checks["Objective Tracker (Custom colors)"].toggle()
    Choices().actions["Apply and replace (1)"]()
    assert(tracker.colorStyle == 1 and banner.colorStyle == 2 and db.keptLooks.announcements)
    Click(page.cards[2])
    ReplaceAll(Choices())
    assert(banner.colorStyle == 1 and not db.keptLooks and tracker.textColor == "776655" and banner.subtitleColor == "224466")
    assert(#ids >= 31, "incomplete global style coverage")
    local chat = P.S.Config("chat")
    chat.enabled, chat.look, chat.panelColor = false, 1, "ffcc00"
    looks.Records(db).chat = "midnightDark"
    assert(M.SyncExternalHistoryState())
    prompt = nil
    Click(page.cards[2])
    if prompt then ReplaceAll(Choices()) end
    assert(not chat.enabled and chat.look == 2 and chat.panelColor == "151719", "disabled Chat kept its old colors")
    assert(P.Set("chat", "enabled", true) and chat.look == 2, "stale record skipped Chat on enable")

    -- Toggling meter ownership rebuilds this page. The two client fixtures
    -- already exercise opposite owners, so preserve each one's meter switch.
    local meterOn = P.S.Config("damageMeter").enabled
    -- Same active palette with different setup defaults: a real pick still
    -- applies it even when the changed field is not a personal exception.
    local defaults = P.Suite.Presets.PageDefaults
    local setup = P.Suite.CopyValue(db.modules)
    setup.chat.panelColor, chat.panelColor = "234567", "234567"
    P.Suite.Presets.PageDefaults = function() return setup, "modernDark", nil, db.globalLook end
    prompt = nil
    dropdown.set("midnightDark")
    P.Suite.Presets.PageDefaults = defaults
    assert(not prompt and chat.panelColor == "151719", "same palette name hid setup color differences")

    for index = 2, #order do
        local key = order[index]
        for _, enabled in ipairs({ false, true }) do
            local prior = key == "midnight" and "foreverGlass" or "midnight"
            assert(looks.StyleProfile(P.Suite.DB, prior, true))
            for _, id in ipairs(ids) do
                if id ~= "damageMeter" then P.S.Config(id).enabled = enabled end
                db.moduleLooks[id] = key
            end
            tracker.colorStyle, banner.colorStyle = 2, 2
            db.keptLooks = looks.KeptStyles(db, { chat = true, bags = true })
            assert(M.SyncExternalHistoryState())
            prompt = nil
            Click(page.cards[index])
            assert(prompt, "silently skipped saved exceptions on " .. key)
            local menu = Choices()
            assert(menu.checks["Replace all"] and not menu.checks["Replace all"].read())
            menu.checks["Replace all"].toggle()
            assert(menu.checks["Replace all"].read())
            ReplaceAll(Choices())
            assert(db.globalLook == key and not db.keptLooks, "Replace all left an exception on " .. key)
            assert(tracker.colorStyle == 1 and banner.colorStyle == 1, "Replace all skipped a HUD source on " .. key)
            for _, id in ipairs(ids) do
                local c = P.S.Config(id)
                local expected = enabled
                if id == "damageMeter" then expected = meterOn end
                assert(c.enabled == expected and db.moduleLooks[id] == key, key .. " changed enable or missed record for " .. id)
                local actual = setmetatable({}, { __index = c })
                assert(not looks.ApplyToConfig(id, actual, key), key .. " skipped " .. id .. "." .. tostring(next(actual)))
            end
        end
    end
    print("All supported modules across six cards, on and off", #ids * 2 * (#order - 1))
    assert(P.RestoreHistoryState(saved) and M.SyncExternalHistoryState())
    page:Refresh(true)
end
-- A profile deleted and made anew under its name while the page is closed is another profile: Current look
-- goes back to the new one, never to the deleted one. An undo keeps the look the page opened with.
do
    local profiles, home = skin.Database, skin.Database.GetActiveProfileName()
    local saved = assert(P.CaptureHistoryState())
    local function Make()
        assert(profiles.CreateProfile("Made anew", false) and profiles.SetActiveProfile("Made anew"))
        return skin.DB.theme.look
    end
    Make()
    assert(skin.Theme.ApplyLook("midnightDark"))
    page:Refresh(true)
    assert(profiles.SetActiveProfile(home) and profiles.DeleteProfile("Made anew"))
    local fresh = Make()
    assert(fresh ~= "midnightDark" and M.SyncExternalHistoryState())
    autoAccept = true
    Click(page.cards[7])
    Click(page.cards[1])
    assert(skin.DB.theme.look == fresh, "Current look brought back a deleted profile's look: " .. skin.DB.theme.look)
    Click(page.cards[7])
    assert(M.Undo())
    page:Refresh(true)
    assert(page.cards[1].selected, "an undo lost the look the page opened with")
    -- An own style based on a look: Current look also brings back which control shape that look has, so buttons that
    -- followed the Suite's shape follow it again.
    assert(profiles.SetActiveProfile(home) and profiles.DeleteProfile("Made anew") and Make())
    local geometry, button = skin.Geometry, { useControlShape = true }
    geometry.SetSuiteShapes(nil, "slanted", 3, 1, false, false)
    assert(skin.Theme.ApplyLook("midnight") and skin.Theme.SetColor("accent", .9, .2, .3, 1))
    page:Refresh(true)
    -- One picture draws every profile's style: a switch repaints it and builds nothing.
    local window, regions, children = picture.window, select("#", picture.window:GetRegions()), select("#", picture:GetChildren())
    local function Repainted()
        page.spec.paint(page.cards[1].card, picture)
        local accent = skin.DB.theme.colors.accent
        for _, region in ipairs({ window:GetRegions() }) do
            if region.GetText and region:GetText() == "x" then assert(region:GetTextColor() == accent[1], "the picture kept old colors") end
        end
        return picture.window == window and window:IsShown() and select("#", window:GetRegions()) == regions
            and select("#", picture:GetChildren()) == children
    end
    assert(Repainted(), "another profile's Current look built a second picture")
    local shape = geometry.Resolve(button).shape
    assert(shape == "slantcap1" and M.SyncExternalHistoryState(), "the buttons do not follow the Suite's shape: " .. shape)
    Click(page.cards[7])
    assert(skin.Theme.SetColor("accent", .8, .7, .4, 1) and M.SyncExternalHistoryState())
    Click(page.cards[1])
    assert(skin.DB.theme.look == "custom" and geometry.Resolve(button).shape == shape,
        "Current look turned the buttons' shape into a hand edit: " .. geometry.Resolve(button).shape)
    geometry.SetSuiteShapes()
    autoAccept = false
    assert(profiles.SetActiveProfile(home) and profiles.DeleteProfile("Made anew"))
    assert(P.RestoreHistoryState(saved) and M.SyncExternalHistoryState())
    page:Refresh(true)
    assert(Repainted(), "going back to a profile built another picture")
end
-- The accent wears the class color over an own red. After any card, Current keeps the red under the switch.
do
    local saved, profileName = assert(P.CaptureHistoryState()), P.Suite.Database.GetActiveProfileName
    assert(skin.Theme.SetColor("accent", 1, 0, 0, 1) and skin.Theme.SetClassColor("accent", true))
    P.Suite.Database.GetActiveProfileName = function() return "own accent" end -- Looks remembers this profile's look afresh
    assert(M.SyncExternalHistoryState())
    page:Refresh(true)
    autoAccept = true
    for _, index in ipairs({ 2, 4 }) do
        Click(page.cards[index])
        Click(page.cards[1])
        assert(page.cards[1].selected and skin.DB.theme.classColors.accent, "Current lost the Class color switch")
        assert(skin.Theme.SetClassColor("accent", false))
        local accent = skin.DB.theme.colors.accent
        assert(accent[1] == 1 and accent[2] == 0 and accent[3] == 0,
            "Current lost the own accent under Class color: " .. table.concat(accent, ", "))
        page:Refresh(true)
        assert(skin.Theme.SetClassColor("accent", true))
        page:Refresh(true)
        assert(page.cards[1].selected, "switching Class color off and on unmarked Current")
    end
    autoAccept, P.Suite.Database.GetActiveProfileName = false, profileName
    assert(P.RestoreHistoryState(saved) and M.SyncExternalHistoryState())
    page:Refresh(true)
end
P.AnchoredContextMenu = anchored
local combat = P.Combat
P.Combat = function() return true end
Click(page.cards[2])
assert(skin.DB.theme.look == original, "card applied in combat")
P.Combat = combat
local preview = ui.skinPreview
preview.section:SetWidth(630)
preview.Layout()
assert(preview.merchant and preview.merchant:IsShown() and not preview.panel:IsShown(), "merchant did not replace sample content")
assert(not (preview.grip and preview.grip:IsShown()), "the merchant shows the sample's resize grip")
preview.SetSample("dropdown")
assert(not preview.merchant:IsShown() and preview.menu:IsShown(), "sample menu could not switch away from merchant")
preview.SetSample("active")
assert(preview.merchant:IsShown() and not preview.menu:IsShown(), "merchant did not come back")
Click(page.wide)
assert(not preview.merchant:IsShown() and preview.panel:IsShown(), "detail preview did not come back")
assert(not page.active and ui.inspector:IsShown() and ui.elementPanel:IsShown(), "wide button did not open Style")
Orders()
local tabs = assert(ui.skinTabs)
local descriptions = { style = "Style, palette, motion", windows = "Window controls and layout", addons = "Integrations and addon windows" }
for index, value in ipairs({ "looks", "style", "windows", "addons" }) do
    Click(tabs.buttons[index])
    assert(tabs:GetValue() == value, "wrong tab " .. value)
    assert(page.active == (value == "looks"), "wrong column " .. value)
    if not page.active then
        local panel = ui.elementPanel
        if P.ElementList.BuildRest(panel) then P.ElementList.Layout(panel) end
        local first = assert(panel.order[1], "empty visible list on " .. value).def
        assert(first.home == mod.homes.HomeOf("skin"), "wrong first home on " .. value)
        assert(first.sub == descriptions[value], "wrong master row description on " .. value)
        local listed = {}
        for _, row in ipairs(panel.order) do
            local home = row.def.home
            assert(home and not listed[home.key], "duplicate visible home on " .. value)
            listed[home.key] = true
            if P.T.editorType and row.def.sub ~= "All plates" then
                assert(row.def.sub and row.detail == P.Tr(row.def.sub) and not rawget(row, "sub"),
                    "wrong tooltip detail for " .. home.key .. " on " .. value)
            else
                assert(row.sub and row.sub:IsShown(), "missing sub-line " .. home.key)
            end
            if home.switch then assert(row.switch and row.switch:IsShown(), "missing switch " .. home.key) end
        end
        for _, home in ipairs(mod.homes.List()) do
            local expected = P.EditorHomesList.Shows(mod, home, value, mod.rows.SuiteFont())
            assert((listed[home.key] == true) == expected, "wrong visible home " .. home.key .. " on " .. value)
        end
        -- Its switch is skin:enabled on every tab, so its name never narrows it to one tab.
        assert(first.home.label == "Whole style" and first.label == "Whole style" and panel.order[1].text:GetText() == "Whole style",
            "wrong master row on " .. value)
        assert(not ui.elementPanel.filterOn and not ui.elementPanel.globalRow, "old list controls still visible")
    end
end
Click(tabs.buttons[3])
ui.skinPreview.links[ui.skinPreview.nav]()
assert(tabs:GetValue() == "style" and select(2, mod.nav.Current()) == "lists", "cross-tab preview did not open Rows and lists")
Click(tabs.buttons[1])
assert(mod.nav.Reveal("skin:skins.gameMenu", { quiet = true }) and not page.active and tabs:GetValue() == "windows",
    "search did not leave Looks for Windows")
for tag, part in pairs({ title = "titleButtons", rows = "lists", window = "window", tabs = "buttons" }) do
    Click(tabs.buttons[1])
    Click(preview.merchant[tag])
    assert(not page.active and tabs:GetValue() == "style" and select(2, mod.nav.Current()) == part, "wrong target for " .. tag)
end
for _, key in ipairs({ "skin:coverage.character", "skin:skins.gameMenu", "skin:addonSkins.aceGUI" }) do
    assert(mod.nav.Reveal(key, { quiet = true }), "checklist missing " .. key)
    local row = assert(mod.allSettings.Current(ui).rowByKey[key])
    local widget = assert(row.widgets[1], "no checkbox for " .. key)
    local was = P.SkinningStore.Value(key)
    widget:SetChecked(not was)
    Click(widget)
    assert(P.SkinningStore.Value(key) == not was, "checklist did not toggle " .. key)
    assert(M.Undo() and P.SkinningStore.Value(key) == was, "checklist did not undo " .. key)
end
assert(mod.nav.Reveal("skin:font.path", { quiet = true }))
local font = mod.allSettings.Current(ui)
assert(font.part.home.key == "fonts" and font.rowByKey["skin:font.path"].widgets[1], "custom font editor missing")
-- Two settings a new profile leaves unset: each edit shows as changed and resets to what a new profile does.
do
    local Store, theme = P.SkinningStore, skin.DB.theme
    local animations = theme.menuAnimations
    local function Resets(path, value, default)
        local key = "skin:" .. path
        local row = assert(Store.Row(key))
        assert(row.get() == default, path .. " does not start at its default")
        row.set(value)
        assert(row.get() == value and Store.Changed(key), path .. " does not show as changed")
        assert(Store.Reset({ key }) and row.get() == default and not Store.Changed(key)
            and not (skin.DB.menuEdits and skin.DB.menuEdits[path]), path .. " did not reset")
    end
    theme.readableValues, theme.windowAnimations = nil, nil
    Resets("theme.readableValues", true, false)
    theme.menuAnimations = false
    Resets("theme.windowAnimations", "extended", "off")
    theme.menuAnimations = nil
    assert(skin.Theme.GetWindowAnimationMode() == "subtle", "reset window animations stopped following the menu animations")
    Resets("theme.windowAnimations", "off", "subtle")
    theme.menuAnimations = animations
end
-- The Micro Bar's gaps: beside the damage meter (the Retail factory placement) they reset to the ones aligned to
-- that panel, on a moved bar to the style's; a bar that resets its place too gets the aligned ones back.
do
    local Store, micro = P.SkinningStore, skin.DB.icons.microMenu
    local saved = P.Suite.CopyValue(micro)
    local factory = skin.Database.CreateFactoryProfile().icons.microMenu
    local style = skin.MicroMenuPresetValues[factory.preset]
    for key, value in pairs(factory) do micro[key] = value end
    local function Resets(wanted, placed)
        for _, name in ipairs({ "spacing", "padding" }) do
            local key = "skin:icons.microMenu." .. name
            Store.Row(key).set(8)
            assert(Store.Changed(key) and Store.Reset({ key, placed }) and micro[name] == wanted[name] and not Store.Changed(key),
                "the Micro Bar's " .. name .. " reset to " .. micro[name])
        end
    end
    Resets(flavor == "Mainline" and factory or style)
    micro.layoutX = factory.layoutX + 100
    Resets(style)
    if flavor == "Mainline" then
        assert(factory.spacing ~= style.spacing and factory.padding ~= style.padding)
        Resets(factory, "skin:icons.microMenu.layoutX")
    end
    for key, value in pairs(saved) do micro[key] = value end
end
do
    local store = P.SkinningStore
    local saved = skin.CopyValue(skin.DB)
    for _, name in ipairs({ "midnight", "midnightDark", "foreverGlass", "cleanModern", "classColor", "modernUI2010", "arcane", "carbon", "titanium" }) do
        assert(skin.Theme.StyleProfile(skin.DB, name))
        store.Row("skin:theme.preset").set("ember")
        assert(store.Changed("skin:theme.preset"), name .. " lost the palette change mark")
        assert(store.Reset({ "skin:theme.preset" }))
        assert(skin.DB.theme.preset == skin.LookPresets[name].palette and not store.Changed("skin:theme.preset"),
            name .. " palette was not restored")
        assert(skin.DB.theme.look == name, name .. " style was not restored")
    end
    for key, value in pairs(saved) do skin.DB[key] = value end
end
print("Skinning cards and chips", #order, chips)
