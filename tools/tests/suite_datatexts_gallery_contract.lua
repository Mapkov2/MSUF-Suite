local root = assert(arg[1]):gsub("\\", "/")
arg[4] = "fixture"
local F = dofile(root .. "/tools/tests/suite_menu_geometry_contract.lua")
local M, P, mw = F.M, F.P, F.mw
local PAGE, ID = "suite_dataTexts", "dataTexts"
local SECTION = PAGE .. "_presets"
-- The DataTexts page on the editor shell (pattern v2): the preset gallery ("+ Add bar", a bar's
-- "Apply preset to this bar") opens as the editor's wide overlay over the parts list and the
-- inspector (P3, owner 2026-12-01: an overlay, not a page that replaces the editor); its Back, Esc
-- and the page Back close it and the editor keeps its bar, part and scroll. "All bars" is the first
-- scope tab. This replaces the old workspace deck checks one to one.

local built, build = {}, P.DataTextsShell.Build
P.DataTextsShell.Build = function(ctx, ...)
    local result = build(ctx, ...)
    built[ctx.entry] = ctx
    return result
end
local mod = assert(P.EditorRegistry.Modules()[ID], "DataTexts has no editor module")

local function Ctx()
    assert(M.activeKey == PAGE, "Back left DataTexts")
    return assert(built[M.cache[PAGE]])
end
local function Shell() return assert(Ctx().dataTextShell, "the DataTexts editor is not shown") end
local function Scope() return P.EditorRegistry.Scope(mod) end

local function Click(button)
    assert(button and button:IsVisible() and button:IsEnabled(), "expected an available menu button")
    F.MenuWorld.FireScript(button, "OnClick")
    mw:RunTimers(1000)
end

-- The open gallery overlay (id "addBar" or "presets") and its cards.
local function Gallery(id)
    assert(Ctx().dataTextShell and mod.overlay.IsOpen(), "the preset gallery overlay is not open")
    local content = mod.overlay.Current()
    assert(not id or content.overlay == id, "the wrong gallery opened: " .. tostring(content.overlay))
    assert(content.special and content.special.dataTextCards, "the gallery overlay has no cards")
    return content.special.dataTextCards, content
end

local function CheckCards(stacked, cards)
    cards = cards or Gallery()
    local first, second = cards[1], cards[2]
    for _, card in ipairs(cards) do
        assert(card.title:GetParent() == card.frame and card.preview.host:GetParent() == card.frame
            and card.description:GetParent() == card.frame and card.button:GetParent() == card.frame,
            "preset and its add button are not grouped in the same card")
        local point, relative = card.button:GetPoint()
        assert(point == "BOTTOMLEFT" and relative == card.frame, "add button is outside its card's layout")
    end
    local _, _, _, firstX, firstY = first.frame:GetPoint()
    local _, _, _, secondX, secondY = second.frame:GetPoint()
    if stacked then
        assert(firstX == secondX and secondY < firstY - first.frame:GetHeight(), "narrow presets do not stack")
    else
        assert(firstY == secondY and secondX > firstX + first.frame:GetWidth(), "wide presets do not have a visible gutter")
        assert(first.frame:GetHeight() == second.frame:GetHeight(), "paired add buttons are not aligned")
    end
end

-- The control of a setting's row in the shown All settings panel (nil when the row is not shown).
local function RowControl(key)
    local panel = mod.allSettings.Current(Shell())
    local row = panel and panel.rowByKey[key]
    if not (row and row.frame:IsShown()) then return nil end
    return row.widgets[1]
end

local function FindSetting(frame, key)
    local meta = P.HM.GetControlSearchMeta(frame)
    if meta and meta.settingKey == "msufsuite.dataTexts." .. key then return frame end
    for _, child in ipairs({ frame:GetChildren() }) do
        local match = FindSetting(child, key)
        if match then return match end
    end
end

-- 1. "+ Add bar" opens the gallery overlay over the editor; its Back and the page Back close it and
-- the editor keeps its bar, part and scroll. "All bars" is the first tab.
local config = P.S.Config(ID)
config.barIds = "1,2"
assert(M.SelectPage(PAGE))
mw:RunTimers(1000)
local scopes = mod.registry.Scopes()
assert(scopes[1] == "allBars" and scopes[2] == "bar1" and scopes[3] == "bar2" and #scopes == 3,
    "the scope tabs are not All bars followed by the configured bars")
