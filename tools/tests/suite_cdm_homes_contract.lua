-- Run against the loaded editor and its real catalog on each client.
local root, mode = assert(arg[1]), arg[4]
arg[4] = "fixture"
-- Undo refreshes the player's resources as well, using APIs bound at core load.
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))({ nativeUnitInputs = true })
arg[4] = mode
local P, M = F.P, F.M
F.world.widgets.Methods.SetMotionScriptsWhileDisabled = function() end
F.env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 0 end
assert(P.LoadEditors())
local Page, CDM = P.CDMPage, P.Suite.CDM
local mod = P.EditorRegistry.Module(Page.ID)
do
    local old = Page.selected
    Page.selected = "bar"
    for _, suffix in ipairs({ "layer", "cdLayer", "stackLayer" }) do
        local key = assert(CDM.KEYS.bar[suffix], "Buff bars missing " .. suffix)
        local template = P.catalog[Page.ID].rules[CDM.KEYS.c1[suffix]]
        local row = P.RuleRow(mod.page, Page.ID, template, Page.KeyFn)
        assert(Page.KeyFn(template.key) == key and row.min == 0 and row.max == 30 and row.format(0) == P.Tr("Auto"),
            "Buff bars need an Auto stop and layers 1-30 on " .. suffix)
        local saved = P.Get(Page.ID, key)
        row.set(30)
        assert(P.Get(Page.ID, key) == 30 and row.get() == 30)
        row.set(0)
        assert(P.Get(Page.ID, key) == -1 and row.get() == 0)
        if suffix == "cdLayer" or suffix == "stackLayer" then
            local parent = CDM.KEYS.bar.layer
            local prior = P.Get(Page.ID, parent)
            P.Set(Page.ID, parent, 26)
            assert(row.get() == 0 and row.stepBase() == 26, "Auto must step from the active bar")
            local panel = F.env.CreateFrame("Frame", nil, F.env.UIParent)
            local grid = P.W.SettingsRows({ key = mod.page, refreshers = {}, widgets = {} }, panel,
                { rows = { row }, columns = 1, width = 300 })
            local control = assert(grid.controls[row.id])
            local slider = control.slider or control
            slider._msuf2RefreshFromModel()
            local plus = slider._msuf2StepButtons[2]
            plus:GetScript("OnClick")(plus)
            assert(slider:GetValue() == 27, "the native + button stepped from Auto to 1")
            P.Set(Page.ID, parent, prior)
        end
        P.Set(Page.ID, key, saved)
    end
    Page.selected = old
end
local grids, settingsRows = {}, P.W.SettingsRows
function P.W.SettingsRows(ctx, parent, spec)
    local grid = settingsRows(ctx, parent, spec)
    for _, field in ipairs(spec.rows) do
        local key = tostring(field.id)
        if key:match("_anchor$") or key:find("_hiddenAlpha", 1, true) or key:match("_grow$") or key:match("_vertical$")
            or key:match("_fillAxis$") or key:match("_barIconSide$") or key:match("^pulse") then
            grids[field.id] = { field = field, parent = parent, widget = grid.controls[field.id] }
        end
    end
    return grid
end
local data = assert(P.CooldownManagerHomesData, "no cooldown homes")
local rules = P.catalog[Page.ID].rules
local registry = mod.registry
local expected = {
    spells = "listsData spellsData shareContents",
    rows = "cooldownDuration perRow laterPerRow maxIcons spacing height laterSize vertical grow align centerFirst overflow anchor anchorFrame side gap followCursor mouseX mouseY emptyX emptyY name kind on size x y",
    visibility = "vis alpha hideReady cooldownFixed oocAlpha hoverShow tooltips hideMounted hideVehicle hideResting hideSolo hideWorld hideFlying hideDead hideRaid hideParty hideNoTarget hideNoEnemy hideOutOfStock hideNoCharges hiddenAlpha fadeTime",
    icons = "digitsOnly iconShape zoom showIconBorder border borderTexture borderColor borderClass masque strata layer itemQuality itemCountRest",
    cooldown = "usableColor blackCooldown blackNoCharges desat swipeAlpha swipeColor swipeClass edge cdAlpha readyAlpha bling readyPulse"
        .. " readyTrigger flashStyle flashTime flashColor",
    glow = "procGlow readyGlow readyResources fullChargeGlow auraGlow glowStyle glowTint glowColor glowLines glowThickness glowSpeed",
    range = "range usable rangeColor",
    aura = "showAura auraSwipeColor",
    charges = "charges chargeSwipe chargeEdge barChargeSegments barChargeDim",
    number = "cdText cdSize cdX cdY cdLayer textTop",
    -- Bar stacks sit under the bar: the icon stack switch must not lock them.
    stacks = "stackText stackSize stackPos stackX stackY stackLayer",
    keybind = "keybind keybindSize keybindPos keybindBadge keybindBackground keybindBorder keybindPadding",
    next = "assist kickMark",
    buffs = "showMissing keepSlots",
    pandemic = "pandemic pandemicStyle pandemicColor pandemicSize",
    timer = "barWidth barHeight barTexture barColor barClass barBgAlpha barFill barSmooth fillAxis barSpark"
        .. " barStacks barStackMax barStackEach barStackMarks barStackColorAt barStackColor barStackColorAt2 barStackColor2 barStackColorAt3 barStackColor3",
    name = "barName",
    time = "barTime",
    icon = "barIcon barIconSide",
    general = "enabled raidEssentials specPositions showGCD pressFeedback potionStockIcon keybindStable soundChannel muteSounds",
    multiDot = "multiDotEnabled multiDotSpells multiDotThreshold multiDotLimit multiDotStyle multiDotRefreshOnly multiDotSize multiDotLabels multiDotCounter",
    dotAppearance = "multiDotGap multiDotBarWidth multiDotLabelSize multiDotTimeSize multiDotBarColor multiDotBackground multiDotMissing",
    dotAlerts = "multiDotPlates multiDotLabelGlow multiDotSide multiDotWarning multiDotWarnColor multiDotPandemic multiDotRingColor",
    dotLoad = "multiDotWorld multiDotPractice multiDotDungeon multiDotRaid multiDotLow",
    dotPosition = "multiDotX multiDotY",
    -- Own home: General locks while the module is off, and hiding Blizzard's bars matters exactly then.
    gameBars = "blizzard nativeCooldownVisibility:enabled",
    iconZoom = "globalScale globalZoom globalBorderTexture uiShape",
    font = "font fontOutline fontRendering fontShadow fontShadowOpacity fontShadowDistance cdColor stackColor keybindColor"
        .. " thresholdSeconds thresholdColor tenthsSeconds urgentSeconds urgentColor",
    animation = "animateNewIcons readyGlowCombat allGlowsCombat pulseCombat pulseSize pulseX pulseY pulseHold pulseMotion pulseName pulseCount",
    assisted = "assistIcon assistIconGCD assistIconSize assistIconAnchor assistIconVis assistIconAlpha assistIconBorder assistIconBorderTexture"
        .. " assistIconBorderColor assistIconZoom assistIconKeybind assistIconKeySize assistIconKeyPos assistIconX assistIconY",
}
for _, prefix in ipairs({ "cd", "stack", "keybind", "barName", "assistIconKey", "pulseName", "pulseCount",
    "totemCoverage", "totemPulse" }) do
    local key = prefix .. "Font"
    local rule = assert(rules[key], key)
    if not rule.hidden then
        if prefix ~= "pulseName" and prefix ~= "pulseCount" and not prefix:match("^totem") then
            expected.font = expected.font .. " " .. key .. "Override"
            assert(rule.enableKey == key .. "Override")
        end
        if prefix ~= "cd" and prefix ~= "stack" and prefix ~= "keybind" then
            expected.font = expected.font .. " " .. prefix .. "Color"
        end
        for _, suffix in ipairs({ "", "Outline", "Rendering", "Shadow", "ShadowOpacity", "ShadowDistance" }) do
            expected.font = expected.font .. " " .. key .. suffix
        end
        assert(rules[key .. "Shadow"].requiresChoice.key == key .. "Rendering")
        assert(rules[key .. "ShadowOpacity"].enableKey == key .. "Shadow")
    end
