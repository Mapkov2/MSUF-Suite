local root = assert(arg[1], "repository root required")
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local ctx = { key = "suite_hud", width = 720, refreshers = {}, widgets = {}, sections = {},
    pageItems = {}, entry = { sections = {} } }
F.SetCurrent(ctx)
-- The HUD page runs on the editor shell (pattern v2); its parts list, inspector and search have their own
-- contracts (suite_editor_shell_contract, suite_hud_registry_contract). This fixture host checks the tab and
-- the Quest Progress preview, so each tab gets a stand-in shell that builds the real preview column.
local Shell, Page = F.optionsNS.EditorShell, F.optionsNS.HUDMenu
Shell.Attach = function(_, spec)
    local shell = { body = spec.body, module = spec.module }
    if spec.preview then shell.preview = spec.preview(shell, spec.body) end
    return shell
end
Shell.Layout = function() end
F.M.pages.suite_hud.build(ctx)
for _, refresh in ipairs(ctx.refreshers) do refresh() end
local ui = assert(Page.ui, "the HUD page has no tabs")
assert(ui.selected == "objectives" and ui.panels.objectives:IsShown())
ui.select = function(id) Page.Choose(ui, id) end
ui.select("questProgress")
for _, refresh in ipairs(ctx.refreshers) do refresh() end
assert(ui.selected == "questProgress" and ui.panels.questProgress:IsShown() and not ui.panels.objectives:IsShown())
assert(not F.S.Config("questProgress").enabled)
assert(F.S.Config("questProgress").replaceBlizzard and F.S.Config("questProgress").clickable)
assert(not F.S.catalog.questProgress.follows, "quest notices must work with the tracker and banners off")
local preview = assert(ui.hudPreview and ui.hudPreview.preview)
local state = assert(preview.questProgress)
local row = assert(state.rows[1])
-- Owner rules 2 and 7: the preview body holds only the sample; the sample choice is the toolbar's Sample menu.
assert(preview.toolbar.sample:IsShown() and row.count.text == "3 / 6", "the notice sample or its Sample menu is missing")
assert(preview.playButton == nil and preview.questStylePicker == nil and preview.moveQuestProgressButton == nil
    and preview.pickers == nil, "a picker or button is back inside the Quest Progress preview")

local function Refresh()
    for _, refresh in ipairs(ctx.refreshers) do refresh() end
end
-- "Move in Edit Mode" is the tab's Actions entry (one entry point).
local move
for _, action in ipairs(Page.Actions("questProgress")) do if action.key == "edit" then move = action end end
assert(move, "the Quest Progress tab lost its Edit Mode action")
local selected, menuHidden, allowEntry
local openEditMode, hasOwnedMover, menu = F.S.OpenEditMode, F.S.HasOwnedMover, F.M.frame
F.S.HasOwnedMover = function(id, element) return id == "questProgress" and element == "notices" end
F.S.OpenEditMode = function(id, element)
    selected = id == "questProgress" and element == "notices"
    return selected and allowEntry
end
F.M.frame = { Hide = function() menuHidden = true end }
assert(F.S.Set("questProgress", "enabled", true))
move[2]()
assert(selected and not menuHidden, "a refused Edit Mode entry must keep the options window open")
allowEntry = true
move[2]()
assert(selected and menuHidden, "the action must select the Quest Progress mover and clear the options window")
F.S.OpenEditMode, F.S.HasOwnedMover, F.M.frame = openEditMode, hasOwnedMover, menu