mod.adapter.SetScope("bar2")
local previousPart = select(2, mod.nav.Current())
assert(mod.nav.SelectPart("place3"))
local beforeGallery = M.GetPageHistoryState()
assert(beforeGallery.previousPage == (M.PageNavigation and PAGE or "home"), "wrong visit before gallery")
mw:RunTimers(200)
M.scrollFrame:SetVerticalScroll(67)
local editor = Shell()
Click(editor.topActions.addBar)
local _, content = Gallery("addBar")
assert(Shell() == editor and mod.overlay.frame:IsShown(), "the gallery replaced the editor instead of opening over it")
Click(mod.overlay.frame.back)
assert(not mod.overlay.IsOpen() and Shell() == editor, "the overlay's Back did not close the gallery")
assert(Scope() == "bar2" and Shell().inspectedKey == "place3", "the gallery lost the bar and place")
assert(M.scrollFrame:GetVerticalScroll() == 67, "the gallery moved the editor scroll")
Click(editor.topActions.addBar)
assert(Gallery("addBar") and mod.overlay.Current() == content, "the gallery was built twice")
Click(M.pageHistoryBackButton)
assert(not mod.overlay.IsOpen() and M.activeKey == PAGE, "the page Back did not close the gallery first")
local afterGallery = M.GetPageHistoryState()
assert(afterGallery.previousPage == beforeGallery.previousPage and afterGallery.backCount == beforeGallery.backCount
    and afterGallery.forwardCount == beforeGallery.forwardCount, "local Back consumed the Menu2 page history")
if M.PageNavigation then
    Click(M.pageHistoryBackButton)
    assert(M.activeKey == PAGE and select(2, mod.nav.Current()) == previousPart, "Back skipped the last place")
    Click(M.pageHistoryForwardButton)
    assert(Scope() == "bar2" and Shell().inspectedKey == "place3", "Forward lost the selected place")
end

-- 2. All bars is a scope tab; the minimized windows part keeps its anchor grid and works while
-- the module is off.
mod.adapter.SetScope("allBars")
mw:RunTimers(200)
assert(Scope() == "allBars" and Shell().selector, "All bars is missing from the top of the page")
assert(mod.nav.Reveal("minimizedWindowsPoint", { quiet = true }), "the taskbar position is not revealable")
mw:RunTimers(200)
local position = assert(RowControl("minimizedWindowsPoint"), "taskbar position control missing")
assert(config.showMinimizedWindows == false and position:GetValue() == 8, "legacy taskbar defaults changed")
local wasEnabled = config.enabled
assert(P.S.Set(ID, "enabled", false))
mw:RunTimers(1000)
local restore = F.env.CreateFrame("Button", nil, F.env.UIParent)
F.MenuWorld.FireVisibilityScripts(restore)
restore:SetSize(154, 26)
restore:SetPoint("CENTER", F.env.UIParent, "CENTER")
restore:Hide()
P.Suite.MinimizedWindows.Track(restore)
restore:Show()
assert(P.S.Set(ID, "showMinimizedWindows", true))
local _, strip = restore:GetPoint()
assert(strip:GetPoint() == "BOTTOM", "the default taskbar is not on the bottom edge")
-- The position is an anchor grid: its top right cell stores choice 3.
assert(position.cells and position.cells[3].value == 3, "the taskbar position is not an anchor grid")
F.MenuWorld.FireScript(position.cells[3], "OnClick", "LeftButton")
assert(config.minimizedWindowsPoint == 3 and strip:GetPoint() == "TOPRIGHT",
    "the menu did not save the position and move the docked window")
restore:Hide()
assert(P.S.Set(ID, "showMinimizedWindows", false))
assert(P.S.Set(ID, "enabled", wasEnabled))

