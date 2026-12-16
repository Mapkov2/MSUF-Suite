-- The Buff Reminders page on the editor shell: the sample follows the real icon row's height and repaints only
-- when something changed, the anchor and composer rows are reachable and work, Forever's consumables show on
-- Forever only, and the class gates hold.
local root, mode = assert(arg[1]), arg[4]
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))()
arg[4] = mode
local env, M, mw, P = F.env, F.M, F.mw, F.P
local checks = 0
local function Check(ok, message) checks = checks + 1 assert(ok, message) end
-- The generic widget fixture lacks what the sample and the composer build with.
local methods = F.world.widgets.Methods
methods.SetMaxBytes = function(self, value) self.maxBytes = value end
methods.SetMotionScriptsWhileDisabled = function(self, value) self.hoverDisabled = value end
for _, name in ipairs({ "SetDesaturated", "SetMaxLines", "SetHideIfUnscrollable" }) do
    methods[name] = methods[name] or function() end
end
local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent, template)
    if template == "ScrollFrameTemplate" then
        frame.ScrollBar = createFrame("Frame", nil, frame)
        frame.ScrollBar.SetHideIfUnscrollable = function() end
    end
    return frame
end
local reminderHeight, reminderPaints = 94, 0
P.S.BuffRemindersDrawPreview = function(stage)
    reminderPaints = reminderPaints + 1
    stage:SetSize(72, reminderHeight)
    return 72, reminderHeight, 1
end
P.S.BuffRemindersReleasePreview = function() end
local mod = P.EditorRegistry.Module("buffReminders")
for _, height in ipairs({ 94, 180, 38, 120 }) do
    M.SelectPage("suite_bags")
    reminderHeight = height
    assert(M.SelectPage("suite_buffReminders"))
    mw:RunTimers(1000)
    local ui = assert(mod.nav.ui, "the page did not attach its navigation")
    ui.body:SetSize(1500, 700)
    ui:Layout()
    local view = ui.preview
    view.dirty = true
    view:Refresh()
    local expected = math.min(180, math.max(38, height * view.stage:GetScale()))
    Check(view.viewport:GetHeight() == expected, "reminder sample did not resize")
    local paints = reminderPaints
    view:Refresh()
    Check(reminderPaints == paints, "unchanged reminder preview repainted")
end
local unitClass = env.UnitClass
local settingsRows, anchorRow, pointRow = P.W.SettingsRows
P.W.SettingsRows = function(ctx, body, options)
    for _, row in ipairs(options.rows or {}) do
        if row.id == "anchorTarget" then anchorRow = row end
        if row.id == "point" then pointRow = row end
    end
    return settingsRows(ctx, body, options)
end
Check(mod.nav.Reveal("anchorTarget", { quiet = true }), "anchor controls are not reachable under Icons and place")
mod.nav.Reveal("point", { quiet = true })
P.W.SettingsRows = settingsRows
local anchorChoices = P.Suite.HostBridge.EditAnchorChoices("external:msufsuite.buffreminders:buffs")
Check(#anchorChoices > 1 and anchorChoices[1].value == "", "disabled runtime modules lost their anchor picker")
Check(anchorRow and anchorRow.kind == "dropdown" and #anchorRow.values() > 1,
    "the anchor setting is not a usable target dropdown")
Check(pointRow and pointRow.label == P.Tr("Anchor on screen"), "own reminder point was not labeled")
local savedAnchor = anchorRow.get()
anchorRow.set("player")
Check(anchorRow.get() == "player" and P.Get("buffReminders", "anchorTarget") == "player", "selected anchor was not saved by key")
anchorRow.set(savedAnchor)
Check(mod.nav.Reveal("items", { quiet = true }) and mod.nav.Reveal("spellIDs", { quiet = true }),
    "the reminder composer or the typed lists are unreachable")
local savedSpells = P.Get("buffReminders", "spellIDs")
Check(P.ReminderEditor.Add("spell", "21562"), "could not add a spell reminder")
Check(P.Get("buffReminders", "spellIDs"):find("21562", 1, true), "spell reminder was not saved")
Check(not P.ReminderEditor.Add("spell", "21562"), "the same reminder was added twice")
P.Set("buffReminders", "spellIDs", savedSpells)
local forever = arg[2] == "Forever"
Check((mod.registry.Part("foreverWellFed") ~= nil) == forever and (mod.registry.Part("autoFood") ~= nil) == not forever,"Forever consumables visibility")
local rules = P.catalog.buffReminders.rules
for _, class in ipairs({ "MAGE", "PRIEST", "DRUID", "WARRIOR" }) do
    env.UnitClass = function() return class, class end
    Check(P.Gates.buffReminders(rules.classMageArmor) == (arg[2] == "Forever" and class == "MAGE"),
        "Mage armor menu gate leaked to another class or client")
    Check(P.Gates.buffReminders(rules.classInnerFire) == (arg[2] == "Forever" and class == "PRIEST"),
        "Inner Fire menu gate leaked to another class or client")
    Check(P.Gates.buffReminders(rules.classThorns) == (arg[2] == "Forever" and class == "DRUID"),
        "Thorns menu gate leaked to another class or client")
end
env.UnitClass = unitClass
env.CreateFrame = createFrame
print("PASS Buff Reminders header layout " .. (arg[2] or "Mainline") .. " " .. checks .. " checks")
