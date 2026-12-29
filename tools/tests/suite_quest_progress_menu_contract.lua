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
    local shell = { body = spec.body, module = spec.module, Layout = Shell.Layout }
    if spec.module == "afkScreen" then
        shell.elementPanel, shell.inspector = F.Widget("Frame"), F.Widget("Frame")
    end
    if spec.preview then shell.preview = spec.preview(shell, spec.body) end
    return shell
end
Shell.Layout = function() end
F.M.pages.suite_hud.build(ctx)
for _, refresh in ipairs(ctx.refreshers) do refresh() end
local ui = assert(Page.ui, "the HUD page has no tabs")
-- The first visit opens All HUD.
assert(ui.selected == "all" and ui.panels.all:IsShown())
ui.select = function(id) Page.Choose(ui, id) end
ui.select("questProgress")
for _, refresh in ipairs(ctx.refreshers) do refresh() end
assert(ui.selected == "questProgress" and ui.panels.questProgress:IsShown() and not ui.panels.all:IsShown())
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
-- UX12 E40: the notices move in MSUF Edit Mode (host toolbar); the tab has no second "Move in Edit Mode" entry.
for _, action in ipairs(Page.Actions("questProgress")) do
    assert(action.key ~= "edit", "the Quest Progress tab still has its own Move in Edit Mode action")
end
assert(F.S.Set("questProgress", "enabled", true))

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
assert(#trackerGeo.values.visibleFields == 4, "the tracker's X, Y, gap and width are not in the selection bar")
-- UX11: the gap below the minimap is the tracker's Gap field (open while it is attached there), not an inspector row.
do
    local gap = trackerGeo.values.fields.minimapDockGap
    local rule = F.S.catalog.objectives.rules.minimapDockGap
    assert(gap and gap.data.label == "Gap" and gap.data.min == rule.min and gap.data.max == rule.max,
        "the gap below the minimap has no exact field on the tracker")
    assert(F.S.Set("objectives", "dockBelowMinimap", false))
    assert(not gap.data.enabled(), "the gap field is open while the tracker is detached")
    assert(F.S.Set("objectives", "dockBelowMinimap", true))
    assert(gap.data.enabled() and gap.data.set(500) and F.S.Config("objectives").minimapDockGap == rule.max,
        "the gap field must write within the rule's range")
    -- Attached, the game places the tracker by the gap alone (O.AnchorTracker): X and Y are locked, like the gap while it
    -- is detached. Without a Suite minimap there is nothing to attach to, and they place it again.
    local fields, minimap = trackerGeo.values.fields, F.S.MinimapDock
    EventRegistry.TriggerEvent = EventRegistry.TriggerEvent or function() end
    local function Open(want, state)
        for _, key in ipairs({ "x", "y" }) do
            assert(fields[key].data.enabled() == want, ("the tracker's %s field is %s %s"):format(key, want and "locked" or "open", state))
        end
    end
    Open(true, "without a Suite minimap")
    minimap.SetMap(F.Widget("Frame"))
    Open(false, "while the tracker hangs below the minimap")
    assert(F.S.Set("objectives", "dockBelowMinimap", false))
    Open(true, "while the tracker is detached")
    minimap.SetMap(nil)
    assert(gap.data.set(rule.default))
    trackerGeo:Select(nil, true)
    assert(trackerGeo:Focus("minimapDockGap", "tracker") == "tracker", "a search for the gap does not select the tracker")
    local record = registries.objectives.registry.Setting("minimapDockGap")
    local dock = registries.objectives.registry.Setting("dockBelowMinimap")
    assert(record.geometry == "y" and record.requires == "dockBelowMinimap=true" and dock.basics and not dock.editor,
        "the gap must be preview-edited and the attach switch a row of its own")
end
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