-- 3. The gallery's cards pair up in the overlay and stack in a narrow one; a window rebuild keeps
-- the editor's scope; the overlay's Back closes it.
M.pageBackStack = {}
M.RefreshPageHistoryNav()
Click(Shell().topActions.addBar)
local cards, content = Gallery()
CheckCards(content.width - 16 < 570, cards)
-- Exercise both sides of the responsive breakpoint regardless of the initial menu window.
for _, width in ipairs({ 440, 720 }) do
    local holder = F.env.CreateFrame("Frame", nil, F.env.UIParent)
    holder:SetSize(width, 900)
    local widget, bind = nil, M.BindDropdownAt
    M.BindDropdownAt = function(...)
        widget = bind(...)
        return widget
    end
    local _, sized = P.DataTextPresetPage.BuildInto(Ctx(), holder, 0, width, nil, P.DataTextPage.WorkspaceState)
    M.BindDropdownAt = bind
    if P.supportsDropdownPreview then
        local state = P.DataTextPage.WorkspaceState()
        local card = sized[1].preset.id ~= "antique" and sized[1] or sized[2]
        local key = "bar" .. card.bar .. "Look"
        local before, stored = card.config[key], state.look
        for _, look in ipairs({ 3, 5 }) do
            assert(widget._msuf2DropdownPaint, "preset look selector offers no hover preview")
            widget._msuf2DropdownPaint(look)
            assert(card.config[key] == look and state.look == stored, "hover did not paint the preset card independently")
        end
        widget._msuf2DropdownPaint(nil)
        assert(card.config[key] == before and state.look == stored, "cancel left a trial look on the preset card")
    end
    CheckCards(width == 440, sized)
end
assert(not mod.overlay.frame.done:IsShown(), "two buttons close the same gallery")
Click(mod.overlay.frame.back)
assert(not mod.overlay.IsOpen(), "Back did not close the gallery")
local normal = M.cache[PAGE]
assert(M.MaximizeSlashMenuWindow())
mw:RunTimers(1000)
assert(M.cache[PAGE] ~= normal and Scope() == "allBars" and Shell(), "a maximized rebuild lost the All bars view")
assert(M.MinimizeSlashMenuWindow())
mw:RunTimers(1000)
assert(not M.frame:IsShown() and M.minimizedBar:IsShown(), "fixture did not minimize the window")
assert(M.RestoreMinimizedSlashMenu())
mw:RunTimers(1000)
assert(Scope() == "allBars" and Shell(), "restoring the window lost the All bars view")

-- 4. The rebuilt editor (above) opens the gallery in a new overlay over its own inspector
-- (EditorOverlay.Open), and the cards show their buttons' state at once, without a page refresh
-- (EditorOverlay.Special runs their refreshers when it builds or opens them).
local nextBar = P.Suite.DataTextNextBarID
P.Suite.DataTextNextBarID = function() return nil end
assert(P.DataTextPage.OpenGallery(nil), "the gallery did not open on the rebuilt editor")
assert(mod.overlay.frame:GetParent() == Shell().inspector:GetParent() and mod.overlay.frame:IsVisible(),
    "the gallery opened in the old editor's overlay")
for _, card in ipairs((Gallery("addBar"))) do
    assert(not card.button:IsEnabled(), "a card's button showed its state only after a page refresh")
end
P.DataTextPage.CloseGallery()
P.Suite.DataTextNextBarID = nextBar
-- A preset adds a bar and opens it; its preview shows the compass sample. The new bar starts in the
-- shared style its card shows; a preset with a style of its own (Modern) keeps that one.
assert(P.S.SetMany(ID, { look = 1, fontSize = 18, gap = 9, backgroundOpacity = 40 }))
Click(Shell().topActions.addBar)
local gallery = Gallery("addBar")
local function Style(card)
    local own = "bar" .. card.bar
    return card.config[own .. "Look"], card.config[own .. "FontSize"], card.config[own .. "Gap"], card.config[own .. "BackgroundOpacity"]
end
for _, card in ipairs(gallery) do
    local look, size, gap, opacity = Style(card)
    if card.preset.id == "modern" or card.preset.id == "microMenu" then
        assert(look == 5 and size == 12 and gap == 0 and opacity == 92, card.preset.id .. " lost its own style")
    elseif card.preset.id ~= "antique" then
        assert(look == 1 and size == 18 and gap == 9 and opacity == 40, card.preset.id .. " ignores the shared style")
    end
end
local previousShell = Shell()
Click(gallery[1].button)
local created = P.Suite.DataTextBarIDs(config)[3]
assert(created and Scope() == "bar" .. created and Shell(), "adding a preset did not open the new bar editor")
do
    local own = "bar" .. created
    assert(config[own .. "Look"] == 1 and config[own .. "FontSize"] == 18 and config[own .. "Gap"] == 9
        and config[own .. "BackgroundOpacity"] == 40, "the new bar did not take the shared style")
