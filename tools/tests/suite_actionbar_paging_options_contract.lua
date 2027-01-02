local root = assert(arg[1], "repository root required")
local support = dofile(root .. "/tools/tests/suite_test_support.lua")
local config, suite = support.CatalogDefaults(root, "actionbars", "ActionBars", { isForever = arg[2] == "Forever" })
local catalog = suite.SuiteCatalog
local off = suite.ActionBarEnum.VISIBILITY.NEVER
local selected, combat, writes, status = 1, false, 0
local widgets, refreshers = {}, {}
-- A frame stub: the status text moves below the older-row link, which is a small button (UX12 E4).
local function Frame()
    local frame = { scripts = {}, shown = true, GetStringHeight = function() return 14 end }
    for _, name in ipairs({ "SetPoint", "ClearAllPoints", "SetSize", "SetJustifyH" }) do frame[name] = function() end end
    function frame:SetShown(on) self.shown = on end
    function frame:Hide() self.shown = false end
    function frame:SetScript(name, fn) self.scripts[name] = fn end
    return frame
end
CreateFrame = Frame
local P = {
    Suite = suite, S = { Config = function() return config end }, catalog = catalog,
    M = {}, W = {}, HM = {}, Tr = function(text) return text end,
    Meta = function(_, _, key) return key end, StyleMenuControl = function() end,
    LazySection = function(_, _, _, open, spec) assert(open); spec.content({}) end,
    Get = function(_, key) return config[key] end,
    Set = function(_, key, text) writes = writes + 1; config[key] = text end,
    RuleEnabled = function() return not combat end,
    Description = function() return { GetStringHeight = function() return 14 end } end,
    Text = Frame,
    SetTranslatedText = function(_, text) status = text end,
    FinishBody = function() end,
    T = { Font = Frame, colors = { text = {} } },
}
P.HM.SkipHistoryCheckpoint = function() end
P.W.SetControlDisabledReason = function(widget, reason) widget.reason = reason end
P.M.TrackRefresh = function(_, refresh) refreshers[#refreshers + 1] = refresh end
P.M.BindDropdownAt = function(_, _, _, _, _, values, _, get, set, key)
    local widget = { values = values, get = get, set = set, SetValue = function(self, value) self.value = value end }
    widgets[key] = widget
    return widget
end
P.W.SetControlEnabled = function(widget, enabled) widget.enabled = enabled end
P.HM.GetSectionWidth = function() return 410 end

local function Refresh()
    for _, refresh in ipairs(refreshers) do refresh() end
end
local function Option(widget, page)
    for _, choice in ipairs(widget.values()) do if choice.value == page then return choice end end
end
-- Merged choices write exactly the keys present after the label.
do
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/ActionBars/ActionBarsRegistryData.lua"))("MSUF_Suite_Options", P)
    local bits, choices = { all = 1 }
    for i = 1, 12 do bits["bar" .. i] = 2 ^ i end
    for _, build in ipairs(P.ActionBarsRegistryData) do
        for _, row in ipairs(build(bits, 8191)) do
            if row[1] == "bar1" then
                for i = 2, #row do
                    if row[i][1] == "disableFormPaging" then choices = row[i].choices end
                end
            end
        end
    end
    local forever = arg[2] == "Forever"
    assert(choices and #choices == (forever and 2 or 3), "Moonkin paging offered without a bonus page")
    assert(choices[1][2] == false and choices[#choices][2] == true and choices[#choices][3] == nil)
    if forever then
        assert(choices[1][3] == nil, "Forever must preserve the Retail Moonkin preference")
    else
        assert(choices[1][3] == false and choices[2][2] == false and choices[2][3] == true, "Retail lost Moonkin paging")
    end
end
assert(loadfile(root .. "/MSUF_Suite_Options/Pages/ActionBars/ActionBarsPaging.lua"))("MSUF_Suite_Options", P)
P.ActionBarPagingPage.Editor({}, {}, function() return selected end, 410)
local trigger, target = widgets["paging.trigger"], widgets["paging.destination"]
assert(trigger.get() == "[mod:shift]" and target.get() == 0 and target.enabled, "the empty bar should offer a guided setup")
assert(status == "No page switching rules set.", "empty state lacks a plain explanation")
assert(Option(target, 2).disabled and Option(target, 2).tooltip == "Page 2 belongs to action bar 9.",
    "an owned page must name its owner and refuse selection")
assert(Option(target, 7).text == "Page 7 (form page)", "form pages should be recognizable")
target.set(2)
assert(writes == 0, "a stale choice wrote an occupied page")
-- An older Shift page another bar owns never runs, so it does not hold the guided page back.
config.pageShift = 2
Refresh()
assert(target.enabled and target.reason() == nil, "an older Shift page that never runs greyed the guided page")
target.set(7)
assert(config.bar1Paging == "[mod:shift] 7", "an older Shift page that never runs refused a guided rule")
config.pageShift, config.bar1Paging, writes = 0, "", 0
Refresh()

config.bar9Visibility, config.bar4Visibility = off, off
target.set(2)
assert(config.bar1Paging == "[mod:shift] 2", "guided page selection did not save a normal paging rule")
trigger.set("[@target,harm]")
assert(target.value == 0 and writes == 1, "browsing triggers must not write or show the prior trigger's page")
target.set(3)
Refresh()
assert(config.bar1Paging == "[mod:shift] 2; [@target,harm] 3", "a second rule must append in matching order")
assert(status:find("Hold Shift", 1, true) < status:find("Hostile target", 1, true), "rules are not shown in matching order")
assert(suite.ActionBarPaging(config, 1).driver == config.bar1Paging, "guided rules did not compile through the normal driver")

trigger.set("[mod:shift]")
target.set(7)
assert(config.bar1Paging == "[mod:shift] 7; [@target,harm] 3", "changing a destination reordered the rules")
target.set(0)
assert(config.bar1Paging == "[@target,harm] 3", "No rule removed another trigger")
trigger.set("[@target,harm]")
target.set(0)
assert(config.bar1Paging == "", "removing the final rule did not restore normal paging")

-- UX12 E4: bar 1's older "Page while holding Shift" row comes first in the page driver. While it is set, the
-- guided page for Hold Shift is greyed, refuses a write and names that row; another trigger stays editable.
config.pageShift = 2
trigger.set("[mod:shift]")
local beforeOlder = writes
target.set(3)
assert(writes == beforeOlder and not target.enabled
    and target.reason() == "Set in \"" .. catalog.actionbars.rules.pageShift.label .. "\"",
    "the guided Hold Shift page ignored the older Shift row that wins in the page driver")
assert(target.get() == 2 and target.value == 2 and status:find("Hold Shift", 1, true) and status:find("Page 2", 1, true),
    "Shift switches to page 2 but the editor reports no rule")
config.bar1Paging = "[mod:shift] 7; [combat] 3"
Refresh()
assert(target.get() == 2 and status:find("Page 2", 1, true) and not status:find("Page 7", 1, true)
    and status:find("Page 3", 1, true), "the status shows a shadowed page or hides an independent rule")
trigger.set("[mod:ctrl]")
assert(target.enabled and target.reason() == nil, "the older Shift row greyed another trigger")
config.pageShift = 0
Refresh()
trigger.set("[mod:shift]")
assert(target.get() == 7 and target.enabled and writes == beforeOlder, "removing the override lost the saved Shift rule")

config.bar1Paging = "[MOD:Shift] 2; [combat] 3"
Refresh()
trigger.set("[mod:shift]")
assert(target.get() == 2 and target.enabled, "old simple rules should be editable without migration")
config.bar1Paging = "[mod:shift,combat] 2; 1"
Refresh()
local before = writes
target.set(7)
assert(writes == before and not target.enabled and config.bar1Paging == "[mod:shift,combat] 2; 1",
    "guided editing must never overwrite a complex legacy rule")
assert(status:find("Macro conditions", 1, true), "complex rules need a pointer to the manual editor")
-- A text the runtime drops as a whole names its reason, also where the guided editor cannot read it.
config.bar4Visibility = 1
for text, reason in pairs({
    ["[mod:shft] 7"] = "Unsupported value for mod: shft",
    ["[mod:shift] two"] = "Each clause ends with a page number: [mod:shift] two",
    ["[mod:shift,combat] 9; [stealth] 3"] = "Page 3 belongs to action bar 4.",
}) do
    config.bar1Paging = text
    Refresh()
    assert(suite.ActionBarPaging(config, 1) == nil and status == "Not applied: " .. reason, text .. " says only: " .. status)
end
config.bar1Paging, config.bar1Visibility = "[mod:shift,combat] 7", off
Refresh()
assert(status:find("This bar is off", 1, true), "combined rules of a bar that is off look applied")
config.bar1Visibility, config.bar4Visibility = 1, off

selected = 2
Refresh()
assert(target.enabled and not Option(target, 7) and Option(target, 6).text == "Page 6 (normal page)",
    "the page picker did not follow the selected bar")
config.bar3Paging = "[combat] 2"
assert(Option(target, 2).disabled, "an existing rule on another bar must block the claimed page")
target.set(2)
assert(writes == before, "a claim reached the setter")
combat = true
Refresh()
target.set(6)
assert(writes == before and not target.enabled, "the guided setter accepted a combat edit")
combat, selected = false, 10
Refresh()
target.set(2)
assert(writes == before and not target.enabled and not Option(target, 2), "independent bars cannot use paging")

print("guided action bar paging holds")