assert(F.S.Set("questProgress", "cardStyle", 3))
Refresh()
assert(not row.background:IsShown() and not row.bar:IsShown())
assert(F.S.Set("questProgress", "cardStyle", 2))
Refresh()
assert(row.background:IsShown() and row.bar:IsShown())
assert(F.S.Set("questProgress", "maxNotices", 4))
F.optionsNS.HUDPreview.SetMode(preview, "stack")
assert(#state.rows == 4 and state.rows[4]:IsShown())
F.optionsNS.HUDPreview.SetMode(preview, "complete")
assert(row.count.text == "6 / 6" and not state.rows[4]:IsShown())

local focused
F.M.SearchBridge = { OpenSearchTarget = function(page, _, _, _, _, target)
    assert(page == "suite_hud")
    focused = target
    return true, true, true
end }
-- A click on a sample part selects that part in the tab's inspector (owner rule 2), and the part's element
-- carries the grips and the exact numbers (owner rule 3).
local nav = F.optionsNS.EditorRegistry.Modules().questProgress.nav
local selectPart, picked = nav.SelectPart, nil
nav.SelectPart = function(key) picked = key return true end
local function Hit(name)
    for _, button in ipairs(row.targets) do if button.part.name == name then return button end end
    error("Quest progress has no " .. name .. " target")
end
local countHit = Hit("count")
countHit.scripts.OnClick(countHit, "LeftButton")
assert(picked == "counter", "a click on the count must select the Numbers part")
local geo = assert(preview.geo, "the Quest Progress preview has no geometry")
assert(geo.selected == "count" and geo.buttons.count == countHit, "the count is not the selected element")
local spec = assert(geo:Spec(countHit), "the count has no resize grip")
assert(spec.mode == "uniform" and spec.read() == F.S.Config("questProgress").countSize)
assert(spec.write(spec.clamp(19)) and F.S.Config("questProgress").countSize == 19, "the count grip did not write its size")
local field = assert(geo.values and geo.values.visibleFields[1], "the selection bar has no exact value")
assert(field.id == "countSize" and field.box:IsShown(), "the selection bar does not show the count's size")
local barHit = Hit("bar")
barHit.scripts.OnClick(barHit, "LeftButton")
local barSpec = assert(geo:Spec(barHit), "the progress bar has no resize grip")
assert(picked == "bar" and barSpec.mode == "wh" and barSpec.axes == "y")
nav.SelectPart = selectPart
assert(F.Suite.Menu.FocusOwnedTool("questProgress") and focused.sectionId == "suite_hud_questProgress_module")
assert(F.S.Set("questProgress", "showCount", false))
Refresh()
assert(not countHit:IsShown() and not row.count:IsShown())
assert(F.S.Set("questProgress", "showCount", true))
Refresh()
-- The one animation driver replays the notice while the sample shows (HUDPreviewTools.lua).
assert(preview.motion and preview.motion.movers.sample, "the notice sample does not animate")

local timer
C_Timer = { NewTimer = function(delay, callback)
    timer = { delay = delay, run = callback, Cancel = function(self) self.cancelled = true end }
    return timer
end }
-- The samples schedule on the menu's timer (the host MenuTimer, cancelled when the window closes).
F.optionsNS.MenuTimer = C_Timer
Enum.StatusBarInterpolation = { ExponentialEaseOut = 1 }
F.optionsNS.HUDPreview.Play(preview)
assert(row.count.text == "1 / 6")
assert(state.enter.playing and state.enter._animations[1].fromAlpha == 0
    and state.enter._animations[1].toAlpha == 1 and state.enter._animations[1].duration == .22,
    "Play preview must fade the notice in like announcements")
state.enter.scripts.OnFinished()
assert(preview.canvas.alpha == 1)
for _ = 1, 3 do timer.run() end
assert(row.count.text == "6 / 6" and timer.delay == F.S.Config("questProgress").duration)
timer.run()
assert(state.leave.playing and not state.timer and state.leave._animations[1].fromAlpha == 1
    and state.leave._animations[1].toAlpha == 0 and state.leave._animations[1].duration == .36,
    "Play preview must fade the notice out like announcements")
state.leave.scripts.OnFinished()
assert(preview.finished and preview.canvas.alpha == 0)
assert(F.S.Set("questProgress", "animate", false))
F.optionsNS.HUDPreview.Play(preview)
assert(preview.canvas.alpha == 1 and not state.enter.playing, "playback must respect the animation setting")
for _ = 1, 4 do timer.run() end
assert(preview.finished and not state.leave.playing)
assert(F.S.Set("questProgress", "animate", true))
F.optionsNS.HUDPreview.Play(preview)
local abandoned = timer
local countBefore = row.count.text
ui.select("announcements")
-- Each HUD tab has its own sample: leaving the tab hides the Quest Progress sample and stops its playback.
assert(abandoned.cancelled and not ui.panels.questProgress:IsShown() and ui.panels.announcements:IsShown())
abandoned.run()
assert(ui.hudPreview.preview.id == "announcements" and ui.hudPreview.preview ~= preview and row.count.text == countBefore,
    "a cancelled timer repainted the old tab")

-- Every HUD sample (owner rules 2, 3, 7): no picker in the body, a click selects the exact part, sizes have
-- grips and the selection bar the exact numbers; the empty canvas selects the whole object.
local registries = F.optionsNS.EditorRegistry.Modules()
local function Sample(id)
    ui.select(id)
    Refresh()
    local sample = assert(ui.hudPreviews[id] and ui.hudPreviews[id].preview, id .. " has no sample")
    assert(sample.pickers == nil and sample.playButton == nil and sample.artPicker == nil
        and sample.levelDetailsButton == nil, id .. ": a picker or button is back inside the preview")
    return sample, sample.geo, registries[id].nav
end
local function Click(nav, geo, id)
    local chosen
    local original = nav.SelectPart
    nav.SelectPart = function(key) chosen = key return true end
    local button = assert(geo.buttons[id], "no hit target for " .. id)
    assert(button:IsShown(), id .. " is not shown")
    button.scripts.OnClick(button, "LeftButton")
    nav.SelectPart = original
    assert(geo.selected == id, id .. " was not selected")
    return chosen
end
local tracker, trackerGeo, trackerNav = Sample("objectives")
assert(tracker.toolbar.sample:IsShown(), "the tracker lost its Sample menu")
assert(Click(trackerNav, trackerGeo, "heading") == "heading" and Click(trackerNav, trackerGeo, "questTitle") == "questTitles")
assert(Click(trackerNav, trackerGeo, "objective") == "objectiveLines" and Click(trackerNav, trackerGeo, "quests") == "regular")
assert(Click(trackerNav, trackerGeo, "tracker") == "tracker")
local trackerSpec = assert(trackerGeo:Spec(trackerGeo.buttons.tracker), "the tracker has no width grip")
assert(trackerSpec.mode == "wh" and trackerSpec.axes == "x")
assert(#trackerGeo.values.visibleFields == 3, "the tracker's X, Y and width are not in the selection bar")
assert(F.optionsNS.HUDPreview.Tools.Show(tracker, "world", "worldColor") and F.optionsNS.HUDPreview.Mode("objectives") == "world"
    and trackerGeo.selected == "world", "Select in preview did not bring the world quests into the sample")
assert(tracker.motion and tracker.motion.movers.sample, "the tracker's clocks do not tick")
-- Quest item buttons: drawn on the quest entry of a group that carries items; a click selects their part; Select in
-- preview keeps a sample that shows them, else brings the quests sample; switched off, none is drawn.
local HUDPreview = F.optionsNS.HUDPreview
assert(F.S.Set("objectives", "showQuestItems", true))
HUDPreview.SetMode(tracker, "quests")
assert(Click(trackerNav, trackerGeo, "questItem") == "questItems", "a click on a quest item button did not select its part")
HUDPreview.SetMode(tracker, "world")
assert(HUDPreview.Tools.Show(tracker, "questItems") and HUDPreview.Mode("objectives") == "world"
    and trackerGeo.selected == "questItem", "Select in preview left a sample that shows the quest item")
HUDPreview.SetMode(tracker, "scenario")
assert(not trackerGeo.buttons.questItem:IsShown(), "a scenario entry shows a quest item button")
assert(HUDPreview.Tools.Show(tracker, "questItems") and HUDPreview.Mode("objectives") == "quests"
    and trackerGeo.buttons.questItem:IsShown(), "Select in preview did not bring a quest item into the sample")
assert(F.S.Set("objectives", "showQuestItems", false))
Refresh()
assert(not trackerGeo.buttons.questItem:IsShown(), "quest item buttons show while switched off")
assert(F.S.Set("objectives", "showQuestItems", true))
local card, cardGeo, cardNav = Sample("runSummary")
assert(Click(cardNav, cardGeo, "rowDuration") == "rowDuration" and Click(cardNav, cardGeo, "title") == "summaryTitle")
assert(cardGeo:Spec(cardGeo.buttons.rowDuration).mode == "uniform", "the result rows have no font grip")
-- The Mythic+ card (Retail): the party table and the run history buttons are drawn and select their parts; the
-- table's height grip moves every row (playerRowHeight); an off table is not drawn.
if not F.Suite.Client.isForever then
    AbbreviateLargeNumbers = AbbreviateLargeNumbers or function(value) return tostring(value) end
    HUDPreview.SetMode(card, "mythic")
    assert(Click(cardNav, cardGeo, "party") == "summaryParty" and Click(cardNav, cardGeo, "history") == "summaryHistory",
        "the party table or the history buttons do not select their parts")
    local partySpec = assert(cardGeo:Spec(cardGeo.buttons.party), "the party table has no row height grip")
    local rows = F.S.Config("runSummary").playerRowHeight
    assert(partySpec.mode == "wh" and partySpec.axes == "y" and select(2, partySpec.read()) == rows * 6,
        "the party grip does not start from the table's rows")
    assert(partySpec.write(nil, 30 * 6) and F.S.Config("runSummary").playerRowHeight == 30, "the party grip did not write the row height")
    assert(F.S.Set("runSummary", "playerRowHeight", rows) and F.S.Set("runSummary", "partyDetails", 1))
    Refresh()
    assert(not cardGeo.buttons.party:IsShown() and cardGeo.buttons.history:IsShown(), "an off party table is drawn")
    assert(F.S.Set("runSummary", "partyDetails", 3))
    HUDPreview.SetMode(card, "raid")
    assert(not cardGeo.buttons.history:IsShown(), "a raid result shows the Mythic+ history buttons")
    assert(HUDPreview.Tools.Show(card, "summaryParty", "playerRowHeight") and HUDPreview.Mode("runSummary") == "mythic"
        and cardGeo.selected == "party", "Select in preview of the row height did not land on the party table")
    HUDPreview.SetMode(card, "raid")
end
local banner, bannerGeo, bannerNav = Sample("announcements")
local chosen
local selectPart = bannerNav.SelectPart
bannerNav.SelectPart = function(key) chosen = key return true end
banner.canvas.scripts.OnClick(banner.canvas)
assert(chosen == "banner" and bannerGeo.selected == "banner", "the empty banner canvas must select the whole banner")
bannerNav.SelectPart = selectPart
assert(banner.motion and banner.motion.movers.sample, "the banner does not replay")
local afk, afkGeo, afkNav = Sample("afkScreen")
assert(Click(afkNav, afkGeo, "afk") == "afk" and (not afk.toolbar.sample or not afk.toolbar.sample:IsShown()))
ui.select("questProgress")

local narrow = { key = "suite_hud", width = 520, refreshers = {}, widgets = {}, sections = {},
    pageItems = {}, entry = { sections = {} } }
F.SetCurrent(narrow)
F.M.pages.suite_hud.build(narrow)
local narrowUI = assert(Page.ui)
Page.Choose(narrowUI, "questProgress")
narrowUI.preview = narrowUI.hudPreview.preview
assert(F.S.Set("questProgress", "width", 520))
F.optionsNS.HUDPreview.SetMode(narrowUI.preview, "stack")
local canvas = narrowUI.preview.canvas
assert(canvas:GetWidth() * canvas.scale <= narrowUI.preview.host:GetWidth())
assert(canvas:GetHeight() * canvas.scale <= narrowUI.preview.host:GetHeight(), "stack clipped at narrow width")
print("Suite quest progress settings and HUD routing passed")