end
-- The host can deliver already queued native size events after detaching the old page wrapper.
-- Only the new shell lays out its inspector and builds fields for the newly created bar.
do
    local current = Shell()
    assert(current ~= previousShell and current.ctx.wrapper:GetParent() and not previousShell.ctx.wrapper:GetParent())
    local paints, refresh = {}, mod.inspector.Refresh
    mod.inspector.Refresh = function(ui, ...)
        paints[ui] = (paints[ui] or 0) + 1
        return refresh(ui, ...)
    end
    local function Resize(ui)
        ui.body:SetSize(840, 530)
        F.MenuWorld.FireScript(ui.body, "OnSizeChanged", 840, 530)
        local preview = ui.preview.host
        F.MenuWorld.FireScript(preview, "OnSizeChanged", preview:GetWidth(), preview:GetHeight())
    end
    local widthKey = "bar" .. created .. "Width"
    assert(not previousShell.dataTextFields.fields[widthKey], "the previous bar already owns the new bar's width")
    Resize(previousShell)
    Resize(current)
    mod.inspector.Refresh = refresh
    assert(not paints[previousShell] and not previousShell.dataTextFields.fields[widthKey],
        ("a retired resize repainted its inspector %d times or allocated the new width field (%s)")
            :format(paints[previousShell] or 0, tostring(previousShell.dataTextFields.fields[widthKey] ~= nil)))
    assert(paints[current] and current.dataTextFields.fields[widthKey], "the current bar did not lay out its editor")
end
local compassChoice = assert(P.DataTextsSourcePicker.Choices("compass")[1])
assert(compassChoice.available and compassChoice.key == "compass" and compassChoice.index == P.Suite.DataTextSourceIndex.compass)
do
    local sources, index = P.Suite.DataTextSources, compassChoice.index
    local original = sources[index]
    sources[index] = "Цель"
    local match = P.DataTextsSourcePicker.Choices(" цЕЛЬ ")[1]
    assert(match and match.index == index, "localized data source missing")
    sources[index] = original
end
local prefix = "bar" .. created
assert(P.S.SetMany(ID, { [prefix .. "Slot1"] = compassChoice.index, [prefix .. "Width"] = 650, [prefix .. "Height"] = 28 }))
mw:RunTimers(200)
local preview = assert(Shell().preview, "the editor has no preview")
preview:Refresh()
local previewSlot = preview.slots[1]
assert(previewSlot.dataCompass.showing and not previewSlot.label:IsShown(), "the panel preview lost the compass strip")
assert(P.Suite.Compass.SlotText(previewSlot) == "90\194\176", "the preview did not use the static sample")

-- 5. Inactive source settings stay searchable and locked, including a cached control
-- after a source switch. Only the Micro Menu place displays and enables its controls.
local soundKey, labelKey = prefix .. "Slot1MenuSound", prefix .. "Slot1MenuLabel"
assert(mod.nav.SelectPart("place1", { tab = "all", group = "menu" }) ~= false)
mw:RunTimers(200)
assert(not RowControl(soundKey) and not RowControl(labelKey), "DB-4 compass shows micro menu controls")
assert(P.S.Set(ID, prefix .. "Slot1", P.Suite.DataTextSourceIndex.microMenu))
mw:RunTimers(1000)
assert(mod.nav.Reveal(soundKey, { quiet = true }))
local greyed = assert(RowControl(soundKey))
assert(greyed:IsEnabled() and P.S.Set(ID, prefix .. "Slot1", compassChoice.index))
mw:RunTimers(1000)
assert(greyed and not greyed:IsEnabled(), "the compass place left the menu sound editable")
assert(not greyed:IsVisible() and not RowControl(labelKey), "DB-4 stale micro menu controls")
local open, why = P.Gates[ID](nil, labelKey)
assert(open == false and why and why:find("Micro menu", 1, true), "the greyed menu label row does not say why")
assert(mod.nav.Reveal(labelKey, { quiet = true }), "search lost the inactive menu label")
assert(mod.allSettings.Current(Shell()).rowByKey[prefix .. "Slot1"].frame:IsVisible()
    and not RowControl(labelKey), "inactive option search must land on the data picker")
