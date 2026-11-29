local root = assert(arg[1], "repository root required")
SUITE_OPTIONS_FIXTURE = true
local F = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local ctx = { key = "suite_hud", width = 720, refreshers = {}, widgets = {}, sections = {},
    pageItems = {}, entry = { sections = {} } }
F.SetCurrent(ctx)
F.M.pages.suite_hud.build(ctx)
for _, refresh in ipairs(ctx.refreshers) do refresh() end
local ui = assert(ctx._msufSuiteHUDWorkspace)
local progress = assert(ui.sections.suite_hud_questProgress_module)
local settings = assert(ui.sections.suite_hud_questProgress_content)
assert(ui.groups.questProgress and ui.selected == "objectives")
progress._msufSuiteHUDReveal()
assert(ui.selected == "questProgress" and ui.groups.questProgress.frame:IsShown()
    and not ui.groups.announcements.frame:IsShown())
assert(settings._msufSuiteHUDID == "questProgress" and not F.S.Config("questProgress").enabled)
assert(F.S.Config("questProgress").replaceBlizzard and F.S.Config("questProgress").clickable)
assert(not F.S.catalog.questProgress.follows, "quest notices must work with the tracker and banners off")
local preview = assert(ui.preview)
local state = assert(preview.questProgress)
local row = assert(state.rows[1])
assert(preview.playButton:IsShown() and preview.questStylePicker:IsShown() and row.count.text == "3 / 6")

local function Refresh()
    for _, refresh in ipairs(ctx.refreshers) do refresh() end
end
local mover = assert(preview.moveQuestProgressButton, "the Quest Progress preview needs a visible Edit Mode action")
assert(mover:IsShown() and not mover:IsEnabled(), "the shortcut is disabled while notices are off")
assert(F.S.Set("questProgress", "enabled", true))
local selected, menuHidden, allowEntry
local openEditMode, hasOwnedMover, menu = F.S.OpenEditMode, F.S.HasOwnedMover, F.M.frame
F.S.HasOwnedMover = function(id, element) return id == "questProgress" and element == "notices" end
F.S.OpenEditMode = function(id, element)
    selected = id == "questProgress" and element == "notices"
    return selected and allowEntry
end
F.M.frame = { Hide = function() menuHidden = true end }
Refresh()
assert(mover:IsEnabled(), "the registered mover must be available from the preview")
local combat = InCombatLockdown
InCombatLockdown = function() return true end
Refresh()
assert(not mover:IsEnabled(), "combat must disable the shortcut")
mover.scripts.OnClick()
assert(not selected and not menuHidden, "combat must block Edit Mode entry")
InCombatLockdown = combat
Refresh()
assert(mover:IsEnabled(), "leaving combat must restore the shortcut")
mover.scripts.OnClick()
assert(selected and not menuHidden, "a refused Edit Mode entry must keep the options window open")
allowEntry = true
mover.scripts.OnClick()
assert(selected and menuHidden, "the shortcut must select the Quest Progress mover and clear the options window")
F.S.OpenEditMode, F.S.HasOwnedMover, F.M.frame = openEditMode, hasOwnedMover, menu

preview.questStylePicker.set(3)
Refresh()
assert(F.S.Config("questProgress").cardStyle == 3 and not row.background:IsShown() and not row.bar:IsShown())
preview.questStylePicker.set(2)
Refresh()
assert(row.background:IsShown() and row.bar:IsShown())
assert(F.S.Set("questProgress", "maxNotices", 4))
preview.pickers.questProgress.set("stack")
assert(#state.rows == 4 and state.rows[4]:IsShown())
preview.pickers.questProgress.set("complete")
assert(row.count.text == "6 / 6" and not state.rows[4]:IsShown())

local focused
F.M.SearchBridge = { OpenSearchTarget = function(page, _, _, _, _, target)
    assert(page == "suite_hud")
    focused = target
    return true, true, true
end }
local countHit = assert(row.targets[6])
countHit.scripts.OnClick(countHit, "LeftButton")
assert(focused.sectionId == "suite_hud_questProgress_type" and focused.settingKey == "msufsuite.questProgress.countSize")
assert(F.Suite.Menu.FocusOwnedTool("questProgress") and focused.sectionId == "suite_hud_questProgress_module")
local palette
F.optionsNS.OpenRuleColors = function(_, _, id, rules)
    assert(id == "questProgress")
    palette = rules
end
countHit.scripts.OnClick(countHit, "RightButton")
assert(palette and palette[1].key == "completeColor", "the completed sample needs the completion palette")
assert(F.S.Set("questProgress", "showCount", false))
Refresh()
assert(not countHit:IsShown() and not row.count:IsShown())
assert(F.S.Set("questProgress", "showCount", true))
Refresh()

local timer
C_Timer = { NewTimer = function(delay, callback)
    timer = { delay = delay, run = callback, Cancel = function(self) self.cancelled = true end }
    return timer
end }
Enum.StatusBarInterpolation = { ExponentialEaseOut = 1 }
preview.playButton.scripts.OnClick()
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
preview.playButton.scripts.OnClick()
assert(preview.canvas.alpha == 1 and not state.enter.playing, "playback must respect the animation setting")
for _ = 1, 4 do timer.run() end
assert(preview.finished and not state.leave.playing)
assert(F.S.Set("questProgress", "animate", true))
preview.playButton.scripts.OnClick()
local abandoned = timer
ui.select("announcements")
assert(abandoned.cancelled and not preview.questStylePicker:IsShown() and not row:IsShown() and not mover:IsShown())
abandoned.run()
assert(preview.id == "announcements" and not row:IsShown(), "a cancelled timer repainted the old tab")

local narrow = { key = "suite_hud", width = 520, refreshers = {}, widgets = {}, sections = {},
    pageItems = {}, entry = { sections = {} } }
F.SetCurrent(narrow)
F.M.pages.suite_hud.build(narrow)
local narrowUI = assert(narrow._msufSuiteHUDWorkspace)
narrowUI.select("questProgress")
local narrowMove, narrowPlay = narrowUI.preview.moveQuestProgressButton, narrowUI.preview.playButton
assert(narrowMove:IsShown() and narrowMove.points[1][3] - 26 >= narrowPlay.points[1][3],
    "the narrow Quest Progress toolbar must leave Play preview clear")
assert(F.S.Set("questProgress", "width", 520))
narrowUI.preview.pickers.questProgress.set("stack")
local canvas = narrowUI.preview.canvas
assert(canvas:GetWidth() * canvas.scale <= narrowUI.preview.host:GetWidth())
assert(canvas:GetHeight() * canvas.scale <= narrowUI.preview.host:GetHeight(), "stack clipped at narrow width")
print("Suite quest progress settings and HUD routing passed")
