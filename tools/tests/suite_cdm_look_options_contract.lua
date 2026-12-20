local root = assert(arg[1], "repository root required")
-- Cooldown manager looks on the options page (package cdm11-B): every new
-- rule has its row in its topic section, the line rules grey out until a
-- glow style or the pandemic window's is Pixel or Autocast (requiresChoice
-- with its second choice, orKey), the spark follows the timer bar rules,
-- and the per-spell glow style offers the new styles. Runs on the options
-- contract's harness after its selected-bar gates.
dofile(root .. "/tools/tests/suite_bh3_state_support.lua").Run("suite_cooldown_manager_options_contract.lua", [=[
do (function()
local KEYS = CDM.KEYS
Page.CompleteFields()
local function Section(id)
    for _, spec in ipairs(Page.SECTIONS) do
        if spec.id == id then return table.concat(spec.suffixes, ",") .. "," end
    end
    return ""
end
assert(Section("look"):find("swipeAlpha,swipeColor,swipeClass,", 1, true), "the swipe's color follows its opacity")
assert(Section("effects"):find("glowColor,glowLines,glowThickness,glowSpeed,", 1, true), "the lines follow the glow style")
assert(Section("effects"):find("showAura,auraSwipeColor,", 1, true), "the active buff swipe follows its switch")
assert(Section("barstyle"):find("barFill,barSmooth,fillAxis,barSpark,", 1, true), "the spark follows the bar direction")
for _, key in ipairs({ "tenthsSeconds", "urgentSeconds" }) do
    assert(Control(key).parent == ui.sections.text, "the Text section holds " .. key)
end
for _, key in ipairs({ "thresholdSeconds", "tenthsSeconds" }) do
    local control = Control(key)
    assert(control.row.step == .1 and not control.row.roundStep, key .. " accepts tenths in the shared Text section")
end
assert(Control("urgentColor"), "the urgent color has its swatch")
-- The line rules need Pixel or Autocast as the glow style or (orKey) the pandemic window's.
local lines = Suite.SuiteCatalog[ID].rules[KEYS.c1.glowLines].requiresChoice
assert(lines.key == KEYS.c1.glowStyle and lines.orKey == KEYS.c1.pandemicStyle and lines.values[5] and lines.values[6]
    and not lines.values[4], "the line rules' choices")
local function Lit(suffix) return Control(suffix).enabled end
picker.set("ess")
local cfg = Config()
local function State(expected, ...)
    M.RequestRefresh()
    for i = 1, select("#", ...) do
        local key = select(i, ...)
        local widget = Control(key)
        local enabled = widget.enabled
        if widget.isEnabled then enabled = widget.isEnabled() end
        assert(enabled == expected, Page.selected .. " " .. key .. " should be " .. tostring(expected))
    end
end
cfg.ess_keybind, cfg.ess_keybindBadge, cfg.ess_keybindPadding = false, true, 6
State(false, "keybindSize", "keybindPos", "keybindBadge", "keybindPadding", "keybindBackground", "keybindBorder")
local background = cfg.ess_keybindBackground
assert(Control("keybindBackground").set(1, 0, 0) == false and cfg.ess_keybindBackground == background)
Control("keybind").set(true)
State(true, "keybindBadge", "keybindPadding", "keybindBackground", "keybindBorder")
Control("keybindBadge").set(false)
State(false, "keybindPadding", "keybindBackground", "keybindBorder")
State(true, "keybindSize", "keybindPos", "keybindBadge")
assert(cfg.ess_keybindPadding == 6)
cfg.ess_keybindBadge = true
picker.set("uti")
State(false, "keybindBadge", "keybindPadding")
picker.set("ess")
State(true, "keybindPadding")
cfg.ess_cdText = false
State(false, "cdSize", "textTop")
State(true, "stackSize", "stackPos")
cfg.ess_cdText, cfg.ess_stackText = true, false
State(false, "stackSize", "stackPos", "textTop")
cfg.ess_stackText, cfg.ess_charges = true, false
State(false, "stackSize", "stackPos", "textTop")
State(true, "chargeSwipe", "chargeEdge")
cfg.ess_charges, cfg.ess_cooldownDuration, cfg.ess_barTime = true, true, false
State(false, "cdSize", "textTop", "barChargeDim")
cfg.ess_barIcon, cfg.ess_barTime, cfg.ess_barChargeSegments = false, true, true
State(false, "barIconSide")
State(true, "cdSize", "textTop", "barChargeDim")
cfg.ess_cooldownDuration, cfg.ess_showAura, cfg.ess_pandemic = false, false, false
State(false, "auraSwipeColor", "pandemicSize", "pandemicColor", "pandemicStyle", "readyResources")
cfg.ess_fullChargeGlow = true
State(true, "readyResources")
cfg.ess_fullChargeGlow, cfg.ess_readyGlow = false, true
State(true, "readyResources")
cfg.ess_readyGlow, cfg.ess_pandemicStyle = false, 5
State(false, "glowLines", "glowSpeed", "glowThickness")
cfg.ess_showAura, cfg.ess_pandemic, cfg.ess_pandemicStyle = true, true, 4
cfg.ess_hideReady = true
State(false, "readyAlpha")
cfg.ess_hideReady = false
State(true, "readyAlpha")
cfg.assistIcon, cfg.assistIconKeybind, cfg.assistIconBorder = true, false, 0
cfg.thresholdSeconds, cfg.urgentSeconds = 0, 0
State(false, "assistIconKeySize", "assistIconKeyPos", "assistIconBorderColor", "thresholdColor", "urgentColor")
cfg.assistIconKeybind, cfg.assistIconBorder, cfg.thresholdSeconds, cfg.urgentSeconds = true, 1, 4, 2
State(true, "assistIconKeySize", "assistIconKeyPos", "assistIconBorderColor", "thresholdColor", "urgentColor")
cfg.assistIcon = false
State(false, "assistIconKeySize", "assistIconKeyPos", "assistIconBorderColor")
cfg.ess_on = false
State(false, "cdText", "keybind", "barIcon", "size", "keybindPadding")
State(true, "on", "thresholdSeconds")
cfg.uti_keybind, cfg.def_keybind, cfg.ext_keybind = false, false, false
State(false, "keybindStable", "keybindColor")
cfg.assistIcon = true
State(true, "keybindStable")
State(false, "keybindColor")
cfg.assistIcon, cfg.uti_keybind = false, true
State(true, "keybindStable", "keybindColor")
cfg.ess_on = true
picker.set("bar")
cfg.bar_barStacks = false
State(false, "barStackMax", "barStackEach", "barStackColorAt", "barStackColor")
cfg.bar_barStacks, cfg.bar_barStackColorAt = true, 0
State(false, "barStackColor")
State(true, "barStackMax", "barStackEach", "barStackColorAt")
cfg.bar_barStackColorAt = 3
State(true, "barStackColor")
picker.set("ess")
M.RequestRefresh()
assert(not Lit("glowLines") and not Lit("glowThickness") and not Lit("glowSpeed"), "today's styles grey the line rules")
local ok, why = P.RuleEnabled(ID, Suite.SuiteCatalog[ID].rules[KEYS.c1.glowLines], Page.KeyFn, true)
assert(ok == false and why:find("Pixel", 1, true) and why:find("Autocast", 1, true), "greyed with its reason: " .. tostring(why))
Config().ess_glowStyle = 5
M.RequestRefresh()
assert(Lit("glowLines") and Lit("glowThickness") and Lit("glowSpeed"), "Pixel glows use them")
Config().ess_glowStyle, Config().ess_pandemicStyle = 1, 6
M.RequestRefresh()
assert(Lit("glowLines") and not Lit("pandemicSize"), "an Autocast pandemic window uses them, not its thickness")
Config().ess_pandemicStyle = 4
-- Buff bars have no glow style: the pandemic window's alone decides.
picker.set("bar")
M.RequestRefresh()
assert(not Lit("glowLines"), "a still pandemic border greys them")
Config().bar_pandemicStyle = 5
M.RequestRefresh()
assert(Lit("glowLines") and Lit("barSpark"), "a Pixel pandemic window on Buff bars, and their spark")
Config().bar_pandemicStyle = 4
assert(not Control("swipeColor").isEnabled() and not Lit("swipeClass"), "buff bars draw no swipe")
-- The spark belongs to timer bars: a cooldown bar's only while it shows them.
picker.set("ess")
M.RequestRefresh()
assert(not Lit("barSpark") and Lit("swipeClass"), "cooldown icons: a swipe, no spark")
assert(Control("swipeColor").isEnabled(), "the swipe color is editable")
Config().ess_swipeClass = true
M.RequestRefresh()
assert(not Control("swipeColor").isEnabled(), "the class color replaces the swipe color")
Config().ess_swipeClass, Config().ess_cooldownDuration = false, true
M.RequestRefresh()
assert(Lit("barSpark"), "timer bars show a spark")
Config().ess_cooldownDuration = false
M.RequestRefresh()
-- A spell's own glow style: Pixel and Autocast after the four styles.
local field
for _, row in ipairs(Page.FIELDS) do if row.key == "glowStyle" then field = row end end
local values = assert(field, "glow style row").values
assert(values[1][1] == 0 and values[2][2] == "Blizzard alert" and values[5][2] == "Border" and values[6][1] == 5
    and values[6][2] == "Pixel" and values[7][1] == 6 and values[7][2] == "Autocast" and #values == 7, "per-spell glow styles")
print("suite_cdm_look_options_contract: ok")
end)() end
]=], "------------------------------------------------------------------ list edits")