mw:RunTimers(200)
assert(P.S.Set(ID, prefix .. "Slot1", P.Suite.DataTextSourceIndex.microMenu))
mw:RunTimers(1000)
assert(mod.nav.Reveal(labelKey, { quiet = true }), "the Micro Menu place did not reveal its menu label")
assert(mod.nav.Reveal(soundKey, { quiet = true }), "the Micro Menu place did not reveal its sound setting")
mw:RunTimers(200)
local sound = assert(RowControl(soundKey), "the selected Micro Menu slot did not offer its sound setting")
assert(config[soundKey] == true and sound:GetChecked(), "the menu sound option was not checked by default")
local target = P.DataTextSearchTarget({ key = soundKey })
assert(target == PAGE .. "_place1_menu", "search did not point to the menu sound option: " .. tostring(target))
sound:Click()
assert(config[soundKey] == false, "the sound option did not save the disabled value")

-- UX12 E3: a "Hide when" box that the bar's Visibility already decides is greyed and names where it is set;
-- the other boxes stay open.
do
    local visibility = config[prefix .. "Visibility"]
    assert(P.S.Set(ID, prefix .. "Visibility", P.Suite.DataTextVisibility.OUT_OF_COMBAT))
    local open, why = P.Gates[ID](nil, prefix .. "LoadCondHideInCombat")
    assert(open == false and why and why:find("Visibility", 1, true), "E3: a box the Visibility decides stays editable")
    assert(P.Gates[ID](nil, prefix .. "LoadCondHideMounted") ~= false, "E3: an open box was greyed")
    assert(P.S.Set(ID, prefix .. "Visibility", P.Suite.DataTextVisibility.ALWAYS))
    assert(P.Gates[ID](nil, prefix .. "LoadCondHideInCombat") ~= false, "E3: the box stayed greyed under Always")
    local cond = prefix .. "LoadCond"
    local health = cond .. "ShowWhenInjured"
    local saved = { [health] = P.Get(ID, health), [cond .. "HideNoTarget"] = P.Get(ID, cond .. "HideNoTarget") }
    -- The fixture has no text layout. Wrap just the real editor's note at the narrow inspector width.
    local rows, part, group = mod.rows, mod.registry.HomeOf(cond .. "HideNoTarget")
    local spec, note, noteY
    local makeText = P.Text
    for _, item in ipairs(rows.Plan(part, group, prefix, rows.SuiteFont())) do
        if item.editor == "hideWhen" then spec = item end
    end
    local width = 260
    P.Text = function(parent, value, x, y, room, ...)
        local label = makeText(parent, value, x, y, room, ...)
        if value == "" and room == width and y < 0 then
            note, noteY = label, y
            function label:GetStringHeight()
                return 14 * math.max(1, math.ceil(#(self:GetText() or "") * 8 / self:GetWidth()))
            end
        end
        return label
    end
    local row = rows.Build({ ctx = Ctx(), ui = Shell(), part = part, parent = Shell().inspector, scope = prefix,
        width = width + P.EditorSettingRows.RESET_SLOT + P.T.indent, sectionId = rows.SectionId(part, group) }, assert(spec))
    P.Text = makeText
    local function CheckNote(mode, injury)
        rows.Refresh(row)
        local text = note:GetText() or ""
        assert((text:find(P.Tr("Visibility"), 1, true) ~= nil) == mode
            and (text:find(P.Tr("Show only below 100% health"), 1, true) ~= nil) == injury, "wrong Hide when explanation")
        assert(mode or injury or text == "", "Hide when hint stayed visible")
        local height = note:GetStringHeight()
        assert(not injury or height > 14, "the long hint did not wrap")
        assert(row.height == math.ceil(-noteY + height) + P.T.spacing.xs and row.frame:GetHeight() == row.height,
            "wrapped Hide when hint does not fit its row: " .. text)
    end
    CheckNote(false, false)
    assert(P.S.SetMany(ID, { [health] = true, [cond .. "HideNoTarget"] = true }))
    for _, suffix in ipairs({ "HideNoTarget", "HideOutOfCombat", "HideOutOfCombatNoTarget" }) do
        local enabled, reason, key, turnOff = P.Gates[ID](nil, cond .. suffix)
        assert(enabled == false and key == health and turnOff == true
            and reason:find(P.Tr("Show only below 100% health"), 1, true), "missing health dependency for " .. suffix)
    end
    CheckNote(false, true)
    assert(P.Gates[ID](nil, cond .. "HideMounted") and P.Gates[ID](nil, health))
    assert(P.Gates[ID](nil, "bar1LoadCondHideNoTarget"), "health lock leaked to another bar")
    assert(P.S.Set(ID, prefix .. "Visibility", P.Suite.DataTextVisibility.IN_COMBAT))
    local _, _, owner = P.Gates[ID](nil, cond .. "HideOutOfCombat")
    assert(owner == prefix .. "Visibility", "combat mode lost precedence")
    CheckNote(true, true)
    CheckNote(true, true)
    assert(P.S.Set(ID, health, false))
    assert(P.Gates[ID](nil, cond .. "HideNoTarget") and config[cond .. "HideNoTarget"] == true)
    assert(not P.Gates[ID](nil, cond .. "HideOutOfCombat"), "turning off health unlocked a mode rule")
    CheckNote(true, false)
    assert(P.S.Set(ID, prefix .. "Visibility", P.Suite.DataTextVisibility.ALWAYS))
    assert(P.Gates[ID](nil, cond .. "HideOutOfCombat") and P.Gates[ID](nil, cond .. "HideOutOfCombatNoTarget"))
    CheckNote(false, false)
    row.frame:Hide()
    assert(P.S.SetMany(ID, saved))
    P.S.Set(ID, prefix .. "Visibility", visibility)
end

-- 6. Preset search hits and links (suite_dataTexts_presets, bar<N>_presets) open the gallery; a
-- setting's id from the gallery returns to the editor; a bar that is not listed opens nothing.
local function Resolve(section)
    local resolve = assert(P.HM.GetMissingSectionResolver(M.cache[PAGE]), "DataTexts has no section resolver")
    local body = resolve(section)
    mw:RunTimers(200)
    return body
end
Shell()
local body = Resolve(SECTION)
assert(body and body == mod.overlay.frame, "the presets search hit did not open the Add bar gallery")
Gallery("addBar")
body = Resolve(PAGE .. "_bar2_presets")
assert(body == mod.overlay.frame and Gallery("presets") and Scope() == "bar2", "bar2_presets did not open that bar's presets")
Resolve(PAGE .. "_bar1_appearance")
assert(Shell() and not mod.overlay.IsOpen() and Scope() == "bar1", "a setting's id did not leave the gallery for its bar")
assert(Resolve(PAGE .. "_bar99_presets") == nil and Shell(), "an unlisted bar's presets opened a gallery")
assert(P.DataTextsRegistry.LegacyTarget(PAGE .. "_bar99_slot3") == nil, "an unlisted bar's old id opened a bar")

-- A bar tab leaves another bar's presets: a card would write to the bar they were opened for. "Add bar" stays.
do
    local function Tab(scope)
        local selector = Shell().selector
        for i, item in ipairs(selector.values) do if item.value == scope then return selector.buttons[i] end end
    end
    local function Places(bar)
        local places = {}
        for slot = 1, 8 do places[slot] = tostring(config["bar" .. bar .. "Slot" .. slot]) end
        return table.concat(places, ",")
    end
    assert(Scope() == "bar1" and P.DataTextPage.OpenGallery(1))
    mw:RunTimers(200)
    Click(Tab("bar2"))
    assert(Scope() == "bar2" and not mod.overlay.IsOpen() and Shell().inspector:IsVisible(),
        "bar 1's presets stayed open over bar 2")
    local first, second = Places(1), Places(2)
    assert(P.DataTextPage.OpenGallery(2))
    mw:RunTimers(200)
    Click(Gallery("presets")[1].button)
    assert(Scope() == "bar2" and Places(1) == first and Places(2) ~= second, "bar 2's preset did not land on bar 2 alone")
    assert(P.DataTextPage.OpenGallery(nil))
    Click(Tab("bar1"))
    assert(Scope() == "bar1" and Gallery("addBar"), "a tab closed the Add bar gallery")
    P.DataTextPage.CloseGallery()
end

-- 7. Add and Duplicate stop at the bars the editor can list.
local ids = {}
for bar = 1, P.DataTextsRegistry.MAX_BARS do ids[#ids + 1] = bar end
config.barIds = table.concat(ids, ",")
P.RefreshDataTextPageShape()
mw:RunTimers(1000)
assert(not Shell().topActions.addBar:IsEnabled(), "Add bar stayed enabled past the bars the editor lists")
print("DataTexts gallery navigation, window controls and responsive card layout PASS")