end
local function Check()
    local homes, owners = {}, {}
    for _, home in ipairs(data.homes) do
        assert(not homes[home.key], home.key)
        homes[home.key] = home
        local sections = {}
        for _, name in ipairs(home.sections) do sections[name:gsub("^%+", "")] = true end
        for section, keys in pairs(data.rules[home.key]) do
            assert(sections[section], section)
            for key in keys:gmatch("%S+") do
                key = key:gsub("^%*_", "")
                if owners[key] then return false, "duplicate " .. key end
                owners[key] = home.key
            end
        end
    end
    for home, list in pairs(expected) do
        for key in list:gmatch("%S+") do
            if owners[key] ~= home then return false, "missing or misplaced " .. key end
            owners[key] = nil
        end
    end
    if next(owners) then return false, "unknown " .. next(owners) end
    assert(#registry.Duplicates() == 0)
    local checks = 0
    for key, rule in pairs(rules) do
        if not rule.hidden then
            local record, bits = registry.Setting(key)
            local owner = key:match("^multiDot") and "multiDot" or rule.slot or "all"
            assert(record and registry.HasScope(bits, owner), key)
            for _, scope in ipairs(registry.Scopes()) do
                assert(registry.HasScope(bits, scope) == (scope == owner), "scope " .. key)
            end
            checks = checks + 1
        end
    end
    assert(checks > 900)
    return checks
end
local count = assert(Check())
local support = dofile(root .. "/tools/tests/suite_homes_support.lua")
local function VerifyHomes()
    support.Reset(P, Page.ID)
    local failures = support.Check(P, Page.ID)
    return #failures == 0, table.concat(failures, "\n")
end
assert(VerifyHomes())
local function CheckBar(slot)
    local seen = {}
    for _, home in ipairs(data.homes) do
        local part = registry.Part(home.key)
        local any = home.key == "spells"
        for _, suffix in ipairs(home.suffixes) do
            local key = CDM.KEYS[slot][suffix]
            if key and Page.Relevant(slot, suffix) then
                assert(not seen[key] and registry.PartOf(key) == part, key)
                assert(mod.adapter.RowShown({ keys = { key } }, slot), "hidden " .. key)
                seen[key], any = home.key, true
            end
        end
        assert(mod.adapter.Listed(part, slot) == any, slot .. " " .. home.key)
    end
    for suffix, key in pairs(CDM.KEYS[slot]) do
        assert((seen[key] ~= nil) == Page.Relevant(slot, suffix), "coverage " .. key)
    end
end
for _, info in ipairs(CDM.SLOTS) do
    local config, keys = P.S.Config(Page.ID), CDM.KEYS[info.key]
    local duration, kind = config[keys.cooldownDuration], config[keys.kind]
    CheckBar(info.key)
    if keys.cooldownDuration then
        config[keys.cooldownDuration] = true
        CheckBar(info.key)
        config[keys.cooldownDuration] = duration
    end
    if info.custom then
        for _, value in ipairs({ CDM.KIND.AURA_ICON, CDM.KIND.AURA_BAR }) do
            config[keys.kind] = value
            CheckBar(info.key)
        end
        config[keys.kind] = kind
    end
end
assert(data.byKey.visibility.label == "Visibility")
-- Border textures: MSUF's list on All bars, "Same as All bars" first on a bar, and one shape rule for icons only.
do
    local ID, bridge = Page.ID, P.Suite.HostBridge
    local config, keys, styles = P.S.Config(ID), CDM.KEYS.ess, bridge.BorderStyles
    local selected, shape, duration = Page.selected, config[keys.iconShape], config[keys.cooldownDuration]
    bridge.BorderStyles = function()
        return { List = function() return { { value = "SOLID", text = "Solid" }, { value = "LSM:Frame", text = "Frame" } } end }
    end
    local function Values(key)
        local out = {}
        for i, item in ipairs(P.RuleRow(Page.PAGE, ID, rules[key]).values()) do out[i] = item.value .. "=" .. item.text end
        return table.concat(out, " ")
    end
    assert(Values("globalBorderTexture") == "SOLID=Solid LSM:Frame=Frame", Values("globalBorderTexture"))
    for _, key in ipairs({ keys.borderTexture, CDM.KEYS.bar.borderTexture, "assistIconBorderTexture" }) do
        assert(Values(key) == "=" .. P.Tr("Same as All bars") .. " SOLID=Solid LSM:Frame=Frame", key .. ": " .. Values(key))
        assert(P.RuleValueText(ID, rules[key], "") == P.Tr("Same as All bars"))
    end
    config[keys.borderTexture] = "LSM:Gone"
    assert(Values(keys.borderTexture):find("LSM:Gone=" .. P.Tr("Unavailable texture: %s"):format("LSM:Gone"), 1, true),
        "missing media must stay visible as the bar's choice")
    config[keys.borderTexture] = ""
    bridge.BorderStyles = styles
    assert(P.catalog.playerAuras.rules.borderTexture.border == "style", "player auras offer the same list")

    Page.selected = "ess"
    local rule = rules[keys.borderTexture]
    for index, id in ipairs(P.Suite.IconShapeIds) do
        config[keys.iconShape] = index
        assert((P.Gates[ID](rule)) == (index == 1 or id == "ROUNDED"), "border texture gate for " .. id)
    end
    config[keys.iconShape], config[keys.cooldownDuration] = 2, true
    assert((P.Gates[ID](rule)), "a timer row takes a border texture under every icon shape")
    config[keys.iconShape], config[keys.cooldownDuration] = shape, duration
    Page.selected = selected
end
-- Per icon, so "Fade to opacity" under the bar's hide rules does not act on them.
assert(data.rules.visibility["Icon visibility"] == "*_hideReady *_cooldownFixed *_hideOutOfStock *_hideNoCharges")
assert(data.rules.visibility["Bar visibility"] == "*_vis *_alpha *_oocAlpha")
assert(data.rules.cooldown["Icon opacity"] == "*_cdAlpha *_readyAlpha")
local rows = data.rules.visibility
local saved = rows.Fade
rows.Fade = nil
assert(not Check() and not VerifyHomes(), "missing rule passed")
rows.Fade = saved .. " *_unknown"
assert(not Check() and not VerifyHomes(), "unknown setting passed")
rows.Fade = saved .. " *_vis"
assert(not Check(), "duplicate setting passed")
rows.Fade = saved
assert(VerifyHomes())
print("Cooldown homes", arg[2], count)

local methods = F.world.widgets.Methods
methods.IsVisible = function(self)
    local parent = self:GetParent()
    return self:IsShown() and (not parent or parent:IsVisible())
end
local function Click(button) button:GetScript("OnClick")(button, "LeftButton") end
assert(M.SyncExternalHistoryState())
local S, ID = P.S, Page.ID
local shown, released, live, playing = {}, {}, false, false
S.CooldownManagerSetPreview = function(on) live = on end
S.CooldownManagerSimulate = function(on) playing = on return on end
S.CooldownManagerSpec = function() return 71, "Arms" end
local entries = { { key = "s133", texture = 123, family = CDM.FAMILY.COOLDOWN, name = "Fireball" } }
-- Buffs and Buff bars do not own a glowStyle key. Both need a real
-- entry on the first paint to exercise the automatically selected tile.
local auras = { { key = "a1459", texture = 124, family = CDM.FAMILY.AURA, name = "Arcane Intellect" } }
S.CooldownManagerBarEntries = function(slot)
    if slot == "buf" or slot == "bar" then return auras end
    return slot == "ess" and entries or {}
end
local renderW, renderH = 0, 0
S.CooldownManagerRenderPreview = function(parent, slot, width, height)
    parent.fitHeight = height
    renderW, renderH = width, height
    shown[slot], released[parent] = parent, nil
    if not parent.sample then
        parent.sample = F.env.CreateFrame("Frame", nil, parent)
        parent.sample:SetSize(200, 48)
    end
    return parent.sample
end
S.CooldownManagerReleasePreview = function(parent) released[parent] = true end
-- Restore Buffs on the very first visit. The body gets its anchored size after
-- the page refresh, without another size event, tab click or manual Layout.
local tabs = P.Suite.HostBridge.GetPersistentMenuState(M, "MSUF_Suite_CooldownTabs")
-- Cold first open for Defensives and Potions with delayed opposing-anchor settlement (body and canvas start 0x0).
local fire = F.MenuWorld.FireScript
for _, slot in ipairs({ "def", "ext" }) do
    M.activeKey = nil
    M.InvalidatePage(Page.PAGE)
    tabs.tab, tabs.shared = slot, false
    renderW, renderH = 0, 0
    -- Menu2 can have a visible wrapper and tabs before the editor inside
    -- reports visibility or dimensions. Neither event has to fire again.
    local build, scrollWidth = Page.BuildColumn, M.scrollFrame:GetWidth()
    if slot == "def" then
        Page.BuildColumn = function(editor, column)
            local preview = build(editor, column)
            editor.body.IsVisible = function() return false end
            return preview
        end
    end
    assert(M.SelectPage(Page.PAGE))
    Page.BuildColumn = build
    local cold = assert(mod.nav.ui)
    if slot == "def" then
        fire(cold.body, "OnShow")
        fire(cold.previewBody, "OnShow")
        F.env.C_Timer.After(0, function()
            cold.body.IsVisible = nil
            M.scrollFrame:SetWidth(1548)
        end)
    end
    cold.elementPanel.clip:SetSize(0, 0)
    cold.inspector.allHolder.clip:SetSize(0, 0)
    cold.previewBody:SetSize(0, 0)
    cold.canvas:SetSize(0, 0)
    cold.body:SetSize(1500, 720)
    F.mw:RunTimers(1000)
    assert(not cold.cdmLayoutPending and cold.columns, slot .. " cold first open did not settle")
    if slot == "def" then
        assert(cold.stackPreview == false and cold.head:GetWidth() == 1548 - 2 * cold.builder.x,
            "delayed first open skipped fitting the header and columns to the viewport")
        M.scrollFrame:SetWidth(scrollWidth)
    end
    assert(cold.body:GetNumPoints() == 2, "an already positioned editor lost its normal anchors")
    assert((cold.elementPanel.contentHeight or 0) > 0 and #cold.elementPanel.order > 0, slot .. " parts list stayed empty")
    assert(cold.inspector.part and cold.inspector.part.key == "spells" and cold.grid and cold.grid.mSlot == slot,
        slot .. " inspector stayed empty")
    assert(cold.inspector.allHolder.content:GetWidth() >= 200, slot .. " inspector content stayed 1px wide")
    assert(cold.previewW == cold.columns.preview and renderW > 200 and renderH > 200 and cold.zoom.current > 0.1,
        slot .. " preview stayed empty or collapsed")
    -- A retained, live page can receive only the intermediate resize.
    cold.body:SetSize(0, 0)
    fire(cold.body, "OnSizeChanged", 0, 0)
    cold.body:SetSize(1464, 852)
    F.mw:RunTimers(1000)
    assert(cold.laidWidth == 1464 and cold.laidHeight == 852 and cold.previewW == cold.columns.preview
        and cold.grid.mSlot == slot and not cold.cdmLayoutPending, "resize left the old workspace in place")
    -- The stacked layout owns the extra preview height. Reapplying the
    -- host's shorter band from each deferred check starts a resize loop.
    local fit, fits = cold.fitPage, 0
    cold.fitPage = function() fits = fits + 1 end
    cold.stackPreview = true
    cold.body:SetSize(796, 966)
    fire(cold.body, "OnSizeChanged", 796, 966)
    F.mw:RunTimers(1000)
    assert(fits == 0 and cold.columns.stacked and not cold.cdmLayoutPending, "stacked resize refitted the host band")
    local section = cold.body:GetParent()
    local stackedHeight = section:GetHeight()
    fire(section, "OnShow")
    assert(section:GetHeight() == stackedHeight and cold.previewContentHeight == cold.columns.visible,
        "the host and the cooldown editor reserved different heights for the stacked preview")
    cold.fitPage = fit
    fire(cold.previewBody, "OnHide")
end
-- Menu2 mounts a hidden page. Docking the header changes the viewport,
-- then the preview can receive OnShow before the body and section. A
-- child must not start a scope layout that resizes its own ancestors.
for _, viewport in ipairs({ { "buf", 954, 784, 709 }, { "buf", 1511, 1027, 952 }, { "all", 1511, 1027, 952 } }) do
    local slot, width, full, docked = unpack(viewport)
    M.activeKey = nil
    M.InvalidatePage(Page.PAGE)
    tabs.tab, tabs.shared = slot, false
    local oldW, oldH = M.scrollFrame:GetSize()
    M.scrollFrame:SetSize(width, full)
    local attach, shown = Page.AttachLooks, false
    Page.AttachLooks = function(editor)
        attach(editor)
        local body, wrapper = editor.body, editor.ctx.wrapper
        local section = body:GetParent()
        body:SetSize(section:GetWidth() - 24, section:GetHeight() - 16)
        local show = wrapper.Show
        function wrapper:Show()
            show(self)
            if shown then return end
            shown = true
            M.scrollFrame:SetHeight(docked)
            local before = section:GetHeight()
            fire(editor.previewBody, "OnShow")
            assert(section:GetHeight() == before, "preview OnShow resized the editor section before its own OnShow")
            local builtWidth = section:GetWidth()
            fire(body, "OnShow")
            assert(section:GetWidth() == builtWidth, "body OnShow resized its own parent")
            fire(section, "OnShow")
            body:SetSize(section:GetWidth() - 24, section:GetHeight() - 16)
        end
    end
    assert(M.SelectPage(Page.PAGE))
    Page.AttachLooks = attach
    F.mw:RunTimers(1000)
    local cold = assert(mod.nav.ui)
    assert(shown and cold.live and cold.scope == slot and cold.looks.active == (slot == "all"))
    local body, section = cold.body, cold.body:GetParent()
    assert(cold.laidHeight == body:GetHeight() and body:GetNumPoints() == 2 and not cold.cdmLayoutPending)
    -- A size callback can run in the middle of changing a section's width.
    -- It must not lay out the children and write back the section height.
    local previous, oldLayout = section:GetHeight(), cold.laidWidth
    M.scrollFrame:SetHeight(docked + 40)
    body:SetSize(width - 48, previous - 16)
    fire(body, "OnSizeChanged", body:GetSize())
    assert(section:GetHeight() == previous and cold.laidWidth == oldLayout, "nested layout during body resize")
    local pending = assert(cold.cdmLayoutPending)
    body:SetSize(width - 48, previous + 24)
    fire(body, "OnSizeChanged", body:GetSize())
    assert(cold.cdmLayoutPending == pending, "duplicate resize work")
    F.mw:RunTimers(1000)
    assert(section:GetHeight() == previous + 40 and cold.laidWidth == body:GetWidth() and cold.laidHeight == body:GetHeight())
    assert(not cold.cdmLayoutPending and body:GetNumPoints() == 2)
    fire(cold.previewBody, "OnHide")
    M.scrollFrame:SetSize(oldW, oldH)
end
-- When the whole page has no rectangle, do not detach the editor or
-- keep checking forever. A later real resize must still recover it.
do
    M.activeKey = nil
    M.InvalidatePage(Page.PAGE)
    tabs.tab, tabs.shared = "buf", false
    assert(M.SelectPage(Page.PAGE))
    local cold = assert(mod.nav.ui)
    local body, reads = cold.body, 0
    local rect = body.GetRect
    body:SetSize(0, 0)
    cold.previewBody:SetSize(0, 0)
    cold.canvas:SetSize(0, 0)
    function body:GetRect() reads = reads + 1 end
    F.mw:RunTimers(1000)
    assert(reads > 0 and reads < 10 and not cold.cdmLayoutPending, "unplaced editor kept polling")
    assert(body:GetNumPoints() == 2, "an unsettled page lost its native anchors")
    body.GetRect = rect
    body:SetSize(905, 644)
    fire(body, "OnSizeChanged", 905, 644)
    F.mw:RunTimers(1000)
    assert(cold.laidWidth == 905 and cold.laidHeight == 644 and not cold.cdmLayoutPending)
    assert(cold.live and cold.scope == "buf" and cold.grid.mSlot == "buf" and cold.inspector.part.key == "spells")
    assert(cold.previewW == cold.columns.preview and cold.previewW > 0)
    fire(cold.previewBody, "OnHide")
    fire(body, "OnSizeChanged", 905, 644)
    assert(not cold.cdmLayoutPending, "hidden editor scheduled resize work")
end
M.activeKey = nil
M.InvalidatePage(Page.PAGE)
tabs.tab = "buf"
assert(M.SelectPage(Page.PAGE))
local ui = assert(mod.nav.ui)
local looks = assert(ui.looks)
assert(ui.live and ui.scope == "buf" and Page.selected == "buf" and not looks.active)
if M.CopyDialog then
    local make, api = M.UnitSectionsShared.MakeScopeCopyPopup
    M.UnitSectionsShared.MakeScopeCopyPopup = function(...)
        api = make(...)
        return api
    end
    Click(ui.copy)
    M.UnitSectionsShared.MakeScopeCopyPopup = make
    local box = assert(api and api.GetPopup(), "bar header did not open the scope picker")
    assert(box:IsShown() and api.from and api.target == "buf" and api.source ~= "all")
    Click(box.to)
    Click(box._targetBtns.ess)
    assert(api.source == "buf" and api.target == "ess" and Page.selected == "buf")
    Click(box.from)
    Click(box._targetBtns.uti)
    assert(api.source == "uti" and api.target == "buf" and not box._targetBtns.all:IsShown())
    Page.Select("ess")
    assert(not box:IsShown(), "new bar still showed the previous copy")
    local ess, uti = CDM.KEYS.ess, CDM.KEYS.uti
    local off = CDM.OVERFLOW.OFF
    local oldConfirm, answer = P.Confirm
    P.Confirm = function(_, _, callback) answer = callback end
    local function Value(key) return P.Get(Page.ID, key) end
    assert(P.SetMany(Page.ID, {
        [ess.cooldownDuration] = true, [ess.barWidth] = 213, [ess.barHeight] = 19, [ess.size] = 47,
        [ess.overflow] = CDM.SLOT_INDEX.uti + off, [ess.maxIcons] = 3, [ess.side] = 2, [ess.gap] = 5,
        [uti.cooldownDuration] = false, [uti.barWidth] = 88, [uti.barHeight] = 13, [uti.size] = 22,
        [uti.overflow] = off, [uti.gap] = 22, [uti.side] = 1,
    }))
    local steps = #M.historyUndo
    Click(ui.copy)
    Click(box.to)
    Click(box._targetBtns.uti)
    Click(box.run)
    assert(answer and #M.historyUndo == steps)
    answer()
    P.Confirm = oldConfirm
    assert(Value(uti.cooldownDuration) and Value(uti.barWidth) == 213 and Value(uti.barHeight) == 19)
    assert(Value(uti.overflow) == off and Value(uti.gap) == 22 and Value(uti.side) == 1, "whole copy moved the bar or created a loop")
    assert(#M.historyUndo == steps + 1 and M.Undo() and not Value(uti.cooldownDuration))
    assert(Value(uti.barWidth) == 88 and Value(uti.barHeight) == 13)
    assert(P.Set(Page.ID, ess.cooldownDuration, false))
    Page.OpenSettingsCopy(ui.copy, "ess", data.byKey.rows)
    Click(box._targetBtns.uti)
    Click(box.run)
    assert(Value(uti.size) == 47 and Value(uti.gap) == 22 and Value(uti.side) == 1 and Value(uti.overflow) == off)
    assert(M.Undo() and Value(uti.size) == 22)
    Page.OpenSettingsCopy(ui.copy, "ess", data.byKey.rows)
    Click(box.from)
    Click(box._targetBtns.uti)
    Click(box.run)
    assert(Value(ess.size) == 22 and Value(ess.gap) == 5 and Value(ess.side) == 2 and M.Undo() and Value(ess.size) == 47)
    assert(M.Undo() and M.Undo(), "restore the two fixture setup steps")
    Page.Select("buf")
end
ui.elementPanel.clip:SetSize(0, 0)
ui.inspector.allHolder.clip:SetSize(0, 0)
ui.previewBody:SetSize(0, 0)
ui.canvas:SetSize(0, 0)
ui.body:SetSize(1500, 720)
F.mw:RunTimers(1000)
assert(ui.columns and ui.laidWidth == 1500 and ui.laidHeight == 720, "first Buffs visit left the editor empty")
assert(ui.elementPanel:IsVisible() and ui.elementPanel:GetWidth() == ui.columns.list)
assert((ui.elementPanel.contentHeight or 0) > 0 and #ui.elementPanel.order > 0, "first visit left the parts list empty")
assert(ui.inspector:IsVisible() and ui.inspector.part and ui.inspector.part.key == "spells" and ui.grid and ui.grid.mSlot == "buf")
assert(ui.inspector.allHolder.content:GetWidth() >= 200, "first visit collapsed inspector scroll content to 1px")
assert(ui.preview.frame:IsVisible() and ui.preview.frame:GetWidth() == ui.columns.preview and shown.buf == ui.stage)
assert(ui.previewW == ui.columns.preview and ui.previewH == 720, "first visit never repainted the preview at its settled size")
assert(renderW > 200 and renderH > 200 and ui.zoom.current > 0.1, "unsettled canvas collapsed the preview to 1% scale")
assert(not ui.cdmLayoutPending, "settled first Buffs visit kept polling")
-- Reading a cold frame's dimensions can synchronously deliver its pending size
-- change. The in-progress layout must consume that geometry and render once.
do
    local width, render = ui.previewBody.GetWidth, S.CooldownManagerRenderPreview
    local paints, resized = 0, false
    ui.canvas:SetSize(610, 470)
    ui.previewBody.GetWidth = function(self)
        if not resized then
            resized = true
            fire(self, "OnSizeChanged", width(self), self:GetHeight())
        end
        return width(self)
    end
    S.CooldownManagerRenderPreview = function(...)
        paints = paints + 1
        return render(...)
    end
    ui.PaintPreview()
    ui.previewBody.GetWidth, S.CooldownManagerRenderPreview = width, render
    assert(resized and paints == 1 and ui.canvasW == 610 and ui.canvasH == 470,
        "reading preview geometry caused " .. paints .. " paints")
end
ui.canvas:SetSize(640, 480)
fire(ui.canvas, "OnSizeChanged", 640, 480)
assert(ui.canvasW == 640 and ui.canvasH == 480, "late canvas size change did not repaint the preview")
ui.elementPanel.laidClipWidth, ui.elementPanel.contentHeight = nil, nil
ui.elementPanel.clip:SetSize(ui.columns.list - 2, 600)
fire(ui.elementPanel.clip, "OnSizeChanged", ui.columns.list - 2, 600)
assert((ui.elementPanel.contentHeight or 0) > 0 and ui.elementPanel.laidClipWidth == ui.columns.list - 2,
    "late parts clip size change did not lay out rows")
-- A cached copy has old columns. Switch before its new size settles.
fire(ui.previewBody, "OnHide")
ui.body:SetSize(0, 720)
fire(ui.body, "OnSizeChanged", 0, 720)
fire(ui.previewBody, "OnShow")
Click(ui.chips.uti)
ui.body:SetSize(1340, 720)
F.mw:RunTimers(1000)
assert(ui.laidWidth == 1340 and ui.scope == "uti" and ui.grid.mSlot == "uti", "late layout lost the current bar")
-- Closing the window before the next frame must leave the preview released.
fire(ui.previewBody, "OnHide")
fire(ui.previewBody, "OnShow")
ui.body:SetSize(1500, 720)
fire(ui.previewBody, "OnHide")
F.mw:RunTimers(1000)
assert(not live and not ui.live and released[ui.stage] and ui.laidWidth == 1340, "hidden editor laid itself out")
-- A maximized wrapper can still measure zero on the first deferred pass.
-- No second resize callback is guaranteed after the header has settled.
ui.body:SetSize(0, 0)
fire(ui.body, "OnSizeChanged", 0, 0)
fire(ui.previewBody, "OnShow")
looks.frame:SetSize(0, 0)
looks.holder.clip:SetSize(0, 0)
Click(ui.allTab)
if not looks.built then fire(looks.frame, "OnShow") end
assert(looks.built and not looks.cardWidth and looks.paintPending, "zero-width All bars should start pending layout")
local frames = 0
local function LateWidth()
    frames = frames + 1
    if frames < 6 then return F.env.C_Timer.After(0, LateWidth) end
    ui.body:SetSize(1464, 852)
end
F.env.C_Timer.After(0, LateWidth)
F.mw:RunTimers(1000)
assert(not ui.cdmLayoutPending, "a ready page must stop checking its layout")
assert(ui.laidWidth == 1464 and ui.laidHeight == 852 and ui.looks.active and ui.preview.frame:GetWidth() > 0,
    "maximized All bars stayed empty after the first frame reported zero")
assert(looks.cardWidth and looks.cardWidth > 0 and not looks.paintPending,
    "maximized All bars looks stayed un-laid-out after body settled")
assert(ui.previewW == ui.columns.preview and ui.previewH == 852,
    "maximized All bars overview never repainted at its settled size")
do
    assert(ui.multiDotTab and ui.multiDotTab:IsVisible(), "Multi-DoT needs a visible tab beside the bars")
    local before, cursor = {}, Page.Cursor
    for _, key in ipairs({"multiDotSpells","multiDotEnabled","multiDotStyle","multiDotX","multiDotY","multiDotLabels",
        "multiDotLimit","multiDotThreshold","multiDotSize","multiDotLow","multiDotGap","multiDotLabelGlow","multiDotPlates",
        "multiDotPandemic","multiDotRefreshOnly","enabled","spellsData"}) do
        before[key] = P.Get(ID, key)
    end
    local oldEncode, oldDecode, store = F.env.MSUF_EncodeCompactTable, F.env.MSUF_TryDecodeCompactString, {}
    F.env.MSUF_EncodeCompactTable = function(tbl, prefix)
        store[#store+1] = P.Suite.CopyValue(tbl)
        return prefix .. ":" .. #store
    end
    F.env.MSUF_TryDecodeCompactString = function(text)
        local n = tonumber(text:match("^MSUF3:(%d+)$"))
        return n and P.Suite.CopyValue(store[n])
    end
    assert(P.SetMany(ID, { multiDotSpells = "71=703,1943", multiDotStyle = 1, multiDotX = 0, multiDotY = 0,
        multiDotThreshold = 2, multiDotLimit = 5, multiDotLow = false, multiDotSize = 32, multiDotGap = 7, multiDotLabels = 2 }))
    Click(ui.multiDotTab)
    assert(ui.scope == "multiDot" and not ui.looks.active and ui.inspectedKey == "multiDot",
        "Multi-DoT opens its own settings from All bars")
    assert(ui.dotPreview and ui.dotPreview:IsShown(), "the tracker needs its own interactive preview")
    local view = ui.dotPreview
    local dots = assert(ui.dotGrid, "Multi-DoT needs the CDM spell list before its ID field")
    local function RefreshDoTs()
        mod.allSettings.Refresh(ui)
        ui.PaintPreview()
    end
    assert(dots.list and dots:Tile("m1943") and dots.count==2 and dots.plus:IsVisible(), "DoT list hidden on opening tab")
    assert(view.add:IsVisible() and dots:Tile("m1943"):IsVisible())
    local normalLists, normalGrid = P.Get(ID, "listsData"), ui.grid
    assert(dots:Tile("m1943").title and dots:Tile("m1943").icon and dots:Tile("m1943").remove)
    Click(dots:Tile("m1943"))
    assert(Page.popover:IsShown() and Page.popover.dot and Page.popover.key=="m1943")
    assert(Page.popover.rows.auraGlow:IsShown() and Page.popover.rows.sound:IsShown())
    Click(Page.popover.rows.auraGlow.on)
    assert(Page.SpellField("m1943","auraGlow") and Page.popover:IsShown())
    assert(Page.ResetSpell("m1943"))
    Page.popover:Hide()
    assert(ui.dotEnable:IsVisible() and not ui.copy:IsShown() and not ui.resetBar:IsShown())
    Click(ui.dotEnable)
    assert(P.Get(ID, "multiDotEnabled") ~= before.multiDotEnabled, "toggle the tracker directly from its tab")
    assert(view.columns[2].title:GetText()=="B" and view.columns[2].cells[2].time:GetText()=="1.8")
    do
        assert(not view.labelGlow, "default profiles do not allocate a glowing label")
        assert(P.SetMany(ID, {multiDotLabelGlow=true,multiDotPandemic=false,multiDotPlates=2}))
        ui.PaintPreview()
        local glow = assert(view.labelGlow, "the expiring sample needs a label glow")
        assert(glow:IsVisible() and view.marker:GetText()=="B" and not view.timer.frame:IsShown())
        Click(view.plate)
        assert(not glow:IsShown(), "an enemy with no DoTs must not glow")
        Click(view.plate)
        assert(glow:IsShown() and view.labelGlow==glow, "reuse the label for a new expiring DoT")
        Click(view.plate)
        assert(not glow:IsShown(), "a fresh DoT does not glow")
        Click(view.plate)
        assert(P.Set(ID,"multiDotLabels",1))
        ui.PaintPreview()
        assert(glow:IsShown() and view.marker:GetText()=="2")
        for _, changes in ipairs({ {multiDotLow=true}, {multiDotLow=false,multiDotPlates=3},
            {multiDotPlates=1,multiDotLabels=3}, {multiDotLabels=2,multiDotLabelGlow=false} }) do
            assert(P.SetMany(ID,changes))
            ui.PaintPreview()
            assert(not glow:IsShown(), "disabled or hidden label kept its glow")
        end
        assert(P.Set(ID,"multiDotPandemic",true))
        ui.PaintPreview()
    end
    local icon = view.columns[1].cells[1].frame
    assert(icon:GetScript("OnClick"), "a DoT icon should open the regular CDM spell popover")
    Click(icon)
    local pop = Page.popover
    assert(pop:IsShown() and pop.slot=="multiDot" and pop.key=="m703" and pop.anchor==icon)
    assert(not pop.move:IsShown() and not pop.remove:IsShown())
    assert(not pop.detach or not pop.detach:IsShown(), "Multi-DoT must not offer a detach action")
    assert(pop.rows.auraGlow:IsShown() and pop.rows.timeText:IsShown() and pop.rows.pandemic:IsShown())
    assert(pop.rows.sound:IsShown() and pop.rows.lossSound:IsShown() and pop.tabs.glow:IsShown())
    assert(not pop.rows.readyGlow or not pop.rows.readyGlow:IsShown())
    local other = Page.SpellField("d703","auraGlow")
    Click(pop.rows.auraGlow.on)
    assert(Page.SpellField("m703","auraGlow")==true and Page.SpellField("d703","auraGlow")==other)
    assert(pop:IsShown() and pop.key=="m703","editing does not close the spell window")
    Click(pop.tabs.glow)
    assert(pop.pages.glow:IsShown())
    Click(pop.rows.sound.choice)
    assert(Page.soundPicker:IsShown(), "use the CDM sound list")
    local pickSound = Page.soundPicker.onPick
    Page.soundPicker:Hide()
    pickSound("kit:8959")
    assert(Page.SpellField("m703","sound")=="kit:8959")
    Click(pop.spec)
    Click(pop.rows.auraGlow.off)
    assert(Page.SpellField("m703","auraGlow")==false and Page.EffectiveSpells(72).m703.auraGlow==true)
    Click(pop.rows.auraGlow.reset)
    Click(pop.all)
    assert(Page.SetSpellField("m703","timeText",3))
    ui.PaintPreview()
    assert(not view.columns[1].cells[1].time:IsShown() and view.columns[1].cells[2].time:IsShown())
    Click(view.columns[2].cells[2].frame)
    pickSound("kit:8960")
    assert(pop.key=="m1943" and not Page.SpellField("m1943","sound"))
    Click(view.columns[2].cells[1].frame)
    assert(pop.key=="m703" and Page.SpellField("m703","sound")=="kit:8959")
    Click(pop.rows.auraGlow.reset)
    assert(not Page.SpellField("m703","auraGlow") and Page.SpellField("m703","sound"))
    assert(Page.ResetSpell("m703"))
    assert(not Page.SetSpellField("m703","readyGlow",true) and not CDM.ValidEntryKey("m703"))
    pop:Hide()
    local add, twoHeight = dots.plus, dots.height
    local oldBook, oldAlias = Page.PickerStock.EachBookSpell, P.Suite.HostBridge.ForeverAuraAliases
    local oldSpell = F.env.C_Spell
    Page.PickerStock.EachBookSpell = function(visit) visit(703) visit(8631) visit(589) visit(594) end
    P.Suite.HostBridge.ForeverAuraAliases = function(id)
        if id==703 or id==8631 then return {703,8631} end
        if id==589 or id==594 then return {589,594} end
    end
    F.env.C_Spell = setmetatable({ GetSpellName = function(id) return "Test "..id end }, { __index = oldSpell })
    Click(add)
    assert(Page.picker:IsShown() and Page.picker.choose and Page.picker.choose.Pick(703))
    local offered = {}
    for i=1,Page.picker.count do
        local item=Page.picker.items[i]
        if item.kind=="entry" then offered[item.key]=true end
    end
    assert(offered[589] and not offered[703], "offer new DoTs only")
    if P.Suite.Client.isForever then assert(not offered[8631] and not offered[594],"skip duplicate Forever ranks") end
    Page.PickerStock.EachBookSpell, P.Suite.HostBridge.ForeverAuraAliases = oldBook, oldAlias
    F.env.C_Spell = oldSpell
    assert(not Page.picker.choose.Pick(589))
    Page.picker:Hide()
    RefreshDoTs()
    assert(view.columns[1].cells[3].frame.spell==589, "the picker adds a third editable DoT")
    assert(dots.count==3 and dots.height>twoHeight and dots:Tile("m589"):IsVisible(), "list did not follow picker")
    Click(view.columns[1].cells[3].frame)
    assert(pop.dotIndex==3 and pop.key=="m589" and pop.dotActions[1]:IsShown())
    Click(pop.dotActions[1])
    RefreshDoTs()
    assert(P.Get(ID,"multiDotSpells")=="71=703,589,1943" and not pop:IsShown())
    Click(view.columns[2].cells[2].frame)
    Click(pop.dotActions[3])
    RefreshDoTs()
    assert(not view.columns[1].cells[3].frame:IsShown())
    assert(dots.count==2 and dots.height==twoHeight)
    local function DropDot(from, target, after)
        dots.dragTile, dots.dropTile, dots.dropAfter = dots.tiles[from], target, after
        dots:Drop()
        RefreshDoTs()
    end
    DropDot(2, dots.tiles[1], false)
    assert(P.Get(ID,"multiDotSpells")=="71=1943,703" and view.columns[1].cells[1].frame.key=="m1943")
    assert(dots.tiles[1].key=="m1943", "list and preview order differ")
    DropDot(1, dots.plus, false)
    assert(P.Get(ID,"multiDotSpells")=="71=703,1943")
    Click(dots:Tile("m703").remove)
    RefreshDoTs()
    assert(P.Get(ID,"multiDotSpells")=="71=1943" and dots.count==1)
    dots:Tile("m1943"):GetScript("OnClick")(dots:Tile("m1943"),"MiddleButton")
    RefreshDoTs()
    assert(P.Get(ID,"multiDotSpells")=="71=-" and dots.count==0 and dots.plus:IsVisible())
    Click(view.add)
    assert(Page.picker:IsShown() and not Page.picker.choose.Pick(703))
    Page.picker:Hide()
    RefreshDoTs()
    assert(dots:Tile("m703") and P.Get(ID,"multiDotSpells")=="71=703")
    assert(P.Set(ID,"multiDotSpells","71=703,1943,589,34914,335467,1079"))
    DropDot(1, dots.plus, false)
    assert(dots.count==6 and not dots.plus:IsShown() and not view.add:IsEnabled())
    assert(P.Set(ID,"multiDotSpells","71=703,1943"))
    RefreshDoTs()
    assert(ui.grid==normalGrid and P.Get(ID,"listsData")==normalLists, "separate from ordinary bars")
    F.env.MSUF_EncodeCompactTable, F.env.MSUF_TryDecodeCompactString = oldEncode, oldDecode
    pop:Hide()
    Click(view.columns[2])
    assert(view.columns[2].cells[2].time:GetText()=="–" and P.Get(ID,"multiDotSpells")=="71=703,1943")
    Click(view.minus) Click(view.minus)
    assert(view.notice:IsShown() and not view.group:IsShown(), "demo respects enemy threshold")
    Click(dots:Tile("m1943"))
    ui.PaintPreview()
    assert(pop:IsShown() and pop.key=="m1943", "list editing remains available below the enemy threshold")
    local config = S.Config
    local copy = P.Suite.CopyValue(S.Config(ID))
    S.Config = function(key, ...) if key == ID then return copy end return config(key, ...) end
    Click(dots:Tile("m1943").remove)
    ui.PaintPreview()
    S.Config = config
    assert(not pop:IsShown() and P.Get(ID,"multiDotSpells")=="71=703,1943", "do not edit a new profile through a stale row")
    RefreshDoTs()
    Click(view.plus) Click(view.plus)
    for style = 1,3 do
        if style > 1 then assert(P.Set(ID,"multiDotStyle",style)) end
        ui.PaintPreview()
        Click(dots:Tile("m1943"))
        local barColor = pop.rows.barColor
        assert(pop:IsShown() and ((barColor and barColor:IsShown()) or false)==(style~=1), "per-spell style follows the display")
        pop:Hide()
        local p = CDM.MultiDot.Layout({}, S.Config(ID), true)
        local w,h = CDM.MultiDot.Bounds(p,3)
        assert(view.group:GetWidth()==w and view.group:GetHeight()==h, "sample disagrees with live display")
        local _,_,_,x,y = view.columns[2]:GetPoint(1)
        assert((style==3 and x==0 and y < -p.header) or (style~=3 and x==p.width+7), "wrong display axis")
    end
    local x,y=120,100
    Page.Cursor=function() return x,y end
    fire(view.columns[1],"OnDragStart")
    x,y=132,108
    fire(view,"OnUpdate")
    assert(P.Get(ID,"multiDotX")==0 and P.Get(ID,"multiDotY")==0, "drag must not save each frame")
    fire(view.columns[1],"OnDragStop")
    assert(P.Get(ID,"multiDotX")>0 and P.Get(ID,"multiDotY")>0 and not view:GetScript("OnUpdate"))
    assert(P.SetMany(ID, {multiDotX=350, multiDotY=-280}))
    ui.PaintPreview()
    fire(view.columns[1],"OnDragStart")
    x=x+12
    fire(view.columns[1],"OnDragStop")
    assert(P.Get(ID,"multiDotX")>350 and P.Get(ID,"multiDotY")==-280,
        "a clamped miniature must not snap a distant HUD back to the center")
    Page.Cursor=cursor
    do
        local D = CDM.MultiDot
        assert(P.catalog[ID].rules.multiDotLimit.max==20, "Maximum tracked enemies must offer 20")
        assert(P.SetMany(ID, {multiDotLimit=20, multiDotLabels=2, multiDotSpells="71=703,1943,589,34914,335467,1079"}))
        for style=1,3 do
            assert(P.Set(ID,"multiDotStyle",style))
            ui.PaintPreview()
            local p=D.Layout({}, S.Config(ID), 6)
            assert(view.count==20 and not view.plus:IsEnabled() and view.countText:GetText()=="20")
            assert(view.columns[20].title:GetText()=="T" and view.columns[20].cells[6].frame:IsVisible())
            for n=1,20 do
                local x,y=D.Place(p,n)
                local w,h=D.Bounds(p,n)
                local _,_,_,left,top=view.columns[n]:GetPoint(1)
                assert(left==x and top==-y and x+p.width<=w and y+p.height<=h, "enemy outside the tracker")
                if n>1 then
                    local lastW,lastH=D.Bounds(p,n-1)
                    assert(w>=lastW and h>=lastH, "a partial row cannot lose an earlier enemy")
                end
                for j=1,n-1 do
                    local a,b=D.Place(p,j)
                    assert(math.abs(x-a)>=p.width or math.abs(y-b)>=p.height, "overlapping enemies")
                end
            end
            local w,h=D.Bounds(p,20)
            assert(w==view.group:GetWidth() and h==view.group:GetHeight() and w<20*p.width and h<20*p.height,
                "wrap large pulls in both the editor and live layout")
        end
        Click(view.minus)
        assert(not view.columns[20]:IsShown() and view.columns[19]:IsShown() and view.plus:IsEnabled())
        Click(view.plus)
        assert(P.Set(ID,"multiDotLabels",1))
        ui.PaintPreview()
        assert(view.columns[20].title:GetText()=="20")
        assert(P.Get(ID,"multiDotRefreshOnly")==false, "existing profiles keep the complete tracker")
        assert(P.Set(ID,"multiDotRefreshOnly",true))
        for style=1,3 do
            P.Set(ID,"multiDotStyle",style)
            ui.PaintPreview()
            local safe, due, mixed = unpack(view.columns,1,3)
            assert(not view.countText:IsVisible() and not due.bg:IsVisible(), "no permanent counter or empty rail")
            assert(not safe.title:IsVisible() and not safe.cells[1].frame:IsVisible())
            assert(due.title:IsVisible() and due.title:GetText()=="2" and due.cells[1].bg:IsVisible())
            assert(not due.cells[2].frame:IsVisible() and mixed.cells[2].frame:IsVisible() and not mixed.cells[1].frame:IsVisible(),
                "one refreshing spell must not expose another spell on that enemy")
            for j=1,6 do assert(view.columns[j+1].cells[j].frame:IsVisible(), "missing spell in refresh preview") end
            assert(view.columns[20].title:IsVisible() and view.columns[20].title:GetText()=="20")
        end
        Click(view.columns[2])
        assert(not view.columns[2].title:IsVisible() and not view.columns[2].cells[1].frame:IsVisible())
        assert(P.Set(ID,"multiDotLimit",3))
        ui.PaintPreview()
        for j=1,6 do assert(view.columns[2+(j-1)%2].cells[j].frame:IsVisible(), "all six spells fit a three-enemy sample") end
        assert(P.Set(ID,"multiDotLimit",20))
        assert(P.Set(ID,"multiDotRefreshOnly",false))
        ui.PaintPreview()
        assert(view.countText:IsVisible() and view.columns[2].bg:IsVisible() and view.columns[2].cells[2].frame:IsVisible())
        assert(not view.columns[2].cells[1].bg:IsVisible(), "no second background in full mode")
        assert(P.Set(ID,"multiDotLow",true))
        ui.PaintPreview()
        assert(view.countText:GetText()=="3 / 20  +17" and not view.columns[4]:IsShown())
    end
    assert(P.SetMany(ID,before))
    Click(ui.allTab)
    assert(ui.looks.active and not ui.dotPreview:IsShown(), "leave tracker preview on All bars")
end
-- A choice under the pointer shows on every bar and the assisted icon, redraws only them and leaves with the pointer.
if P.supportsDropdownPreview then
    local render, assist, sync = S.CooldownManagerRenderPreview, S.CooldownManagerPreviewAssist, Page.SyncScreenEditor
    local bars, sample, synced = {}, nil, 0
    S.CooldownManagerRenderPreview = function(parent, slot, w, h, context, key, value)
        bars[slot] = key and key .. "=" .. value or "none"
        return render(parent, slot, w, h)
    end
    S.CooldownManagerPreviewAssist = function(_, draft) sample = draft and draft.globalBorderTexture or "none" end
    Page.SyncScreenEditor = function(...) synced = synced + 1 return sync(...) end
    local owner = F.env.CreateFrame("Button", nil, ui.previewBody)
    P.BindDropdownPreview(owner, P.RuleRow(Page.PAGE, ID, rules.globalBorderTexture))
    owner._msuf2DropdownPaint("GLOW")
    assert(bars.ess == "globalBorderTexture=GLOW" and bars.buf == bars.ess and sample == "GLOW", "All bars ignored a hovered choice")
    owner._msuf2DropdownPaint(nil)
    assert(bars.ess == "none" and bars.buf == "none" and sample == "none" and synced == 0, "All bars kept a hovered choice")
    assert(P.Get(ID, "globalBorderTexture") == "SOLID", "a hover must not write")
    S.CooldownManagerRenderPreview, S.CooldownManagerPreviewAssist, Page.SyncScreenEditor = render, assist, sync
end
ui.body:SetSize(1500, 720)
fire(ui.body, "OnSizeChanged", 1500, 720)
if not looks.built then F.MenuWorld.FireScript(looks.frame, "OnShow") end
looks.holder.clip:SetSize(690, 690)
looks:Layout()
Page.RefreshLooks(ui)
assert(ui.live and live and looks.active and not ui.inspector:IsShown())
if ui.layoutButton then
    fire(ui.head, "OnSizeChanged", ui.head:GetWidth(), ui.head:GetHeight())
    assert(select(2, ui.layoutButton:GetPoint(1)) == ui.more, "resize placed Menu layout on top of More")
end
assert(looks.spec.stone, "cooldown cards lack the preview background")
assert(looks:Selected() == "cleanModern" and looks.cards[4].selected, "fresh defaults must mark Clean Modern")
local initialSteps = #M.historyUndo
Click(looks.cards[1])
assert(#M.historyUndo == initialSteps, "marking the identical snapshot wrote settings")
assert(#looks.cards == 6 and looks:Selected() == "current")
local before = {}
for key in pairs(rules) do before[key] = P.Get(ID, key) end
for i = 2, #looks.cards do
    local card, values = looks.cards[i], {}
    P.Suite.SuiteLooks.ApplyToConfig(ID, values, card.card.key)
    local steps = #M.historyUndo
    Click(card)
    assert(card.selected and looks:Selected() == card.card.key, card.card.key)
    local different = false
    for key, old in pairs(before) do
        local value = values[key]
        if value == nil then value = old end
        assert(P.Get(ID, key) == value, key)
        if value ~= old then different = true end
    end
    assert(#M.historyUndo == steps + (different and 1 or 0), "undo steps")
    if different then assert(M.Undo()) end
    for key, old in pairs(before) do assert(P.Get(ID, key) == old, "undo " .. key) end
    looks:Refresh()
end
Click(looks.cards[3])
Click(looks.cards[1])
for key, old in pairs(before) do assert(P.Get(ID, key) == old, "restore " .. key) end
assert(looks.cards[1].selected and #looks.rows[1].items == 6)
do
    local scale, zoom = looks.controls[1], looks.controls[2]
    local function Position(widget)
        local _, _, _, x, y = widget:GetPoint(1)
        return x, y
    end
    local left, top = Position(scale)
    local right, other = Position(zoom)
    local _, grid = Position(looks.cards[1])
    assert(right > left and top == other and top - scale:GetHeight() > grid, "both sliders above the cards")
    looks.holder.clip:SetSize(360, 690)
    looks:Layout()
    local x, y = Position(zoom)
    assert(x == left and y < top and select(2, Position(looks.cards[1])) < y - zoom:GetHeight(), "stack narrow controls")
    looks.holder.clip:SetSize(690, 690)
    looks:Layout()
    local saved, crops, sizes = {}, {}, {}
    for i, card in ipairs(looks.cards) do
        local picture = card.picture
        saved[i] = picture.cells[6].icon.SetTexCoord
        picture.cells[6].icon.SetTexCoord = function(self, l, ...)
            crops[i] = l
            return saved[i](self, l, ...)
        end
        sizes[i] = picture.group:GetScale()
    end
    local function Slide(control, n)
        fire(control.slider, "OnValueChanged", n, true)
        Page.RefreshLooks(ui)
    end
    -- Explicit values including zero and the global value are independent.
    local legacy = { globalZoom = 25, globalScale = 122, assistIconZoom = 11, ess_zoom = 0, uti_zoom = 25 }
    assert(S.SetMany(ID, legacy))
    Page.RefreshLooks(ui)
    Slide(scale, 130)
    assert(P.Get(ID, "ess_zoom") == 0 and P.Get(ID, "uti_zoom") == 25 and P.Get(ID, "globalZoom") == 25)
    assert(zoom.info.count == 3)
    local show, tip = Page.ShowTip
    Page.ShowTip = function(_, _, _, lines) tip = lines end
    fire(zoom.info, "OnEnter")
    Page.ShowTip = show
    assert(tip:find("Essential  0%%") and tip:find("Utility  25%%") and tip:find("Assisted icon  11%%"))
    assert(P.SetMany(ID, { c1_kind = CDM.KIND.AURA_ICON, c1_name = "Buffs 1", c1_zoom = 9, c2_name = "Target DoTs", c2_zoom = 18 }))
    Page.RefreshLooks(ui)
    Page.ShowTip = function(_, _, _, lines) tip = lines end
    fire(zoom.info, "OnEnter")
    Page.ShowTip = show
    assert(zoom.info.count == 5 and tip:find("Buffs 1  9%%") and tip:find("Target DoTs  18%%"))
    assert(P.SetMany(ID, { c1_kind = before.c1_kind, c1_name = before.c1_name, c1_zoom = before.c1_zoom,
        c2_name = before.c2_name, c2_zoom = before.c2_zoom }))
    local steps = #M.historyUndo
    fire(zoom.slider, "OnMouseDown", "LeftButton")
    Slide(zoom, 26)
    Slide(zoom, 28)
    -- Release schedules one commit for the next tick. Deliver the final
    -- value before it, without draining unrelated unit-frame timers.
    local after, commit = M.MenuTimer.After
    M.MenuTimer.After = function(delay, fn) assert(delay == 0 and not commit) commit = fn end
    fire(zoom.slider, "OnMouseUp", "LeftButton")
    M.MenuTimer.After = after
    Slide(zoom, 30)
    assert(commit)()
    for i, card in ipairs(looks.cards) do
        assert(crops[i] == .0625, "lost zero override on card " .. i)
        assert(not card.picture.cells[6].edge:IsShown(), "fake border on card " .. i)
    end
    assert(P.Get(ID, "globalZoom") == 30 and P.Get(ID, "uti_zoom") == 25 and P.Get(ID, "assistIconZoom") == 11)
    assert(#M.historyUndo == steps + 1 and M.Undo(), "global zoom must undo as one setting")
    for key, value in pairs(legacy) do
        if key ~= "globalScale" then assert(P.Get(ID, key) == value, "undo failed for " .. key) end
    end
    assert(P.Get(ID, "globalScale") == 130)
    assert(P.SetMany(ID, { ess_zoom = -1, uti_zoom = -1, assistIconZoom = -1 }))
    Slide(zoom, 0)
    assert(zoom.info.count == 0)
    for i = 1, #looks.cards do assert(crops[i] == .0625, "borderless minimum on card " .. i) end
    assert(P.Set(ID, "ess_zoom", 4))
    Page.RefreshLooks(ui)
    local individual = crops[1]
    assert(P.Get(ID, "globalZoom") == 0 and P.Get(ID, "ess_zoom") == 4 and individual > .0625)
    Slide(zoom, 30)
    for i = 1, #looks.cards do assert(crops[i] == individual, "global drag replaced override on card " .. i) end
    assert(P.SetMany(ID, { ess_zoom = -1, ess_showIconBorder = true }))
    Page.RefreshLooks(ui)
    for i, card in ipairs(looks.cards) do assert(crops[i] == .15 and card.picture.cells[6].edge:IsShown()) end
    assert(P.Set(ID, "ess_showIconBorder", false))
    assert(P.Set(ID, "ext_zoom", 0))
    local row = P.RuleRow(Page.PAGE, ID, rules.globalZoom)
    row.set(27)
    assert(P.Get(ID, "globalZoom") == 27 and P.Get(ID, "ext_zoom") == 0,
        "the shared settings page must use the same zoom write as the gallery")
    assert(P.Set(ID, "ext_zoom", CDM.INHERIT_ZOOM))
    Slide(zoom, 25)
    assert(P.Get(ID, "globalScale") == 130 and P.Get(ID, "globalZoom") == 25)
    assert(P.Get(ID, "ess_zoom") == CDM.INHERIT_ZOOM and P.Get(ID, "ess_size") == before.ess_size)
    for i, card in ipairs(looks.cards) do
        assert(crops[i] == .125 and card.picture.group:GetScale() > sizes[i], "slider repaint " .. card.card.key)
        card.picture.cells[6].icon.SetTexCoord = saved[i]
    end
    Click(looks.cards[2])
    Click(looks.cards[1])
    assert(P.Get(ID, "globalScale") == 130 and P.Get(ID, "globalZoom") == 25, "palette overwrote dimensions")
    Slide(scale, 100)
    Slide(zoom, 8)
end
for _, chip in ipairs(looks.rows[1].items) do
    local slot = chip.item.slot
    local on = Page.IsOn(slot)
    Click(chip)
    ui.PaintPreview()
    assert(Page.IsOn(slot) ~= on and chip.selected ~= on, slot)
    assert(on and (not shown[slot] or released[shown[slot]]) or not on and shown[slot] == ui.overview[slot], slot)
    Click(chip)
end
local suffixes = { "cdText", "stackText", "keybind", "readyGlow", "desat" }
for i, chip in ipairs(looks.rows[2].items) do
    local beforeClick = chip.item.get()
    local hidden = {}
    for _, info in ipairs(CDM.SLOTS) do
        if not Page.Listed(info.key) then
            local key = CDM.KEYS[info.key][suffixes[i]]
            hidden[key] = P.Get(ID, key)
        end
    end
    assert(next(hidden), "expected unused custom slots")
    local steps = #M.historyUndo
    Click(chip)
    local expectedValue = beforeClick ~= true
    assert(chip.item.get() == expectedValue and chip.selected == expectedValue, chip.item.name)
    for _, info in ipairs(CDM.SLOTS) do
        if Page.Listed(info.key) and Page.Relevant(info.key, suffixes[i]) then
            assert(P.Get(ID, CDM.KEYS[info.key][suffixes[i]]) == expectedValue)
        end
    end
    for key, value in pairs(hidden) do assert(P.Get(ID, key) == value, "changed unused " .. key) end
    assert(#M.historyUndo == steps + 1 and M.Undo() and chip.item.get() == beforeClick, chip.item.name)
end
do
    local chip = looks.rows[2].items[3]
    assert(P.SetMany(ID, { ess_keybind = true, uti_keybind = true, def_keybind = true, ext_keybind = true }))
    looks:Refresh()
    assert(chip.item.get() == true and not chip.mixed, "unused slots made keybinds mixed")
    Click(chip)
    assert(chip.item.get() == false and not P.Get(ID, "ess_keybind"), "one click must disable keybinds")
    assert(M.Undo() and M.Undo())
end
local key = CDM.KEYS.ess.cdText
P.Set(ID, key, not P.Get(ID, CDM.KEYS.uti.cdText))
looks:Refresh()
assert(looks.rows[2].items[1].mixed, "mixed cooldown number")
Click(ui.simulate)
assert(playing)
Click(ui.simulate)
assert(not playing)
do
    local open, pick = P.ContextMenu
    P.ContextMenu = function(anchor, build)
        assert(anchor == ui.more and anchor:IsVisible())
        build(nil, { CreateButton = function(_, name, click)
            if name == P.Tr("Specialization") then pick = click end
        end })
    end
    Click(ui.more)
    P.ContextMenu = open
    assert(pick and not ui.picker)
    pick()
    assert(ui.targets:IsShown() and ui.classPicker and ui.characterPicker)
    pick()
    assert(not ui.targets:IsShown())
    local snap = P.PreviewSnap.Enabled()
    Click(ui.snap)
    assert(P.PreviewSnap.Enabled() ~= snap)
    Click(ui.snap)
    assert(P.PreviewSnap.Enabled() == snap)
end
Click(ui.chips.ess)
ui:Layout()
assert(ui.scope == "ess" and ui.grid and not looks.active and mod.adapter.CurrentPart(ui) == "spells", "bar tab")
-- "Show it as": the chips hold the drawn sample in one state; nothing is saved.
do
    local held = "unset"
    S.CooldownManagerPreviewState = function(parent, state)
        assert(parent == ui.stage, "the state reaches only the bar preview")
        held = state
    end
    assert(ui.geometry.columns(480) == 3, "Size, X and Y must share one line")
    local bar = assert(ui.showAs, "Show it as")
    for _, chip in ipairs(bar.chips) do
        local set = chip.SetActive
        function chip:SetActive(on) self.lit = on return set(self, on) end
    end
    local savedValues, steps = {}, #M.historyUndo
    for key in pairs(rules) do savedValues[key] = P.Get(ID, key) end
    ui.PaintPreview()
    assert(bar:IsShown() and held == "ready", "Ready by default")
    local labels = {}
    for i = 1, bar.count do labels[i] = P.HM.GetControlLabel(bar.chips[i]):GetText() end
    assert(table.concat(labels, "|") == "Ready|On cooldown|Spell alert|Out of range|Combat test", table.concat(labels, "|"))
    local canvasWidth, canvasHeight = ui.canvas.GetWidth, ui.canvas.GetHeight
    ui.canvas.GetHeight = function() return 360 end
    for _, width in ipairs({ 380, 260, 640, 320 }) do
        ui.canvas.GetWidth = function() return width end
        if width == 380 then F.MenuWorld.FireScript(bar, "OnShow") end
        ui.PaintPreview()
        local _, _, _, x, y = bar:GetPoint(1)
        local _, _, _, _, dy = ui.stage.sample:GetPoint(1)
        local scale = Page.Scale(F.env.UIParent) / Page.Scale(ui.canvas)
        local bottom = 180 + (dy * ui.stage.sample:GetScale() - ui.stage.fitHeight / 2) * scale
        assert(bottom >= y + bar:GetHeight() and bottom + ui.stage.fitHeight * scale <= 360,
            "the fitted spells overlap the sample toolbar at " .. width)
        for i = 1, bar.count do
            local chip=bar.chips[i]
            local _, _, _, dx, dy = chip:GetPoint(1)
            local right = x + dx + chip:GetWidth()
            assert(right <= width - 8, chip.state .. " leaves the canvas at " .. width)
            assert(right <= width - 8 - ui.simulate:GetWidth() or y + bar:GetHeight() + dy - chip:GetHeight() >= 8 + ui.simulate:GetHeight(),
                chip.state .. " overlaps Animate at " .. width)
        end
    end
    ui.canvas.GetHeight = function() return 200 end
    local sample = ui.stage.sample
    local w, h, scale = sample:GetWidth(), sample:GetHeight(), sample:GetScale()
    sample:SetSize(96, 2110)
    sample:SetScale(.1)
    ui.PaintPreview()
    local dy = select(5, sample:GetPoint(1))
    local actual = sample:GetScale() * ui.stage:GetScale()
    local bottom = 100 + (dy - 1055) * actual
    assert(bottom >= ui.bottomInset and bottom + 2110 * actual <= 200, "runtime scale floor broke Fit")
    sample:SetSize(w, h)
    sample:SetScale(scale)
    ui.canvas.GetWidth, ui.canvas.GetHeight = canvasWidth, canvasHeight
    ui.PaintPreview()
    for _, index in ipairs({ 2, 3, 4, 5, 1 }) do
        local chip = bar.chips[index]
        Click(chip)
        assert(held == chip.state and chip.lit, chip.state)
        for _, other in ipairs(bar.chips) do assert(other == chip or not other.lit, "one lit chip") end
    end
    Click(ui.simulate)
    ui.PaintPreview() -- the refresh P.Refresh asks for
    assert(playing and held == nil, "Animate lets the samples play")
    for _, chip in ipairs(bar.chips) do assert(not chip.lit, "no chip lit while Animate plays") end
    Click(bar.chips[2])
    ui.PaintPreview() -- the refresh P.Refresh asks for
    assert(not playing and held == "cooldown" and bar.chips[2].lit, "a chip stops Animate")
    for key, value in pairs(savedValues) do assert(P.Get(ID, key) == value, "Show it as wrote " .. key) end
    assert(#M.historyUndo == steps, "Show it as made an undo step")
    Click(ui.allTab)
    assert(not bar:IsShown(), "no Show it as on All bars")
    Click(ui.chips.bar)
    ui.PaintPreview()
    assert(bar:IsShown() and bar.count>=2 and type(bar.chips[1].state)=="number","timer percentages or stack thresholds")
    Click(bar.chips[2])
    assert(held==bar.chips[2].state and bar.chips[2].lit,"hold a buff bar sample")
    do
        local k, original = CDM.KEYS.bar, P.Get
        local settings={[k.on]=true,[k.barStacks]=true,[k.barStackMax]=10,[k.barStackColorAt]=2,[k.barStackColorAt2]=4,[k.barStackColorAt3]=6}
        P.Get=function(id,key,...)
            if id==ID and settings[key]~=nil then return settings[key] end
            return original(id,key,...)
        end
        local function Allowed(key) return P.Gates[ID](rules[key]) end
        ui.PaintPreview()
        assert(Allowed(k.barStackColor3) and bar.count==5 and bar.chips[4].state==6,"all three color steps previewed")
        settings[k.barStackColorAt2]=0
        ui.PaintPreview()
        assert(not Allowed(k.barStackColor3) and bar.count==3,"second stop gates the last color and sample")
        settings[k.barStackColorAt2],settings[k.barStackColorAt]=4,0
        ui.PaintPreview()
        assert(not Allowed(k.barStackColor2) and not Allowed(k.barStackColorAt3) and not Allowed(k.barStackColor3)
            and bar.count==3 and bar.chips[2].state==5,"first stop gates later colors and resets samples")
        P.Get=original
    end
    Click(ui.chips.buf)
    ui.PaintPreview()
    Click(bar.chips[2])
    assert(held=="active" and bar.count==2,"buff icon duration example")
    Click(ui.chips.ess)
    assert(bar:IsShown(), "Show it as back on the bar tab")
    local keys, get = CDM.KEYS.ess, P.Get
    local config = { [keys.anchor]=CDM.ANCHOR.FREE+2, [keys.emptyX]=60, [keys.emptyY]=20, [keys.followCursor]=false,
        [keys.cooldownDuration]=false, [keys.digitsOnly]=false, [keys.blackCooldown]=false }
    P.Get = function(id, key, ...)
        if id==ID and config[key]~=nil then return config[key] end
        return get(id,key,...)
    end
    ui.PaintPreview()
    assert(bar.count==6 and bar.chips[6].state=="empty","show the empty parent example only with an attached offset")
    local function Position()
        local _,_,_,x,y=ui.stage.sample:GetPoint(1)
        return x,y
    end
    local x,y=Position()
    Click(bar.chips[6])
    local movedX,movedY=Position()
    assert(math.abs(movedX-x-60)<.01 and math.abs(movedY-y-20)<.01,"empty parent applies exactly one offset")
    assert(held=="ready" and ui.emptyExample and bar.chips[6].lit,"offset can be seen with Ready")
    assert(rules[keys.blackNoCharges].enableKey==keys.blackCooldown,"explain the black icon prerequisite")
    config[keys.blackCooldown]=true
    assert(P.Gates[ID](rules[keys.blackNoCharges]))
    ui.PaintPreview()
    assert(held=="cooldown" and bar.chips[2].lit and bar.chips[6].lit,"switch to the affected state when black is enabled")
    Click(bar.chips[1])
    ui.PaintPreview()
    assert(held=="ready","respect the next manual choice")
    Click(ui.simulate)
    ui.PaintPreview()
    Click(bar.chips[6])
    assert(playing and held==nil and not ui.emptyExample,"compare the anchor while animating")
    Click(bar.chips[1])
    ui.PaintPreview()
    config[keys.digitsOnly],config[keys.followCursor]=true,true
    ui.PaintPreview()
    assert(held=="cooldown" and bar.count==4 and bar.chips[4].state=="combat","omit range tint and empty anchor for cursor numbers")
    local zoom = ui.stage:GetScale()
    local x0,y0=Position()
    sample.cursorPadX,sample.cursorPadY=410,-486
    ui.PaintPreview()
    local x1,y1=Position()
    assert(x1>x0 and y1<y0 and ui.stage:GetScale()<zoom,"cursor and bar fit together at 500 units")
    sample.cursorPadX,sample.cursorPadY=nil,nil
    for _,suffix in ipairs({"hoverShow","tooltips","range","blackCooldown","blackNoCharges","keybind","itemQuality"}) do
        local enabled,why,key,off=P.Gates[ID](rules[keys[suffix]])
        local cursor=suffix=="hoverShow" or suffix=="tooltips"
        assert(not enabled and why and key==(cursor and keys.followCursor or keys.digitsOnly) and off,"explain unavailable "..suffix)
    end
    P.Get=get
    Click(bar.chips[1])
    ui.PaintPreview()
end
-- A changed setting puts the canvas into the situation that shows it (CooldownManagerSamples.lua).
do
    local bar, keys, old, held = ui.showAs, CDM.KEYS.ess, {}, nil
    S.CooldownManagerPreviewState = function(_, state) held = state end
    local function Set(key, value)
        old[key] = P.Get(ID, key)
        assert(P.Set(ID, key, value))
        ui.PaintPreview()
    end
    local function Last() return bar.chips[bar.count] end
    local plain = bar.count
    Set(keys.hideOutOfStock, true)
    assert(held == "stock" and bar.count == plain + 1 and Last().lit, "a situation without a chip gets one")
    assert(P.HM.GetControlLabel(Last()):GetText() == P.Tr("Item count") .. " 0", "and says which one")
    Click(bar.chips[1])
    assert(held == "ready" and bar.count == plain + 1, "a hand-picked chip wins, the extra one stays to compare")
    Set(keys.strata, P.Get(ID, keys.strata) % #rules[keys.strata].choices + 1)
    assert(held == "ready" and ui.hint:GetText():find(P.Tr(rules[keys.strata].label), 1, true), "no picture: the value in words")
    Set(keys.blackCooldown, true)
    Set(keys.blackNoCharges, true)
    assert(held == "recharge" and ui.sampleSetting == "blackNoCharges", "compare with a charge ready")
    Click(ui.chips.uti)
    ui.PaintPreview()
    assert(not ui.sampleSetting, "changing bars must clear the charge comparison")
    assert(held == "ready" and bar.count == plain and not ui.sampleNote, "another bar starts with its own samples")
    Click(ui.allTab)
    Set("animateNewIcons", not P.Get(ID, "animateNewIcons"))
    assert(held == "new" and not bar:IsShown(), "All bars holds every bar in the changed setting's situation")
    Click(ui.chips.ess)
    for key, value in pairs(old) do assert(P.Set(ID, key, value)) end
    Page.MatchSample(ui)
    Click(bar.chips[1])
    ui.PaintPreview()
end
assert(ui.elementPanel.title:GetText() == Page.ShortName("ess") and Page.ShortName("ess") == P.Tr("Essential"))
assert(Page.BarName("ess") == P.Tr("Essential cooldowns"))
assert(ui.elementPanel.find.hint:GetText() == P.Tr("Find in %s"):format(Page.ShortName("ess")))
local function CheckSwitch(slot, home, suffix)
    local key, panel = CDM.KEYS[slot][suffix], ui.elementPanel
    local old = P.Get(ID, key)
    for _, row in ipairs(panel.rows) do
        if row.def.home.key == home then
            local field, state = panel.model.Presence(ui, row.def)
            assert(field == key and state == old, key)
            assert(panel.model.SetPresence(ui, row.def, not old) and P.Get(ID, key) ~= old, key)
            assert(panel.model.SetPresence(ui, row.def, old) and P.Get(ID, key) == old, key)
            return
        end
    end
    error("missing " .. home)
end
CheckSwitch("ess", "charges", "charges")
CheckSwitch("ess", "number", "cdText")
CheckSwitch("ess", "keybind", "keybind")
-- A list switch locks its whole home while off: only switches that every setting of the home
-- waits for are list switches (Spell alert glow does not hold Glow when ready, and so on).
for _, row in ipairs(ui.elementPanel.rows) do
    local home = row.def.home.key
    if home == "cooldown" or home == "glow" or home == "range" or home == "next" or home == "buffs" then
        assert(ui.elementPanel.model.Presence(ui, row.def) == nil, home .. " has a switch that locks independent settings")
    end
end
do
    local part = registry.Part("charges")
    for _, group in ipairs(registry.GroupsFor(part, "ess")) do
        for _, spec in ipairs(mod.rows.Plan(part, group, "ess", mod.rows.SuiteFont())) do
            assert(spec.keys[1] ~= CDM.KEYS.ess.charges, "Show charges must not keep a checkbox inside Charges")
        end
    end
end
-- The section reset of Rows and size keeps the bar's name, type and on/off (as Reset <bar> does).
do
    local on = CDM.KEYS.ess.on
    local old = P.Get(ID, on)
    local cfg = P.S.Config(ID)
    cfg[on] = not old
    for _, key in ipairs(mod.inspector.ChangedKeys(registry.Part("rows"), "ess")) do
        assert(key ~= on, "the Rows and size reset turns the bar on or off")
    end
    cfg[on] = old
end
-- Resetting the attachment converts the position in the same step (Page.ResetAnchor).
do
    local anchor = CDM.KEYS.ess.anchor
    local old, converted = P.Get(ID, anchor), nil
    local convert = S.CooldownManagerConvertAnchor
    S.CooldownManagerConvertAnchor = function(slot, value) converted = slot .. ":" .. value return {} end
    assert(P.Set(ID, anchor, rules[anchor].default + 2))
    local steps = #M.historyUndo
    mod.rows.Reset({ anchor })
    assert(converted == "ess:" .. rules[anchor].default and P.Get(ID, anchor) == rules[anchor].default
        and #M.historyUndo == steps + 1, "an attachment reset left the position as offsets from the old anchor")
    S.CooldownManagerConvertAnchor = convert
    P.Set(ID, anchor, old)
end
-- Resetting grow or vertical without x/y converts the position in the same step so a free bar stays put.
do
    local keys = CDM.KEYS.ess
    local oldGrow, oldVert, oldX, oldY = P.Get(ID, keys.grow), P.Get(ID, keys.vertical), P.Get(ID, keys.x), P.Get(ID, keys.y)
    local growConvert, vertConvert = S.CooldownManagerConvertGrow, S.CooldownManagerConvertVertical
    local calls = {}
    S.CooldownManagerConvertGrow = function(slot, grow, vert)
        calls[#calls + 1] = { fn = "grow", slot = slot, grow = grow, vert = vert }
        return { [keys.grow] = grow, [keys.x] = 12, [keys.y] = 100 }
    end
    S.CooldownManagerConvertVertical = function(slot, vert)
        calls[#calls + 1] = { fn = "vert", slot = slot, vert = vert }
        return { [keys.vertical] = vert, [keys.x] = 12, [keys.y] = 100 }
    end
    -- Single grow reset.
    assert(P.SetMany(ID, { [keys.grow] = 2, [keys.x] = 12, [keys.y] = 60 }))
    local steps = #M.historyUndo
    mod.rows.Reset({ keys.grow })
    assert(#calls == 1 and calls[1].fn == "grow" and calls[1].grow == rules[keys.grow].default and calls[1].vert == nil
        and P.Get(ID, keys.grow) == rules[keys.grow].default and P.Get(ID, keys.y) == 100
        and #M.historyUndo == steps + 1, "resetting grow did not convert position in one undo step")
    -- Single vertical reset (default false must not be dropped).
    calls = {}
    assert(P.SetMany(ID, { [keys.vertical] = true, [keys.x] = -20, [keys.y] = 80 }))
    steps = #M.historyUndo
    mod.rows.Reset({ keys.vertical })
    assert(#calls == 1 and calls[1].fn == "vert" and calls[1].vert == false
        and P.Get(ID, keys.vertical) == false and P.Get(ID, keys.x) == 12 and P.Get(ID, keys.y) == 100
        and #M.historyUndo == steps + 1, "resetting vertical did not convert position in one undo step")
    -- Combined grow + vertical reset uses a single conversion with both targets.
    calls = {}
    assert(P.SetMany(ID, { [keys.grow] = 2, [keys.vertical] = true, [keys.x] = -20, [keys.y] = 60 }))
    mod.rows.Reset({ keys.grow, keys.vertical })
    assert(#calls == 1 and calls[1].fn == "grow" and calls[1].grow == rules[keys.grow].default and calls[1].vert == false
        and P.Get(ID, keys.y) == 100, "combined direction reset did not convert grow and vertical together")
    -- Resetting grow together with explicit x/y keeps coordinate defaults without conversion.
    calls = {}
    assert(P.SetMany(ID, { [keys.grow] = 2, [keys.x] = 50, [keys.y] = 60 }))
    mod.rows.Reset({ keys.grow, keys.x, keys.y })
    assert(#calls == 0 and P.Get(ID, keys.x) == rules[keys.x].default and P.Get(ID, keys.y) == rules[keys.y].default,
        "resetting explicit coordinates ran a direction conversion")
    S.CooldownManagerConvertGrow, S.CooldownManagerConvertVertical = growConvert, vertConvert
    -- The fill direction of timer bars turns the bar too: setting and resetting it keep a free bar in place.
    local fillConvert, oldFill, fills = S.CooldownManagerConvertFill, P.Get(ID, keys.fillAxis), {}
    S.CooldownManagerConvertFill = function(slot, axis)
        fills[#fills + 1] = slot .. ":" .. axis
        return { [keys.fillAxis] = axis, [keys.x] = 39, [keys.y] = -261 }
    end
    assert(P.Set(ID, keys.fillAxis, 3))
    mod.rows.Reset({ keys.fillAxis })
    assert(fills[1] == "ess:" .. rules[keys.fillAxis].default and P.Get(ID, keys.x) == 39 and P.Get(ID, keys.y) == -261,
        "resetting the fill direction moved the bar")
    S.CooldownManagerConvertFill = fillConvert
    P.SetMany(ID, { [keys.grow] = oldGrow, [keys.vertical] = oldVert, [keys.x] = oldX, [keys.y] = oldY, [keys.fillAxis] = oldFill })
end
-- "Reset this bar" keeps name, type and place: it converts x/y for the direction the bar really lies in, in one undo
-- step, for the bar of the menu (not the selected one).
do
    local names = { "CooldownManagerConvertGrow", "CooldownManagerConvertVertical", "CooldownManagerConvertFill" }
    local own, calls = {}, nil
    for _, name in ipairs(names) do
        own[name] = S[name]
        S[name] = function(slot, value, ...)
            local vertical, axis = ...
            calls[#calls + 1] = table.concat({ name:sub(23), slot, tostring(value), tostring(vertical), axis }, " ")
            return { [CDM.KEYS[slot].x] = 12, [CDM.KEYS[slot].y] = 100 }
        end
    end
    local UP, DOWN, FREE = 2, 1, CDM.ANCHOR.FREE
    local function ResetBar(slot, change, call)
        local k, saved = CDM.KEYS[slot], {}
        change.anchor, change.x, change.y = change.anchor or FREE, 5, 30
        local values = {}
        for _, key in pairs(k) do saved[key] = P.Get(ID, key) end
        for suffix, value in pairs(change) do values[k[suffix]] = value end
        assert(P.SetMany(ID, values))
        calls = {}
        assert(Page.ResetBar(slot))
        local moved = call and "12/100" or "5/30"
        assert((calls[1] or "") == (call or "") and #calls == (call and 1 or 0),
            ("Reset this bar (%s) asked for %s, not %s"):format(slot, tostring(calls[1]), tostring(call)))
        assert(P.Get(ID, k.x) .. "/" .. P.Get(ID, k.y) == moved, slot .. ": Reset this bar left x/y at the old edge")
        Page.RunUndo()
        assert(P.Get(ID, k.x) == 5 and P.Get(ID, k.y) == 30, slot .. ": Undo of Reset this bar lost the place")
        assert(P.SetMany(ID, saved))
    end
    assert(Page.selected ~= "c1" and rules[CDM.KEYS.c1.anchor].default == FREE and rules[CDM.KEYS.c1.grow].default == DOWN)
    ResetBar("c1", { grow = UP }, "Grow c1 1 nil")
    ResetBar("c1", { vertical = true }, "Vertical c1 false nil")
    ResetBar("c1", { grow = UP, vertical = true }, "Grow c1 1 false")
    ResetBar("c1", { perRow = 4 }, nil)
    -- Timer bars lie along their fill direction; their stored Vertical does not count.
    ResetBar("c1", { kind = CDM.KIND.AURA_BAR, fillAxis = 3, vertical = true }, "Fill c1 1 nil")
    ResetBar("c1", { kind = CDM.KIND.AURA_BAR, fillAxis = 3, grow = UP }, "Grow c1 1 nil 1")
    ResetBar("c1", { cooldownDuration = true, vertical = true }, nil)
    for _, name in ipairs(names) do S[name] = own[name] end
end
-- An attached bar's x and y are an offset: they reset flush and count as changed from there. A free bar keeps its place.
do
    local keys = CDM.KEYS.ess
    local saved = { [keys.anchor] = P.Get(ID, keys.anchor), [keys.x] = P.Get(ID, keys.x), [keys.y] = P.Get(ID, keys.y) }
    local field = assert(ui.geometry.fields[keys.y], "no Y field").source
    local attached = assert(next(CDM.FRAME_ANCHORS))
    local function Place(anchor, y) assert(P.SetMany(ID, { [keys.anchor] = anchor, [keys.x] = 5, [keys.y] = y })) end
    Place(attached, rules[keys.y].default)
    assert(field.changed() and mod.rows.Changed(keys.y), "the free Y default hid an edited offset")
    Place(attached, 30)
    assert(field.changed() and mod.rows.Changed(keys.y), "an offset is not marked")
    field.reset()
    assert(P.Get(ID, keys.y) == 0 and P.Get(ID, keys.x) == 5, "Y of an attached bar reset to " .. P.Get(ID, keys.y))
    assert(not field.changed() and not mod.rows.Changed(keys.y), "a flush attached bar is marked as changed")
    Place(attached, 30)
    mod.rows.Reset({ keys.x, keys.y })
    assert(P.Get(ID, keys.x) == 0 and P.Get(ID, keys.y) == 0, "the part's reset moved an attached bar away")
    Place(CDM.ANCHOR.FREE, 30)
    field.reset()
    assert(P.Get(ID, keys.y) == rules[keys.y].default, "a free bar lost its default place")
    saved.essOnViewer = P.Get(ID, "essOnViewer")
    assert(P.SetMany(ID, { essOnViewer = true, [keys.x] = 9, [keys.y] = 30 }))
    ui.resetFields:Click()
    assert(P.Get(ID, keys.x) == 0 and P.Get(ID, keys.y) == 0 and P.Get(ID, "essOnViewer"),
        "Reset under the preview lost the viewer offset")
    P.SetMany(ID, saved)
end
-- Rows and size resets the anchor and both coordinates in one dropdown action.
do
    local convert, confirm, dropdown = S.CooldownManagerConvertAnchor, P.Confirm, P.W.OpenDropdown
    P.Confirm = function(key, _, accept)
        assert(key == "suite.cdm.resetHome")
        accept()
    end
    local function ResetRows(slot, on, anchor, converter, expectedY, extra)
        local k, pick = CDM.KEYS[slot]
        local values = { [k.on] = on, [k.anchor] = anchor, [k.x] = 5, [k.y] = 30 }
        for suffix, value in pairs(extra or {}) do values[k[suffix]] = value end
        assert(P.SetMany(ID, values))
        assert(mod.nav.Reveal(extra and k.anchor or k.perRow, { kind = slot, quiet = true }))
        S.CooldownManagerConvertAnchor = converter
        P.W.OpenDropdown = function(_, items, _, choose)
            for _, item in ipairs(items) do if item.value == "sectionReset" then pick = choose end end
            return true
        end
        assert(Page.OpenBarMenu(ui.resetFields, slot) and pick)
        P.W.OpenDropdown = dropdown
        local steps = #M.historyUndo
        pick("sectionReset")
        for suffix in pairs(extra or {}) do
            assert(P.Get(ID, k[suffix]) == rules[k[suffix]].default, "reset skipped " .. suffix)
        end
        assert(P.Get(ID, k.on) == on and P.Get(ID, k.anchor) == rules[k.anchor].default
            and P.Get(ID, k.x) == 0 and P.Get(ID, k.y) == expectedY,
            slot .. " Rows and size reset used the old anchor, Y = " .. P.Get(ID, k.y))
        assert(#M.historyUndo == steps + 1 and M.Undo() and P.Get(ID, k.anchor) == anchor
            and P.Get(ID, k.x) == 5 and P.Get(ID, k.y) == 30, "Rows and size did not undo as one step")
        for suffix, value in pairs(extra or {}) do assert(P.Get(ID, k[suffix]) == value, suffix) end
        assert(M.Undo()) -- restore the fixture
    end
    local player = rules[CDM.KEYS.def.anchor].default
    assert(CDM.FRAME_ANCHORS[player] == "player")
    local defaultY = rules[CDM.KEYS.ess.y].default
    ResetRows("def", true, CDM.ANCHOR.FREE, nil, 0)
    ResetRows("ess", false, player, function(_, anchor) return { ess_anchor = anchor, essOnViewer = false } end, defaultY)
    ResetRows("ess", true, player, nil, defaultY)
    ResetRows("ess", true, player, nil, defaultY, {
        cooldownDuration = true, size = 64, perRow = 4, height = 60, vertical = true,
        align = 2, centerFirst = true, laterPerRow = 3, laterSize = 24,
    })
    for _, cursor in ipairs({ false, true }) do
        ResetRows("uti", true, cursor and rules[CDM.KEYS.uti.anchor].default or CDM.ANCHOR.FREE, nil, rules[CDM.KEYS.uti.y].default,
            { followCursor = cursor, emptyX = 50, emptyY = -30 })
    end
    -- "Reset Bar" of a timer bar turns the fill direction back: the free bar keeps its place, as with the column's Reset.
    do
        local k, fill, pick = CDM.KEYS.c1, S.CooldownManagerConvertFill, nil
        local saved = {}
        for _, key in pairs(k) do saved[key] = P.Get(ID, key) end
        assert(P.SetMany(ID, { [k.on] = true, [k.kind] = CDM.KIND.AURA_BAR, [k.fillAxis] = 3, [k.anchor] = CDM.ANCHOR.FREE,
            [k.x] = 5, [k.y] = 30 }))
        assert(mod.nav.Reveal(k.fillAxis, { kind = "c1", quiet = true }))
        S.CooldownManagerConvertFill = function(slot, axis)
            return { [CDM.KEYS[slot].fillAxis] = axis, [CDM.KEYS[slot].x] = 39, [CDM.KEYS[slot].y] = -261 }
        end
        P.W.OpenDropdown = function(_, items, _, choose)
            for _, item in ipairs(items) do if item.value == "sectionReset" then pick = choose end end
            return true
        end
        assert(Page.OpenBarMenu(ui.resetFields, "c1") and pick)
        P.W.OpenDropdown = dropdown
        local steps = #M.historyUndo
        pick("sectionReset")
        assert(P.Get(ID, k.fillAxis) == rules[k.fillAxis].default and P.Get(ID, k.x) == 39 and P.Get(ID, k.y) == -261,
            "Reset Bar left x/y at the old edge: " .. P.Get(ID, k.x) .. "/" .. P.Get(ID, k.y))
        assert(#M.historyUndo == steps + 1 and M.Undo() and P.Get(ID, k.x) == 5 and P.Get(ID, k.fillAxis) == 3)
        S.CooldownManagerConvertFill = fill
        assert(P.SetMany(ID, saved))
    end
    S.CooldownManagerConvertAnchor, P.Confirm = convert, confirm
end
-- The attachment picker locks when a bar is off. Its reset and the bar reset still work.
do
    local k, free = CDM.KEYS.ess, CDM.ANCHOR.FREE
    local player = rules[CDM.KEYS.def.anchor].default
    local convert, confirm = S.CooldownManagerConvertAnchor, P.Confirm
    P.Confirm = function(key, _, accept)
        assert(key == "suite.cdm.resetBar")
        accept()
    end
    local function Check(action, on, anchor, converter, x, y, viewer, wasOnViewer)
        assert(P.SetMany(ID, { [k.on] = on, [k.anchor] = anchor, [k.x] = 5, [k.y] = 30, [k.size] = 51, essOnViewer = wasOnViewer == true }))
        assert(mod.nav.Reveal(k.anchor, { kind = "ess", quiet = true }))
        mod.inspector.RefreshCurrent(ui)
        local picker = assert(grids[k.anchor])
        assert(picker.widget:IsVisible() and picker.widget:IsEnabled() == on)
        S.CooldownManagerConvertAnchor = converter
        local steps = #M.historyUndo
        if action == "bar" then
            assert(ui.resetBar:IsVisible() and ui.resetBar:IsEnabled())
            ui.resetBar:Click()
        elseif action == "row" then
            local reset = picker.widget._msufSuiteEditorRow.reset
            assert(reset:IsVisible() and reset:IsEnabled())
            reset:Click()
        else
            assert(on)
            picker.field.set(free)
        end
        assert(P.Get(ID, k.anchor) == free and P.Get(ID, k.on) == on and P.Get(ID, "essOnViewer") == viewer
            and P.Get(ID, k.x) == x and P.Get(ID, k.y) == y, action .. " freed at " .. P.Get(ID, k.x) .. "/" .. P.Get(ID, k.y))
        assert(#M.historyUndo == steps + 1 and M.Undo() and P.Get(ID, k.anchor) == anchor
            and P.Get(ID, k.x) == 5 and P.Get(ID, k.y) == 30 and P.Get(ID, k.size) == 51 and P.Get(ID, "essOnViewer") == (wasOnViewer == true))
        assert(M.Undo()) -- restore the fixture
    end
    local function Hidden(_, anchor) return { ess_anchor = anchor, essOnViewer = false } end
    local y = rules[k.y].default
    Check("bar", false, player, Hidden, 0, y, false)
    Check("row", false, player, Hidden, 0, y, false)
    Check("pick", true, player, Hidden, 0, y, false)
    Check("bar", false, player, nil, 0, y, false)
    Check("bar", false, player, nil, 0, y, false, true)
    Check("bar", false, free, nil, 5, 30, false)
    Check("bar", true, player, function() return { ess_anchor = free, ess_x = 37, ess_y = 141, essOnViewer = false } end, 37, 141, false)
    Check("row", false, player, function() return { ess_anchor = free, ess_x = 0, ess_y = 0, essOnViewer = true } end, 0, 0, true)
    S.CooldownManagerConvertAnchor, P.Confirm = convert, confirm
end
-- A refresh while Spells is hidden still sizes the scrolled list.
do
    entries[#entries + 1] = { key = "s134", texture = 124, family = CDM.FAMILY.COOLDOWN, name = "Frostbolt" }
    ui.grid.valid = false
    local height = ui.grid:Refresh()
    assert(ui.grid.host:GetParent():GetHeight() == height, "the spell list scroll child kept its old height")
    entries[#entries] = nil
    ui.grid.valid = false
    ui.grid:Refresh()
end
local tile = assert(ui.grid:Tile("s133"))
assert(tile.title:GetText() == "Fireball" and ui.grid.plus:IsShown())
-- One synchronous binding uses one specialization, even with multiple live bars.
do
    local getSpec, overrides, bar = Page.Spec, Page.SpellOverrides, S.CooldownManagerEditorBar
    local holder, calls, spec = ui.stage.sample, 0, 71
    local data = { e = {}, s = { [71] = { s133 = { glowStyle = 2 } } } }
    Page.Spec = function() calls = calls + 1 return spec, "Arms" end
    Page.SpellOverrides = function() return data end
    holder.items, holder.keys, holder.count = { holder }, { "s133" }, 1
    local anchors = { ess = F.env.CreateFrame("Frame"), uti = F.env.CreateFrame("Frame") }
    S.CooldownManagerEditorBar = function(slot, out)
        local anchor = anchors[slot]
        if not anchor then return false end
        anchor:SetSize(36, 36)
        out.items[1], out.keys[1], out.anchor, out.count = anchor, "s133", anchor, 1
        return true
    end
    local function Check(hit)
        assert(hit.key == "s133" and hit.mark:IsShown() == (spec == 71))
    end
    for _, id in ipairs({ 71, 72, 71 }) do
        spec, calls = id, 0
        Page.PaintBar(ui)
        Check(ui.hits[1])
        local dock = calls
        calls = 0
        Page.RefreshScreenEditor(true)
        local hud, seen = calls, 0
        Page.ScreenPickTargets({}, function(_, surface)
            seen = seen + 1
            Check(surface.hits[1])
        end)
        assert(seen == 2)
        calls, ui.grid.valid = 0, false
        ui.grid:Refresh()
        assert(tile.mark:IsShown() == (spec == 71))
        Check(ui.hits[1])
        local list = calls
        calls = 0
        ui.grid:Refresh()
        assert(dock == 1 and hud == 1 and list == 1 and calls == 1,
            ("spec reads dock %d HUD %d list %d stable %d"):format(dock, hud, list, calls))
    end
    Page.RefreshScreenEditor(false)
    Page.Spec, Page.SpellOverrides, S.CooldownManagerEditorBar = getSpec, overrides, bar
    holder.items, holder.keys, holder.count = nil, nil, nil
    Page.PaintBar(ui)
    ui.grid.valid = false
    ui.grid:Refresh()
end
-- Reuse the same row for every hidden reason and for a visible spell again.
do
    local entry, grid = entries[1], ui.grid
    local normal, width = tile.detail:GetText(), tile.detail:GetWidth()
    local function Refresh(hidden, reason)
        entry.hidden, entry.hiddenBy, grid.valid = hidden, reason, false
        grid:Refresh()
        assert(grid:Tile("s133") == tile)
    end
    for reason, text in pairs({
        empty = "Hidden · Not in bags", cap = "Hidden · Icon limit reached",
        ready = "Hidden · Ready", totem = "Hidden · Empty totem slot", other = "Hidden",
    }) do
        Refresh(true, reason)
        assert(tile.detail:GetText() == P.Tr(text), "missing short hidden status for " .. reason)
        assert(tile.ruleMark:IsShown() and tile.ruleMark:GetWidth() == 14 and tile.ruleMark:GetHeight() == 14)
        local _, _, _, eyeX = tile.ruleMark:GetPoint(1)
        local _, _, _, textX = tile.detail:GetPoint(1)
        assert(textX >= eyeX + 17 and tile.detail:GetWidth() + textX == width + eyeX, "eye overlaps the status or checkbox")
    end
    Refresh(nil, nil)
    assert(not tile.ruleMark:IsShown() and tile.detail:GetText() == normal and tile.detail:GetWidth() == width,
        "visible row retained its hidden marker, label or indent")
    assert(tile:GetHeight() >= 40 and grid.height == tile:GetHeight() + 6 + grid.plus:GetHeight(), "list row height and scroll range disagree")
end
Click(tile)
assert(Page.popover and Page.popover:IsShown() and Page.popover.key == "s133")
Click(Page.popover.tabs.glow)
assert(Page.popover.pages.glow:IsShown() and not Page.popover.pages.display:IsShown())
-- Exercise real Menu2 rows on both hosts. Supply the client's named-frame
-- registration and visibility scripts missing from this widget fixture.
do
    local env, choice = F.env, Page.popover.rows.glowStyle.choice
    local hostRoot = arg[3] or root .. "/../MidnightSimpleUnitFrames-7.0"
    local menuWorld = assert(loadfile(hostRoot .. "/tools/tests/menu_core_world.lua"))()
    local create, value = env.CreateFrame
    env.CreateFrame = function(kind, name, ...)
        local frame = create(kind, name, ...)
        if name == "MSUF2NativeDropdownList" or name == "MSUF2NativeDropdownScroll" then env[name] = frame end
        return frame
    end
    S.CooldownManagerPreviewGlow = function(parent, slot, key, style)
        assert(parent == ui.stage and (not style or slot == "ess" and key == "s133"))
        value = style
    end
    Click(choice)
    env.CreateFrame = create
    menuWorld.FireVisibilityScripts(env.MSUF2NativeDropdownList)
    local rows = { env.MSUF2NativeDropdownScroll:GetScrollChild():GetChildren() }
    local pixel
    for _, row in ipairs(rows) do
        if row._msuf2Owner == choice and row._msuf2Value == 5 then pixel = row end
    end
    assert(pixel, "Pixel is missing from the spell dropdown")
    for i = 1, 2 do
        if i == 2 then Click(choice) end
        menuWorld.FireScript(pixel, "OnEnter")
        assert(value == 5, "the native dropdown did not preview Pixel")
        if i == 1 then
            menuWorld.FireScript(pixel, "OnLeave")
            assert(value == nil, "leaving a row kept the glow")
        end
        M.Widgets.CloseDropdown({ immediate = true })
        assert(value == nil, "closing the list without a row leave kept the glow")
    end
    S.CooldownManagerPreviewGlow = nil
end
Page.ClosePopups()
for _, link in ipairs({ ui.grid.glow, ui.grid.sound, ui.grid.move }) do
    Click(link)
    assert(Page.popover:IsShown() and Page.popover.anchor == link and Page.popover.key == "s133")
    Page.ClosePopups()
end
Click(ui.grid.plus)
assert(Page.picker and Page.picker:IsShown())
Page.ClosePopups()
Click(ui.zoomBar.actions.zoomIn)
assert(ui.zoom.current > 1)
Click(ui.zoomBar.actions.zoomFit)
assert(ui.zoom.current == 1)
assert(mod.nav.SelectPart("rows") and mod.nav.Reveal(CDM.KEYS.ess.anchor))
do
    local keys = CDM.KEYS.ess
    assert(mod.nav.SelectPart("cooldown") and mod.nav.Reveal(keys.readyPulse))
    local editor = assert(ui.readyEditor, "ready editor not attached")
    assert(editor.slot == "ess" and editor.mode == 0 and not editor.tabs, "off builds no detail controls")
    local compact = editor.row.height
    local running, move, cursor, timer = Page.Running, P.MoveOnScreen, Page.Cursor, F.env.C_Timer.NewTimer
    local x, y, call, sample, delayed = P.Get(ID, "pulseX"), P.Get(ID, "pulseY")
    local active, on = P.Get(ID, "enabled"), P.Get(ID, keys.on)
    if not (active and on) then P.SetMany(ID, { enabled = true, [keys.on] = true }) end
    Page.Running = function() return true end
    P.MoveOnScreen = function(id, key, popup) call = id == ID and key == "readyPulse" and popup end
    S.CooldownManagerPreviewReady = function(host, slot, data) sample = data end
    F.env.C_Timer.NewTimer = function(_, fn)
        delayed = fn
        return { Cancel = function() delayed = nil end }
    end
    local holder = ui.readyHolder
    holder.items, holder.fakes, holder.names, holder.textures = { holder }, {}, { "Test" }, { 101 }
    Click(editor.buttons[3])
    assert(editor.screen and editor.tabs:IsShown() and editor.position:IsShown())
    assert(editor.row.height > compact and P.Get(ID, keys.bling) and P.Get(ID, keys.readyPulse))
    local tools = assert(ui.readyTools)
    assert(sample and sample.still and sample.texture == 101)
    do
        local choice, options = nil, {}
        for _, widget in ipairs(editor.row.widgets) do
            if widget:GetParent() == editor.motion then choice = widget end
        end
        local saved = P.Get(ID, "pulseMotion")
        fire(assert(choice), "OnClick", "LeftButton")
        assert(sample.still and not tools.timer, "opening Animation must not play the automatic focus")
        for _, item in ipairs({ F.env.MSUF2NativeDropdownScroll:GetScrollChild():GetChildren() }) do
            if item._msuf2Owner == choice then options[item._msuf2Value] = item end
        end
        for _, value in ipairs({ saved, 2, 3 }) do
            fire(assert(options[value]), "OnEnter")
            assert(sample and not sample.still and sample.motion == value and tools.timer, "hover must play animation " .. value)
            assert(P.Get(ID, "pulseMotion") == saved and choice.value == saved, "hover committed a setting")
            fire(options[value], "OnLeave")
            assert(sample.still and not sample.motion and not tools.timer, "leave must restore the movable icon")
        end
        fire(options[3], "OnEnter")
        delayed()
        assert(sample.still and not sample.motion and not tools.timer, "resting on one option must not loop the animation")
        fire(options[3], "OnLeave")
        fire(options[2], "OnEnter")
        fire(options[3], "OnEnter")
        assert(sample.motion == 3 and tools.timer, "switching rows must replace the sample")
        M.Widgets.CloseDropdown({ immediate = true })
        assert(sample.still and not sample.motion and not tools.timer, "closing without leave kept a trial")
        fire(choice, "OnClick", "LeftButton")
        fire(options[2], "OnEnter")
        fire(options[2], "OnClick", "LeftButton")
        assert(P.Get(ID, "pulseMotion") == 2 and not tools.timer, "click must commit the animation and end the trial")
        P.Set(ID, "pulseMotion", saved)
    end
    Click(editor.move)
    assert(call, "strict edit mode link")
    tools:SetSize(400, 440)
    editor:Preview()
    local host, dx = tools.host, 0
    Page.Cursor = function() return dx, 0 end
    fire(host, "OnDragStart")
    dx = host.unit * 32
    fire(host, "OnUpdate")
    assert(P.Get(ID, "pulseX") == x and host.x == x + 32, "drag must not write")
    fire(host, "OnDragStop")
    assert(P.Get(ID, "pulseX") == x + 32 and not host:GetScript("OnUpdate"))
    Click(tools.charges)
    assert(sample.count == 1 and not sample.still)
    delayed()
    assert(sample.count == 2 and not sample.still)
    F.env.C_Timer.NewTimer = timer
    Click(editor.bar)
    assert(editor.style:IsShown() and not editor.position:IsShown())
    do
        local choice, options = nil, {}
        for _, widget in ipairs(editor.row.widgets) do
            if widget:GetParent() == editor.style then choice = widget end
        end
        local saved = P.Get(ID, keys.flashStyle)
        fire(assert(choice), "OnClick", "LeftButton")
        assert(not sample and not tools.timer, "opening Flash style must be quiet")
        for _, item in ipairs({ F.env.MSUF2NativeDropdownScroll:GetScrollChild():GetChildren() }) do
            if item._msuf2Owner == choice then options[item._msuf2Value] = item end
        end
        for style = 1, 4 do
            fire(assert(options[style]), "OnEnter")
            assert(sample and sample.target == holder and sample.flashStyle == style and not sample.motion,
                "hover must flash the preview icon with style " .. style)
            assert(P.Get(ID, keys.flashStyle) == saved and choice.value == saved and not tools.timer,
                "flash hover must neither commit a setting nor start a pulse timer")
            fire(options[style], "OnLeave")
            assert(not sample, "leaving a flash row must clear the sample")
        end
        fire(options[2], "OnEnter")
        fire(options[4], "OnEnter")
        assert(sample.flashStyle == 4, "moving between flash styles must replace the sample")
        M.Widgets.CloseDropdown({ immediate = true })
        assert(not sample and not tools.flashStyle, "closing without leave kept a flash")
        Click(editor.buttons[1])
        fire(choice, "OnClick", "LeftButton")
        fire(options[3], "OnEnter")
        assert(sample and sample.flashStyle == 3, "Flash alone must also preview")
        fire(options[3], "OnClick", "LeftButton")
        assert(P.Get(ID, keys.flashStyle) == 3 and not sample, "only the click commits the flash style")
        P.Set(ID, keys.flashStyle, saved)
        mod.allSettings.Refresh(ui)
    end
    do
        local panel = mod.allSettings.Current(ui)
        local header = assert(panel.groups["When ready"]).header
        local dots = assert(header.colorDots, "When ready needs its own colors shortcut")
        assert(not panel.rowByKey[keys.flashColor] and not editor.color, "flash color must not occupy a second row")
        assert(dots:IsVisible() and dots.greyed, "the native Blizzard flash has a fixed color")
        for style = 2, 4 do
            P.Set(ID, keys.flashStyle, style)
            mod.allSettings.Refresh(ui)
            assert(not dots.greyed, "a custom flash style needs the color shortcut")
        end
        assert(mod.nav.Reveal(keys.flashColor), "search must reach the flash color shortcut")
        local open, targets = P.W.OpenContextColors
        P.W.OpenContextColors = function(_, _, list) targets = list end
        Click(dots)
        P.W.OpenContextColors = open
        assert(targets and #targets == 1 and targets[1].settingKey == "msufsuite." .. ID .. "." .. keys.flashColor
            and targets[1].isEnabled() and targets[1].set, "When ready must open only this bar's flash color")
        local saved, other = P.Get(ID, keys.flashColor), P.Get(ID, CDM.KEYS.uti.flashColor)
        targets[1].set(1, 0, 0)
        mod.allSettings.Refresh(ui)
        assert(P.Get(ID, keys.flashColor) ~= saved and P.Get(ID, CDM.KEYS.uti.flashColor) == other)
        assert(header.colorReset:IsShown(), "a changed flash color needs the standard color reset")
        Click(header.colorReset)
        assert(P.Get(ID, keys.flashColor) == saved and P.Get(ID, keys.flashStyle) == 4, "reset only the color")
        Click(editor.buttons[2])
        assert(dots.greyed, "pulse alone does not use a flash color")
        P.Set(ID, keys.flashStyle, 1)
    end
    Click(editor.buttons[0])
    assert(editor.row.height == compact and not P.Get(ID, keys.bling) and not P.Get(ID, keys.readyPulse))
    assert(not tools:IsShown() and not delayed and not sample and not tools.timer)
    Page.Running, P.MoveOnScreen, Page.Cursor, F.env.C_Timer.NewTimer = running, move, cursor, timer
    S.CooldownManagerPreviewReady = nil
    P.SetMany(ID, { pulseX = x, pulseY = y, enabled = active, [keys.on] = on })
end
assert(mod.nav.SelectPart("spells"))
Click(ui.allTab)
assert(looks.active and ui.scope == "all")
looks.spec.wide.click()
assert(not looks.active and ui.scope == "all" and ui.inspectedKey == "general", "shared settings")
assert(Page.OpenHome("iconZoom", "all") and ui.inspectedKey == "iconZoom", "shared icon zoom home")
assert(Page.OpenHome("general", "all"))
print("Cooldown cards, chips, preview, tabs and shared settings passed")

local function VisibleHomes(slot)
    local panel = ui.elementPanel
    assert(not panel.globalRow and #panel.rows == #data.homes, "flat homes")
    local found = {}
    for _, row in ipairs(panel.rows) do
        local def = row.def
        local part = registry.Part(def.home.key)
        local listed = panel.model.Applies(ui, def)
        assert(listed == mod.adapter.Listed(part, slot), slot .. " lists " .. def.home.key)
        if listed then
            assert(not found[def.home.key])
            found[def.home.key] = true
            local key = panel.model.Presence(ui, def)
            if key and rules[key].suffix then assert(Page.Relevant(slot, rules[key].suffix), key) end
        end
    end
    assert(found[slot == "all" and "general" or "spells"])
end
VisibleHomes("all")
local function Layouts()
    if not (P.HM.EditorShell and P.HM.EditorShell.DynamicLayoutButton) then return end
    local view = M.GetPersistentMenuStateTable("editorView")
    local orders = { right = "lip", center = "lpi", first = "ilp", settingsPreviewParts = "ipl",
        previewPartsSettings = "pli", previewSettingsParts = "pil" }
    if looks.active then orders = { right = "lip", center = "lpi" } end
    local original = M.Widgets.OpenDropdown
    local selectOrder
    M.Widgets.OpenDropdown = function(owner, choices, current, picked)
        assert(owner == ui.layoutButton and #choices == (looks.active and 2 or 6))
        selectOrder = picked
    end
    for order, expectedOrder in pairs(orders) do
        Click(ui.layoutButton)
        selectOrder(order)
        if ui.orderMotion then M.Widgets.PlayLayoutMotion(ui.orderMotion, true) end
        assert(view.order == order or order == "right" and view.order == nil)
        local c = ui.columns
        local x = { l = c.listX, i = c.inspectorX, p = c.previewX }
        local a, b, last = expectedOrder:match("(.)(.)(.)")
        assert(c.order == order and x[a] < x[b] and x[b] < x[last], order)
        if looks.active then
            local _, _, _, cardX = looks.frame:GetPoint(1)
            assert((cardX > 0) == (order == "center"), "looks layout " .. order)
        end
    end
    M.Widgets.OpenDropdown = original
    ui.body:SetSize(610, 700)
    ui:Layout()
    -- Like every Suite page on the shared shell (EditorShell noStack): narrow keeps three columns.
    assert(not ui.columns.stacked, "the narrow page stacked its preview")
    ui.body:SetSize(1500, 720)
    view.order = "right"
    ui:Layout()
    print("Six orders and narrow layout passed")
end
Click(ui.allTab)
Layouts()
for _, slot in ipairs({ "ess", "uti", "def", "ext", "buf", "bar" }) do
    Click(ui.chips[slot])
    VisibleHomes(slot)
    assert(ui.scope == slot and ui.grid.mSlot == slot and shown[slot] == ui.stage, slot)
    if slot == "buf" or slot == "bar" then
        assert(ui.grid.picked == "a1459" and ui.grid.glow.value:GetText() == P.Tr("Blizzard alert"),
            slot .. " must show the default glow without a bar style key")
        local tile, effective = assert(ui.grid:Tile("a1459")), Page.EffectiveSpells
        -- Feed two decoded profiles without requiring a native profile writer in the menu fixture.
        local options = { a1459 = { glowStyle = 5 } }
        Page.EffectiveSpells = function() return options end
        ui.grid:Pick(tile)
        assert(ui.grid.glow.value:GetText() == P.Tr("Pixel"), slot .. " must use the spell override")
        options.a1459.glowStyle = 0
        ui.grid:Pick(tile)
        assert(ui.grid.glow.value:GetText() == P.Tr("Blizzard alert"), slot .. " must handle explicit defaults")
        Page.EffectiveSpells = effective
    end
    for _, home in ipairs(data.homes) do
        local part = registry.Part(home.key)
        if mod.adapter.Listed(part, slot) then
            assert(mod.nav.SelectPart(home.key) and mod.inspector.Part(ui).key == home.key, slot .. " " .. home.key)
        end
    end
end
Layouts()
for _, home in ipairs(data.homes) do
    if home.shared then
        assert(Page.OpenHome(home.key, "all"))
        assert(ui.scope == "all" and mod.inspector.Part(ui).key == home.key, home.key)
    end
end
assert(Page.AddBar(1))
assert(Page.selected == "c1" and ui.scope == "c1" and Page.IsOn("c1"))
do
    assert(ui.renameBar and ui.deleteBar, "missing visible custom bar actions")
    assert(ui.renameBar:IsShown() and ui.deleteBar:IsShown())
    Click(ui.chips.ess)
    assert(not ui.renameBar:IsShown() and not ui.deleteBar:IsShown())
    Click(ui.chips.c1)
    assert(ui.renameBar:IsShown() and ui.deleteBar:IsShown())
    local getWidth = ui.head.GetWidth
    ui.head.GetWidth = function() return 610 end
    Page.PaintTabs(ui, true)
    assert(ui.choose:IsShown() and ui.renameBar:IsShown() and ui.deleteBar:IsShown())
    assert(ui.multiDotTab:IsVisible(),"compact bar picker must leave Multi-DoT visible")
    assert(ui.foldBarActions and not ui.copy:IsShown() and not ui.resetBar:IsShown())
    assert(select(2, ui.renameBar:GetPoint(1)) == ui.deleteBar)
    ui.head.GetWidth = function() return 1500 end
    Page.PaintTabs(ui)
    assert(ui.copy:IsShown() and ui.resetBar:IsShown() and ui.copyAnchor == ui.renameBar)
    ui.head.GetWidth = getWidth
    Page.PaintTabs(ui)
    local input = assert(ui.nameInputs.c1)
    local focused, setFocus = false, input.SetFocus
    input.SetFocus = function(self) focused = true return setFocus(self) end
    Click(ui.renameBar)
    input.SetFocus = setFocus
    assert(focused and mod.inspector.Part(ui).key == "rows", "rename must focus the selected bar name")
    local initial = P.Get(ID, CDM.KEYS.c1.name)
    input:SetText("Raid CDs")
    fire(input, "OnEnterPressed")
    assert(Page.BarName("c1") == "Raid CDs", "rename did not commit")
    assert(P.Set(ID, CDM.KEYS.c1.name, initial))
end
assert(Page.FocusName(), "name field")
assert(Page.ShortName("c1") == P.Tr("Custom %d"):format(1))
assert(mod.nav.Reveal(CDM.KEYS.c1.size))
assert(ui.geometry:BoxFor(CDM.KEYS.c1.size))
-- The preview's Size field comes and goes with the bar's timer display.
do
    local key, size = CDM.KEYS.ess.cooldownDuration, CDM.KEYS.ess.size
    local saved = P.Get(ID, key)
    assert(mod.nav.Reveal(size) and ui.scope == "ess")
    for _, timer in ipairs({ true, false, true }) do
        P.Set(ID, key, timer)
        ui.PaintPreview()
        assert((ui.geometry:BoxFor(size) == nil) == timer, "Size field with timer bars " .. tostring(timer))
        assert(ui.geometry:BoxFor(CDM.KEYS.ess.x), "the position fields left with the timer bars")
    end
    P.Set(ID, key, saved)
end
assert(mod.nav.Reveal(CDM.KEYS.buf.showMissing) and ui.scope == "buf")
assert(mod.nav.Reveal(CDM.KEYS.bar.barTime) and ui.scope == "bar")
assert(mod.nav.Reveal(CDM.KEYS.c1.name) and ui.scope == "c1")
-- A write that changes which settings the bar uses lays the shown home out once; every other write leaves it alone.
do
    local relaid, layout = 0, mod.allSettings.Layout
    mod.allSettings.Layout = function(...) relaid = relaid + 1 return layout(...) end
    local function Rows()
        local keys = {}
        for _, group in ipairs(mod.allSettings.Current(ui).order) do
            for _, row in ipairs(group.shown) do keys[#keys + 1] = row.keys[1] end
        end
        return " " .. table.concat(keys, " ") .. " "
    end
    local function Follow(slot, suffix, value, layouts, shown, hidden)
        local k, before = CDM.KEYS[slot], relaid
        assert(P.Set(ID, k[suffix], value))
        Page.FollowBarShape(ui)
        local rows, name = Rows(), slot .. " " .. suffix .. " = " .. tostring(value)
        for key in shown:gmatch("%S+") do assert(rows:find(" " .. k[key] .. " ", 1, true), name .. ": no row for " .. key) end
        for key in hidden:gmatch("%S+") do assert(not rows:find(" " .. k[key] .. " ", 1, true), name .. ": a row for " .. key) end
        assert(relaid == before + layouts, ("%s laid the home out %d times, not %d"):format(name, relaid - before, layouts))
    end
    local ICONS, KIND = "perRow laterPerRow height laterSize", CDM.KIND
    Page.FollowBarShape(ui)
    Follow("c1", "kind", KIND.AURA_ICON, 1, "perRow height", "laterPerRow maxIcons cooldownDuration")
    Follow("c1", "kind", KIND.AURA_BAR, 1, "spacing", "perRow maxIcons cooldownDuration")
    Follow("c1", "kind", KIND.COOLDOWN, 1, ICONS .. " maxIcons cooldownDuration", "")
    Follow("c1", "perRow", P.Get(ID, CDM.KEYS.c1.perRow) + 1, 0, ICONS, "")
    VisibleHomes("c1")
    local ess, def = CDM.KEYS.ess, CDM.KEYS.def
    local timer, anchor = P.Get(ID, ess.cooldownDuration), P.Get(ID, def.anchor)
    assert(P.Set(ID, ess.cooldownDuration, true) and mod.nav.Reveal(ess.cooldownDuration))
    Page.FollowBarShape(ui)
    Follow("ess", "cooldownDuration", false, 1, ICONS, "")
    Follow("ess", "cooldownDuration", true, 1, "cooldownDuration", ICONS)
    assert(P.Set(ID, ess.cooldownDuration, timer))
    assert(CDM.FRAME_ANCHORS[anchor] and mod.nav.Reveal(def.anchor))
    Page.FollowBarShape(ui)
    Follow("def", "anchor", CDM.ANCHOR.FREE + CDM.SLOT_INDEX.ess, 1, "emptyX emptyY", "")
    Follow("def", "followCursor", true, 1, "", "emptyX emptyY")
    assert(P.SetMany(ID, { [def.anchor] = anchor, [def.followCursor] = false }))
    mod.allSettings.Layout = layout
    assert(mod.nav.Reveal(CDM.KEYS.c1.name))
end
do
    local k = CDM.KEYS.c1
    local saved = P.Get(ID, k.readyPulse)
    for _, kind in ipairs({ CDM.KIND.AURA_ICON, CDM.KIND.COOLDOWN, CDM.KIND.AURA_BAR, CDM.KIND.COOLDOWN }) do
        assert(mod.nav.Reveal(k.kind))
        assert(P.SetMany(ID, { [k.kind] = kind, [k.readyPulse] = true }))
        assert(mod.nav.Reveal(k.readyPulse))
        local editor, count = assert(ui.readyEditor), 0
        assert(editor.slot == "c1" and editor.labels:IsShown())
        for _, widget in ipairs(editor.row.widgets) do
            if widget:GetParent() == editor.labels and widget:IsShown() then count = count + 1 end
        end
        local aura = kind ~= CDM.KIND.COOLDOWN
        assert(count == (aura and 1 or 2), "stale charge toggle for kind " .. kind)
        local toggle = assert(editor.pulseCount)
        local proxy = assert(toggle._msuf2LabelHit)
        for _, part in ipairs({ toggle, assert(toggle._msuf2Label), proxy }) do
            assert(part:IsVisible() == not aura, "stale charge control for kind " .. kind)
        end
        local before = P.Get(ID, "pulseCount")
        if proxy:IsVisible() then
            Click(proxy)
            assert(P.Get(ID, "pulseCount") ~= before)
            Click(proxy)
        end
        assert(P.Get(ID, "pulseCount") == before)
        editor:Refresh()
        assert(proxy:IsVisible() == not aura)
        assert((editor.gain and editor.gain:IsShown() or false) == aura and editor.trigger:IsShown() == not aura)
    end
    local editor, ess = ui.readyEditor, CDM.KEYS.ess
    local restore = { [k.on] = P.Get(ID, k.on), [k.readyPulse] = saved, [ess.on] = P.Get(ID, ess.on),
        [ess.readyPulse] = P.Get(ID, ess.readyPulse) }
    for _, active in ipairs({ false, true, false }) do
        P.SetMany(ID, { [k.on] = false, [ess.on] = true, [ess.readyPulse] = active })
        editor:Refresh()
        assert(not editor.buttons[2]:IsEnabled() and editor.labels:IsVisible())
        for _, key in ipairs({ "pulseName", "pulseCount", "pulseCombat", "pulseSize", "pulseHold", "pulseMotion" }) do
            local control = grids[key].widget
            assert(control:IsVisible() and P.RuleEnabled(ID, rules[key]) == active, key)
            assert(control:IsEnabled() == active, "shared pulse gate " .. key)
            if control._msuf2LabelHit then
                local value = P.Get(ID, key)
                Click(control._msuf2LabelHit)
                assert((P.Get(ID, key) ~= value) == active, key)
                if active then Click(control._msuf2LabelHit) end
            end
        end
    end
    P.Set(ID, k.on, true)
    editor:Refresh()
    assert(editor.pulseCount:IsEnabled())
    P.SetMany(ID, restore)
end
-- A kind trial swaps renderer pools. A full paint during the trial must not strand the hit on cancel.
if P.supportsDropdownPreview then
    local k, render, sync = CDM.KEYS.c1, S.CooldownManagerRenderPreview, Page.SyncScreenEditor
    local saved, synced = P.Get(ID, k.kind), 0
    local owner = F.env.CreateFrame("Button", nil, ui.previewBody)
    P.BindDropdownPreview(owner, P.RuleRow(Page.PAGE, ID, rules[k.kind]))
    Page.SyncScreenEditor = function() synced = synced + 1 end
    local icon, row = F.env.CreateFrame("Frame", nil, ui.stage), F.env.CreateFrame("Frame", nil, ui.stage)
    icon:SetSize(36, 36)
    row:SetSize(200, 18)
    local holder = ui.stage.sample
    local getScale, reads = holder.GetScale, 0
    function holder:GetScale()
        reads = reads + 1
        return getScale(self)
    end
    local compact
    S.CooldownManagerRenderPreview = function(parent, slot, w, h, context, key, pick)
        local frame = render(parent, slot, w, h)
        if parent == ui.stage and slot == "c1" then
            local kind = key == k.kind and pick or P.Get(ID, k.kind)
            local item = kind == CDM.KIND.AURA_BAR and row or icon
            frame.kind, frame.count, frame.compacted = kind, 1, compact
            frame.items, frame.keys = { item }, { "a1459" }
            frame:SetSize(item:GetSize())
            frame:SetScale(item == row and .8 or 1)
            reads = 0
        end
        return frame
    end
    local function Check(item)
        assert(ui.hits[1].region == item and ui.hitCount == 1, "type preview retained the hidden renderer")
        assert(reads == 1, "holder scale reads per paint: " .. reads)
        local size = item:GetHeight() * ui.stage:GetScale() * getScale(holder)
        assert(ui.plus:IsShown() and ui.plus.size == math.max(16, math.min(28, math.floor(size + .5))))
    end
    for _, kind in ipairs({ CDM.KIND.AURA_ICON, CDM.KIND.AURA_BAR }) do
        assert(P.Set(ID, k.kind, kind) and mod.nav.Reveal(k.kind))
        local timer = kind == CDM.KIND.AURA_BAR
        local current, other = timer and row or icon, timer and icon or row
        local trial = timer and CDM.KIND.AURA_ICON or CDM.KIND.AURA_BAR
        Page.PaintBar(ui)
        Check(current)
        synced = 0
        owner._msuf2DropdownPaint(trial)
        Check(other)
        Page.PaintBar(ui)
        owner._msuf2DropdownPaint(nil)
        Check(current)
        compact = true
        owner._msuf2DropdownPaint(trial)
        assert(ui.hitCount == 0 and not ui.plus:IsShown())
        compact = nil
        owner._msuf2DropdownPaint(nil)
        Check(current)
        assert(synced == 0 and P.Get(ID, k.kind) == kind)
    end
    S.CooldownManagerRenderPreview, Page.SyncScreenEditor = render, sync
    local frame = ui.readyHolder
    holder.GetScale = getScale
    holder:SetScale(1)
    frame.kind, frame.count, frame.items, frame.keys = nil, nil, nil, nil
    frame:SetSize(200, 48)
    P.Set(ID, k.kind, saved)
end
-- Refresh just the inspector, as when returning to the Direction controls.
-- A full page repaint must not be needed to change either dropdown caption.
do
    local function CheckGrowth(slot, columns)
        local d = assert(grids[CDM.KEYS[slot].grow])
        local a, b = d.field.values[1], d.field.values[2]
        local title = P.HM.GetControlTitle(d.widget):GetText()
        assert(a.value == 1 and a.text == (columns and "Right" or "Down"), slot .. " first direction: " .. a.text)
        assert(b.value == 2 and b.text == (columns and "Left" or "Up"), slot .. " second direction: " .. b.text)
        assert(title == P.Tr(columns and "New columns" or "New rows"), slot .. " growth title: " .. title)
        local chosen = d.field.get() == 1 and a or b
        assert(P.HM.GetControlLabel(d.widget):GetText() == P.Tr(chosen.text), slot .. " stale direction")
    end
    for _, slot in ipairs({ "ess", "ext", "buf", "c1" }) do
        local k = CDM.KEYS[slot]
        local saved = { [k.on] = P.Get(ID, k.on), [k.vertical] = P.Get(ID, k.vertical), [k.grow] = P.Get(ID, k.grow) }
        if slot == "c1" then P.Set(ID, k.kind, CDM.KIND.AURA_ICON) end
        P.SetMany(ID, { [k.on] = true, [k.vertical] = false, [k.grow] = 2 })
        assert(mod.nav.Reveal(k.grow, { kind = slot, quiet = true }))
        CheckGrowth(slot, false)
        local toggle = assert(grids[k.vertical]).field
        for _, vertical in ipairs({ true, false }) do
            toggle.set(vertical)
            mod.inspector.RefreshCurrent(ui)
            assert(toggle.get() == vertical and P.Get(ID, k.grow) == 2, slot .. " changed saved growth")
            CheckGrowth(slot, vertical)
        end
        P.SetMany(ID, saved)
    end
    for _, slot in ipairs({ "bar", "ext" }) do
        local k = CDM.KEYS[slot]
        local saved = { [k.fillAxis] = P.Get(ID, k.fillAxis) }
        if k.cooldownDuration then
            saved[k.cooldownDuration] = P.Get(ID, k.cooldownDuration)
            P.Set(ID, k.cooldownDuration, true)
        end
        local convert, calls = S.CooldownManagerConvertFill, 0
        S.CooldownManagerConvertFill = function(selected, axis)
            assert(selected == slot)
            calls = calls + 1
            return { [k.fillAxis] = axis }
        end
        for _, axis in ipairs({ 3, 4, 1, 2 }) do
            assert(mod.nav.Reveal(k.fillAxis, { kind = slot, quiet = true }))
            assert(grids[k.fillAxis], "fill picker bypassed the converting control").field.set(axis)
            assert(P.Get(ID, k.fillAxis) == axis)
            assert(mod.nav.Reveal(k.grow, { kind = slot, quiet = true }))
            mod.inspector.RefreshCurrent(ui)
            CheckGrowth(slot, axis > 2)
        end
        assert(calls == 4, "fill picker bypassed the direction converter")
        S.CooldownManagerConvertFill = convert
        P.SetMany(ID, saved)
    end
    assert(mod.nav.Reveal(CDM.KEYS.c1.name))
end
do
    local confirm, accept = P.Confirm
    P.Confirm = function(key, prompt, yes)
        assert(key == "suite.cdm.deleteBar" and prompt:find(Page.BarName("c1"), 1, true))
        accept = yes
    end
    Click(ui.deleteBar)
    P.Confirm = confirm
    assert(accept and Page.IsOn("c1"), "deletion must wait for confirmation")
    accept()
    assert(Page.undo and not ui.renameBar:IsShown() and not ui.deleteBar:IsShown())
end
assert(not Page.IsOn("c1") and ui.scope ~= "c1")
-- List actions > Paste Blizzard layout asks for the text, then imports once into the specialization and profile it was opened for.
do
    local W, S, Database = P.W, P.S, P.Suite.Database
    local old = { W.OpenDropdown, P.AskText, P.Confirm, S.CooldownManagerReadBlizzardString, Page.ImportBlizzardWithUndo, S.Print,
        Page.Spec, Database.GetActiveProfileName }
    local bars, imported, notices, answer, accept = {}, 0, 0, nil, nil
    W.OpenDropdown = function(_, choices, _, picked)
        for _, item in ipairs(choices) do
            if item.value == "paste" then assert(not item.disabled) picked("paste") end
        end
    end
    P.AskText = function(key, _, callback) assert(key == "suite.cdm.pasteBlizzard") answer = callback end
    P.Confirm = function(_, _, callback) accept = callback end
    S.CooldownManagerReadBlizzardString = function(text) assert(text == "1|export") return bars, nil, 3 end
    Page.ImportBlizzardWithUndo = function(pasted) assert(pasted == bars) imported = imported + 1 end
    S.Print = function() notices = notices + 1 end
    local function Paste()
        Page.OpenListActions(ui.copy)
        answer("1|export")
    end
    Paste()
    accept()
    assert(imported == 1 and notices == 0, "the pasted Blizzard layout was not imported")
    Paste()
    Page.Spec = function() return -1 end
    accept()
    Page.Spec = old[7]
    Paste()
    Database.GetActiveProfileName = function() return "another profile" end
    accept()
    assert(imported == 1 and notices == 2, "a paste reached another specialization or profile")
    W.OpenDropdown, P.AskText, P.Confirm, S.CooldownManagerReadBlizzardString, Page.ImportBlizzardWithUndo, S.Print,
        Page.Spec, Database.GetActiveProfileName = unpack(old, 1, 8)
end
-- Exercise real navigation through all sections of each built-in catalog
-- shape. The other cooldown slots use the same family. spellsData belongs to
-- the popover above and deliberately has no independent string control.
local function CheckReveals(slot)
    local hits = 0
    for _, home in ipairs(data.homes) do
        if mod.adapter.Listed(registry.Part(home.key), slot) then
            for _, name in ipairs(home.sections) do
                local keys = data.rules[home.key][name:gsub("^%+", "")]
                for template in keys:gmatch("%S+") do
                    local suffix = template:match("^%*_(.+)")
                    if (not suffix or Page.Relevant(slot, suffix)) and template ~= "spellsData" then
                        local key = suffix and CDM.KEYS[slot][suffix] or template
                        assert(mod.nav.Reveal(key, { kind = slot, quiet = true }) and ui.scope == slot, slot .. " " .. key)
                        hits = hits + 1
                    end
                end
            end
        end
    end
    return hits
end
-- Favorites saved with the previous section still open the exact bar and field.
do
    local moved = { alpha = "visibility", hideReady = "visibility", cooldownFixed = "visibility",
        itemQuality = "icons", itemCountRest = "icons", cooldownDuration = "rows" }
    for _, slot in ipairs({ "ess", "uti", "def", "ext", "c1" }) do
        for suffix, destination in pairs(moved) do
            local key = assert(CDM.KEYS[slot][suffix])
            local old = suffix == "alpha" and "icons" or "cooldown"
            local page, focus = mod.searchHost.ResolveTarget(Page.PAGE, {
                settingKey = "msufsuite.cooldownManager." .. key, sectionId = Page.PAGE .. "_" .. old .. "_look" })
            assert(page == Page.PAGE and focus.sectionId == Page.PAGE .. "_" .. destination .. "_look", key)
            assert(mod.searchHost.ResolveSection(focus.sectionId) and ui.scope == slot and ui.inspectedKey == destination, key)
        end
    end
    for _, slot in ipairs({ "ess", "uti", "c1", "buf", "bar" }) do
        for suffix, term in pairs({ grow = "New columns", vis = "When shown", alpha = "Layer and opacity",
            hiddenAlpha = "Opacity while hidden (%)", fadeTime = "Fade time (seconds)" }) do
            local found
            for _, item in ipairs(mod.search.Query(term, slot).settings) do
                if item.key == CDM.KEYS[slot][suffix] then found = true end
            end
            assert(found, slot .. " missing old search caption " .. term)
        end
    end
    local cfg = S.Config(ID)
    for _, slot in ipairs({ "ess", "uti", "buf", "bar" }) do
        local keys = CDM.KEYS[slot]
        local key = keys.hiddenAlpha
        local saved = { [key] = cfg[key], [keys.on] = cfg[keys.on], [keys.hideVehicle] = cfg[keys.hideVehicle], enabled = cfg.enabled }
        P.SetMany(ID, { enabled = true, [keys.on] = true, [keys.hideVehicle] = true, [key] = 35 })
        assert(mod.nav.Reveal(key, { kind = slot, quiet = true }))
        local mode, target = assert(grids[key]), assert(grids[key .. ".target"])
        assert(mode.field.settingKey == "msufsuite.cooldownManager." .. key and not target.field.settingKey)
        assert(mode.field.controlId ~= target.field.controlId and mode.field.identityKey ~= target.field.identityKey)
        local row = assert(mode.widget._msufSuiteEditorRow)
        local tall = row.height
        assert(mode.field.get() == 2 and target.parent:IsShown() and P.Get(ID, key) == 35, key)
        mode.field.set(1)
        mod.rows.Refresh(row)
        assert(P.Get(ID, key) == 0 and not target.parent:IsShown() and row.height < tall, key)
        mode.field.set(2)
        mod.rows.Refresh(row)
        assert(P.Get(ID, key) == 35 and target.parent:IsShown() and row.height == tall, key)
        target.field.set(55)
        assert(P.Get(ID, key) == 55)
        P.SetMany(ID, saved)
    end
    P.W.SettingsRows = settingsRows
end
local hits = 0
for _, slot in ipairs({ "ess", "buf", "bar", "all" }) do hits = hits + CheckReveals(slot) end
-- Maximum icons belongs to cooldown bars. Buffs still expose row wrapping.
assert(Page.Relevant("ess", "maxIcons") and not Page.Relevant("buf", "maxIcons") and Page.Relevant("buf", "perRow"))
assert(hits >= 254)
print("Exact setting reveals", hits)
-- A dropdown sample moves the shared buff badge with the icon, without changing the HUD.
if P.supportsDropdownPreview then
    local k, render = CDM.KEYS.bar, S.CooldownManagerRenderPreview
    P.SetMany(ID, { [k.barIcon] = true, [k.barIconSide] = CDM.BAR_ICON_SIDE.LEFT, [k.fillAxis] = 1 })
    auras[1].guestTexture = 7766
    assert(mod.nav.Reveal(k.barIconSide, { kind = "bar", quiet = true }))
    ui.grid.valid = false
    ui.grid:Refresh()
    ui.canvas:SetSize(520, 132)
    local draws, choice, value = 0
    S.CooldownManagerRenderPreview = function(parent, slot, w, h, context, key, pick)
        local frame = render(parent, slot, w, h)
        if parent == ui.stage and slot == "bar" then
            draws, choice, value = draws + 1, key, pick
            local axis = key == k.fillAxis and pick or P.Get(ID, k.fillAxis)
            local width, height = axis > 2 and 24 or 400, axis > 2 and 400 or 24
            frame:SetSize(width, height)
            frame:SetScale(math.max(.1, math.min(1, w / width, h / height)))
            frame.kind, frame.count = CDM.KIND.AURA_BAR, 1
            frame.items, frame.keys = { frame }, { auras[1].key }
        end
        return frame
    end
    Page.PaintBar(ui)
    local hit = assert(ui.hits[1])
    -- SetAllPoints follows the scaled row, but the hit belongs to the canvas.
    local reads = 0
    function hit:GetSize()
        reads = reads + 1
        local scale = self.region:GetScale() * ui.stage:GetScale()
        return self.region:GetWidth() * scale, self.region:GetHeight() * scale
    end
    Page.PaintBar(ui)
    local badge = assert(hit.placeBadge)
    local hud = F.env.CreateFrame("Frame")
    hud:SetSize(220, 24)
    hud.liveTile, hud.markOn, hud.ruleOn = auras[1], false, false
    local screen = { slot = "bar", kind = CDM.KIND.AURA_BAR, hits = { hud }, hitCount = 1 }
    local lookups, tile = 0, ui.grid.Tile
    ui.grid.Tile = function(...)
        lookups = lookups + 1
        return tile(...)
    end
    local function Sample(key, pick, point)
        local before, measurements, prior = draws, reads, lookups
        grids[key].widget._msuf2DropdownPaint(pick)
        assert(lookups == prior, "geometry preview reread spell tiles")
        assert(reads == measurements + 1, "expected one shared badge measurement")
        assert(draws == before + 1 and choice == (pick and key) and value == pick, "expected one dock sample")
        assert(hit.placeBadge == badge and badge.point == point, "shared badge missed " .. point)
        local side = 24 * hit.region:GetScale() * ui.stage:GetScale()
        local from, target, to, x, y = badge.edge:GetPoint()
        local offset = point == "BOTTOMRIGHT" and 0 or side
        assert(from == "BOTTOMRIGHT" and target == hit and to == point)
        assert(math.abs(x - offset) < .001 and math.abs(y + (point == "TOPLEFT" and side or 0)) < .001,
            ("shared badge at %.2f,%.2f for %.2f icon (%s)"):format(x, y, side, point))
        local size = math.min(side, math.max(10, math.floor(side * .45)))
        assert(badge.edge:GetWidth() == size and badge.edge:GetHeight() == size, "stale shared badge size")
    end
    Sample(k.barIconSide, CDM.BAR_ICON_SIDE.RIGHT, "BOTTOMRIGHT")
    Page.PaintPreviewMarks(screen)
    assert(hud.placeBadge.point == "BOTTOMLEFT" and P.Get(ID, k.barIconSide) == CDM.BAR_ICON_SIDE.LEFT)
    Page.PaintBar(ui)
    assert(badge.point == "BOTTOMRIGHT", "repaint dropped the sampled side")
    Sample(k.barIconSide, nil, "BOTTOMLEFT")
    assert(mod.nav.Reveal(k.fillAxis, { kind = "bar", quiet = true }))
    for _, action in ipairs({ "zoomFit", "zoomOne" }) do
        Click(ui.zoomBar.actions[action])
        local scale = ui.stage:GetScale()
        Sample(k.fillAxis, 3, "TOPLEFT")
        if action == "zoomOne" then assert(ui.stage:GetScale() ~= scale, "expected a zoom correction") end
        Page.PaintPreviewMarks(screen)
        assert(hud.placeBadge.point == "BOTTOMLEFT" and P.Get(ID, k.fillAxis) == 1)
        Sample(k.fillAxis, nil, "BOTTOMLEFT")
        assert(ui.stage:GetScale() == scale)
    end
    Sample(k.fillAxis, 4, "TOPLEFT")
    grids[k.fillAxis].field.set(4)
    Page.PaintBar(ui)
    assert(P.Get(ID, k.fillAxis) == 4 and badge.point == "TOPLEFT")
    Sample(k.fillAxis, nil, "TOPLEFT")
    Sample(k.fillAxis, 2, "BOTTOMLEFT")
    Sample(k.fillAxis, nil, "TOPLEFT")
    local size = hit.GetSize
    hit.GetSize = function() return 0, 0 end
    Page.PaintPreviewMarks(ui)
    assert(not badge.texture)
    hit.GetSize = size
    Sample(k.fillAxis, 1, "BOTTOMLEFT")
    assert(badge.texture == 7766)
    local current = assert(ui.grid:Tile(hit.key))
    current.guestTexture, current.hidden = nil, true
    Page.PaintPreviewMarks(ui)
    local prior = lookups
    grids[k.fillAxis].widget._msuf2DropdownPaint(nil)
    assert(hit.ruleOn and not badge.texture and lookups == prior)
    current.guestTexture, current.hidden = 8877, false
    Page.PaintPreviewMarks(ui)
    assert(not hit.ruleOn and badge.texture == 8877)
    local holder = ui.readyHolder
    holder.contentRevision = (holder.contentRevision or 0) + 1
    current.guestTexture, current.hidden = 9911, true
    prior = lookups
    grids[k.fillAxis].widget._msuf2DropdownPaint(3)
    assert(lookups > prior and badge.texture == 9911 and hit.ruleOn, "changed content reused marks")
    current.guestTexture = nil
    Page.PaintPreviewIcons(ui, nil, false)
    assert(not ui.firstGuest and not hit.guestTexture and not hit.nextGuest)
    grids[k.fillAxis].widget._msuf2DropdownPaint(nil)
    assert(not badge.texture and not ui.firstGuest and ui.hitCount == 1)
    ui.grid.Tile = tile
    S.CooldownManagerRenderPreview = render
end
F.MenuWorld.FireScript(ui.previewBody, "OnHide")
assert(not live and not ui.live and released[ui.stage])
-- Stacked layout must refuse zero height instead of placing the preview above the body.
ui.stackPreview = true
local prevLaidW, prevLaidH = ui.laidWidth, ui.laidHeight
ui.body:SetSize(760, 0)
ui:Layout()
assert(ui.laidWidth == prevLaidW and ui.laidHeight == prevLaidH, "stacked layout ran with zero body height")
ui.stackPreview = false
print("Bar switching, add, rename, delete, release passed")
