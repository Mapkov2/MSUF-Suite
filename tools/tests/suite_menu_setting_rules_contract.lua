-- What a menu action does to the settings beside the one it names, on the real options pages and catalogs.
-- Args: root flavor host.
local root = assert(arg[1])
arg[4] = "fixture"
local F = assert(loadfile(root .. "/tools/tests/suite_menu_geometry_contract.lua"))({ nativeUnitInputs = true })
arg[4] = nil
F.world.widgets.Methods.SetMotionScriptsWhileDisabled = function() end
F.env.C_SpecializationInfo.GetNumSpecializationsForClassID = function() return 0 end
local P, M = F.P, F.M
-- The Global Font list can resolve a bubble before its native page loads.
do
    local c = P.S.Config("chat")
    local enabled, style, source = c.enabled, c.styleBubbles, c.bubbleStyleNearby
    local own, rendering = c.bubbleOwnNearby, c.bubbleRendering
    c.enabled, c.styleBubbles, c.bubbleStyleNearby = true, true, true
    c.bubbleOwnNearby, c.bubbleRendering = false, P.Suite.FontRendering.SLUG
    local link = assert(P.LinkedText.Find("chat", "bubbleFontNearby"))
    assert(link:Can("bubbleNearbyRendering") and not link:Can("bubbleNearbyShadow"))
    c.enabled, c.styleBubbles, c.bubbleStyleNearby = enabled, style, source
    c.bubbleOwnNearby, c.bubbleRendering = own, rendering
end
assert(P.LoadEditors())
assert(M.SyncExternalHistoryState())
local function Gate(id, key) return (P.RuleEnabled(id, P.catalog[id].rules[key], nil, true)) end
local function Needs(id, key, want, text) assert((Gate(id, key) == true) == want, text) end

-- Cooldown Manager: custom bars.
do
    local Page, CDM = P.CDMPage, P.Suite.CDM
    local ID, K, rules = Page.ID, CDM.KEYS, P.catalog[Page.ID].rules
    local c1, index = K.c1, CDM.SLOT_INDEX.c1
    P.Set(ID, "enabled", true)
    assert(Page.AddBar(CDM.KIND.COOLDOWN) and Page.selected == "c1")
    -- Reset keeps the spells, so it keeps which specializations share them.
    P.Set(ID, c1.shareContents, true)
    P.Set(ID, c1.size, rules[c1.size].default + 4)
    assert(Page.ResetBar("c1") and P.Get(ID, c1.size) == rules[c1.size].default)
    assert(P.Get(ID, c1.shareContents) == true, "resetting a bar stopped sharing its spells")
    -- Timer rows ignore the icon grid.
    for _, suffix in ipairs({ "perRow", "vertical", "align", "size", "height" }) do
        P.Set(ID, c1.cooldownDuration, true)
        assert(not Page.Relevant("c1", suffix) and Page.Relevant("c1", suffix, true), suffix .. " offered for timer bars")
        P.Set(ID, c1.cooldownDuration, false)
        assert(Page.Relevant("c1", suffix), suffix .. " missing for icons")
    end
    -- The bar's own name everywhere, editable while the bar or the module is off, never empty for a bar in use.
    P.Set(ID, c1.name, "Raid CDs")
    assert(P.EditorRegistry.Module(ID).spec.scopeLabels.c1 == "Raid CDs", "a renamed bar kept its slot name")
    P.Set(ID, c1.on, false)
    Needs(ID, c1.name, true, "a bar that is off cannot be renamed")
    P.Set(ID, "enabled", false)
    Needs(ID, c1.name, true, "a bar cannot be renamed while the module is off")
    P.Set(ID, "enabled", true)
    Page.SetText(c1.name, "")
    assert(P.Get(ID, c1.name) ~= "" and Page.Listed("c1"), "a cleared name lost the bar")
    Page.SetText(K.c3.name, "")
    assert(P.Get(ID, K.c3.name) == "", "a free slot was named")
    -- Deleting a bar releases the bars linked to it; one undo brings the links back.
    P.SetMany(ID, { [c1.on] = true, [K.ext.anchor] = CDM.ANCHOR.FREE + index, [K.uti.overflow] = CDM.OVERFLOW.OFF + index })
    assert(Page.DeleteBar("c1"))
    assert(P.Get(ID, K.ext.anchor) == CDM.ANCHOR.FREE and P.Get(ID, K.uti.overflow) == CDM.OVERFLOW.OFF,
        "bars stay linked to a deleted bar's slot")
    assert(Page.undo, "no undo for the deleted bar")
    Page.undo()
    assert(P.Get(ID, K.ext.anchor) == CDM.ANCHOR.FREE + index and P.Get(ID, K.uti.overflow) == CDM.OVERFLOW.OFF + index,
        "undo lost the links to the deleted bar")
end

-- Nameplates: text sizes set in the preview belong to a copy.
do
    P.Set("nameplates", "enemyNameSizeOverride", 28)
    local values = P.NameplatesWorkspace.CopyValues("enemy", "neutral", { text = true })
    assert(values.neutralNameSizeOverride == 28, "copying the text left out its size")
end

-- Minimap: a text that takes its color from a state or the class does not offer its own color.
do
    local ID = "minimap"
    P.SetMany(ID, { enabled = true, infoFPS = true, infoClock = true, infoStatusColors = true, infoClockClassColor = true })
    Needs(ID, "infoFPSColor", false, "FPS color offered under status colors")
    Needs(ID, "infoClockColor", false, "clock color offered under the class color")
    P.SetMany(ID, { infoStatusColors = false, infoClockClassColor = false })
    Needs(ID, "infoFPSColor", true, "FPS color locked")
    Needs(ID, "infoClockColor", true, "clock color locked")
end

-- Both item-level controls are shared by the bags and bank, including bank-only layouts.
do
    local ID = "bags"
    for _, bags in ipairs({ false, true }) do
        for _, bank in ipairs({ false, true }) do
            P.SetMany(ID, { enabled = true, showItemLevel = bags, showBankItemLevel = bank })
            for _, key in ipairs({ "itemLevelSize", "qualityColor" }) do
                Needs(ID, key, bags or bank, ("%s with bags %s and bank %s"):format(key, tostring(bags), tostring(bank)))
            end
        end
    end
end

-- Chat: messages cannot move above an input line that is already at the top.
do
    local ID = "chat"
    P.SetMany(ID, { enabled = true, inputTop = true })
    Needs(ID, "inputPushMessages", false, "message lift offered with the input at the top")
    P.Set(ID, "inputTop", false)
    Needs(ID, "inputPushMessages", true, "message lift locked")
end

-- Action bars: the fade of a bar that follows All bars depends on the shared mode, else on its own.
do
    local ID, VIS = "actionbars", P.Suite.ActionBarEnum.VISIBILITY
    local function Fades(own, shared, follows, want, key)
        P.SetMany(ID, { enabled = true, bar1Visibility = own, globalVisibility = shared, bar1UseGlobalVisibility = follows })
        for _, name in ipairs({ "bar1FadeAlpha", "bar1FadeDuration" }) do
            local on, reason, need = P.RuleEnabled(ID, P.catalog[ID].rules[name], nil, true)
            assert(on == want and need == key, ("%s with own mode %d, shared %d: %s (%s)"):format(name, own, shared, tostring(on), tostring(need)))
            assert(want or reason:find(P.Tr(P.catalog[ID].rules[key].label), 1, true), name .. " names the wrong setting")
        end
    end
    Fades(VIS.ALWAYS, VIS.MOUSEOVER, true, true)
    Fades(VIS.COMBAT, VIS.CUSTOM, true, true)
    Fades(VIS.MOUSEOVER, VIS.ALWAYS, true, false, "globalVisibility")
    Fades(VIS.MOUSEOVER, VIS.ALWAYS, false, true)
    Fades(VIS.ALWAYS, VIS.MOUSEOVER, false, false, "bar1Visibility")
    Fades(VIS.NEVER, VIS.MOUSEOVER, true, false, "bar1Visibility")
end

-- Action bars: the real page.
do
    local ID, VIS = "actionbars", P.Suite.ActionBarEnum.VISIBILITY
    local mod, methods = P.EditorRegistry.Module(ID), F.world.widgets.Methods
    methods.SetDrawBling, methods.SetSwipeColor = function() end, function() end
    function methods:GetCountdownFontString()
        self.countdownFont = self.countdownFont or self:CreateFontString(nil, "OVERLAY")
        return self.countdownFont
    end
    assert(M.SelectPage("suite_actionbars"))
    F.mw:RunTimers(1000)
    local ui = mod.nav.ui
    ui.body:SetSize(1240, 640)
    ui:Layout()
    local function Row(key)
        assert(mod.nav.Reveal(key), key .. " cannot be reached")
        F.mw:RunTimers(1000)
        return assert(mod.allSettings.Reveal(ui, key, { quiet = true }), key .. " has no row")
    end

    -- "Show all bars" shows the shared mode but writes every bar: picking the shown mode counts while a bar does not follow it.
    local own = { globalVisibility = VIS.MOUSEOVER }
    for bar = 1, P.Suite.ActionBarCount do
        own["bar" .. bar .. "Visibility"], own["bar" .. bar .. "UseGlobalVisibility"] = VIS.ALWAYS, false
    end
    own.bar12Visibility = VIS.NEVER
    P.SetMany(ID, own)
    mod.adapter.SetScope("all")
    local shared = Row("globalVisibility").widgets[1]
    local function Pick(mode)
        local steps = #M.historyUndo
        shared._msuf2OnValueChanged(mode)
        F.mw:RunTimers(1000)
        return #M.historyUndo - steps
    end
    local function Mode(bar) return P.Suite.ActionBarVisibilityMode(P.S.Config(ID), bar) end
    assert(Pick(VIS.MOUSEOVER) == 1, "picking the shown shared mode wrote nothing")
    assert(Mode(1) == VIS.MOUSEOVER and Mode(11) == VIS.MOUSEOVER and Mode(12) == VIS.NEVER, "the bars do not follow the picked mode")
    assert(P.Get(ID, "bar1Visibility") == VIS.ALWAYS, "a shared pick lost the bar's own mode")
    P.S.ModuleState(ID).edited = nil
    assert(M.SyncExternalHistoryState())
    assert(Pick(VIS.MOUSEOVER) == 0 and not P.Edited(ID, "globalVisibility"), "picking a mode every bar follows counts as a change")

    -- The status under the page rules has a line per rule: its row and the sections below follow it, down and up.
    local stringHeight = methods.GetStringHeight
    function methods:GetStringHeight()
        local _, breaks = tostring(self:GetText() or ""):gsub("\n", "")
        return 14 * (breaks + 1)
    end
    P.SetMany(ID, { bar1Paging = "", pageShift = 2, bar9Visibility = VIS.NEVER })
    mod.adapter.SetScope("bar1")
    local paging = Row("bar1Paging")
    local panel, height = mod.allSettings.Current(ui), paging.height
    local start = panel.height - height
    local function Grown(lines, action)
        F.mw:RunTimers(1000)
        assert(paging.height == height + lines and paging.frame:GetHeight() == paging.height, action .. ": the row does not fit its text")
        assert(panel.height == start + paging.height, action .. ": the sections below stayed")
    end
    P.Set(ID, "bar1Paging", "[mod:ctrl] 8; [mod:alt] 9; [combat] 10")
    Grown(3 * 14, "three more rules")
    -- Browsing to another trigger drops the link to the older Shift row.
    for _, holder in ipairs(paging.frame.children) do
        for _, field in ipairs(holder.children) do
            if field.value == "[mod:shift]" then field._msuf2OnValueChanged("[mod:ctrl]") end
        end
    end
    Grown(3 * 14 - 20, "another trigger")
    P.Set(ID, "bar1Paging", "")
    Grown(-20, "no more rules")
    methods.GetStringHeight = stringHeight

    -- The list row "When shown" names the mode the bar runs, not the own mode it keeps while it follows All bars.
    local modes = P.catalog[ID].rules.bar1Visibility.choices
    for _, case in ipairs({ { VIS.MOUSEOVER, VIS.ALWAYS, true, VIS.ALWAYS }, { VIS.MOUSEOVER, VIS.NEVER, true, VIS.NEVER },
        { VIS.COMBAT, VIS.ALWAYS, false, VIS.COMBAT }, { VIS.NEVER, VIS.ALWAYS, true, VIS.NEVER } }) do
        P.SetMany(ID, { bar1Visibility = case[1], globalVisibility = case[2], bar1UseGlobalVisibility = case[3] })
        F.mw:RunTimers(1000)
        local text
        for _, def in ipairs(ui.elementPanel.model.LIST) do
            if def.home and def.home.key == "shown" and not def.dim then text = ui.elementPanel.rowByKey[def.key].status:GetText() end
        end
        assert(text == P.Tr(modes[case[4]]), ("own mode %s, shared %s: the list says %s"):format(modes[case[1]], modes[case[2]], tostring(text)))
    end

    -- The height only counts for square buttons: its exact field is live exactly where the preview draws it.
    P.SetMany(ID, { bar1Visibility = VIS.ALWAYS, bar1UseGlobalVisibility = false, buttonShape = 1, bar1HeightPercent = 50 })
    local preview = P.ActionBarsAdapter.preview
    local function Height(values, want, need)
        P.SetMany(ID, values)
        F.mw:RunTimers(1000)
        P.ActionBarPreview.Select(preview, "button", nil, true)
        F.mw:RunTimers(1000)
        local tile, _, reason, key = preview.tiles[1], P.RuleEnabled(ID, P.catalog[ID].rules.bar1HeightPercent, nil, true)
        assert((tile:GetHeight() < tile:GetWidth()) == want, "the preview draws another height")
        assert(preview.fields.fields.bar1HeightPercent.data.enabled() == want, "the height field is not in step with the bar")
        assert(key == need and (want or reason:find(P.Tr(P.catalog[ID].rules[need].label), 1, true)), "the height names the wrong setting")
    end
    Height({ bar1RoundButtons = false, uiShape = 2 }, true)
    Height({ bar1RoundButtons = true }, false, "bar1RoundButtons")
    Height({ bar1RoundButtons = false, uiShape = 3 }, false, "uiShape")
    Height({ uiShape = 2 }, true)
end

-- The old setting IDs still route to the same part. The shadow switch
-- remains reachable with Slug and distance no longer shares its dropdown.
do
    local function Separate(id, list)
        local registry = assert(P.EditorRegistry.Module(id)).registry
        for prefix in list:gmatch("%S+") do
            local key = prefix .. "Shadow"
            local switch, distance = assert(registry.Setting(key)), assert(registry.Setting(key .. "Distance"))
            assert(not switch.control and not distance.control and distance.showWhen, id .. "." .. key)
            assert(registry.PartOf(key) == registry.PartOf(key .. "Distance"), id .. " lost the distance route")
        end
    end
    Separate("actionbars", "font keybindFont macroFont countFont cooldownFont")
    Separate("chat", "font tab bubble bubbleNearby")
    Separate("dataTexts", "font bar1Font")
    Separate("minimap", "infoClock infoFPS infoLatency infoCoordinates infoDurability infoLocation infoWeather infoCalendarDay infoDifficulty")
    for _, id in ipairs({ "bags", "objectives", "announcements", "questProgress", "afkScreen",
        "skyriding", "flightTimer", "lootToastFilter" }) do Separate(id, "font") end
end

-- The same linked role in the local inspector and Global Font. A direct
-- edit copies today's source once. Explicitly choosing Own revives the saved one.
do
    local L = assert(P.LinkedText)
    local function Row(id, key, global)
        return assert(P.RuleRow(global and "opt_fonts" or P.catalog[id].page, id, P.catalog[id].rules[key]))
    end
    local id = "actionbars"
    assert(P.SetMany(id, { enabled = true, fontOutline = 2, fontRendering = 1, fontShadow = false,
        fontShadowDistance = 2, fontShadowOpacity = 65, countFontOverride = false, countFontRendering = 3,
        countFontShadow = true, countColor = "cafeba", macroFontOverride = false }))
    local localRow, overview = Row(id, "countFontRendering"), Row(id, "countFontRendering", true)
    assert(localRow.get() == 1 and overview.get() == 1 and not L.Get(id, "countFontShadow"))
    Needs(id, "countFontShadow", true, "used the dormant Slug gate")
    Needs(id, "countFontShadowOpacity", false, "used the dormant shadow")
    local draft = assert(localRow.previewValues(2))
    assert(draft.countFontOverride and draft.countFontRendering == 2 and draft.countFontOutline == 2
        and draft.countFontShadow == false and draft.countFontShadowOpacity == 65 and draft.countFontShadowDistance == 2)
    assert(not P.Get(id, "countFontOverride") and not draft.macroFontOverride and not draft.countColor)
    F.mw:RunTimers(1000)
    local steps = #M.historyUndo
    overview.set(2)
    F.mw:RunTimers(1000)
    assert(#M.historyUndo == steps + 1 and localRow.get() == 2 and P.Get(id, "countFontOverride"))
    assert(not P.Get(id, "macroFontOverride") and P.Get(id, "countColor") == "cafeba")
    local gate = Row(id, "countFontOverride", true)
    gate.set(false)
    assert(localRow.get() == 1 and P.Get(id, "countFontRendering") == 2)
    gate.set(true)
    assert(localRow.get() == 2, "relink discarded the saved style")
    gate.set(false)
    local combat = F.env.InCombatLockdown
    F.env.InCombatLockdown = function() return true end
    localRow.set(2)
    F.env.InCombatLockdown = combat
    assert(not P.Get(id, "countFontOverride"), "a stale field detached during combat")

    id = "cooldownManager"
    assert(P.SetMany(id, { enabled = true, cdFontOverride = false, assistIcon = false, assistIconKeybind = true,
        assistIconKeyFontOverride = false, fontRendering = 1, fontShadow = true }))
    local cd = Row(id, "cdFontOutline")
    for shared, own in ipairs({ 2, 3, 1 }) do
        assert(P.Set(id, "fontOutline", shared))
        assert(cd.get() == own and L.Find(id, "cdFont"):Edits("cdFontRendering", 2).cdFontOutline == own)
    end
    Row(id, "assistIconKeyFontRendering", true).set(2)
    assert(not P.Get(id, "assistIconKeyFontOverride") and not P.Get(id, "assistIcon"))
    assert(not L.Find(id, "pulseNameFont") and not L.Find(id, "cdColor") and not L.Find("bnetToast", "font"))

    id = "chat"
    assert(P.SetMany(id, { enabled = true, styleBubbles = true, bubbleStyleNearby = false, bubbleOwnNearby = false,
        bubbleShadow = 2, bubbleRendering = 1, bubbleFontSize = 17, bubblePadding = 12, bubblePadNearby = 5,
        bubbleTextColor = "aabbcc", bubbleTextNearby = "112233" }))
    local nearby = Row(id, "bubbleNearbyRendering")
    nearby.set(2)
    assert(not P.Get(id, "bubbleOwnNearby") and not P.Get(id, "bubbleStyleNearby"))
    assert(P.Set(id, "bubbleStyleNearby", true))
    Needs(id, "bubbleNearbyShadowOpacity", true, "the shared shadow did not expose its opacity")
    local color = P.RuleColorTarget(id, P.catalog[id].rules.bubbleTextNearby)
    local saved = assert(color.captureState())
    assert(color.set(1, 0, 0))
    assert(P.Get(id, "bubbleOwnNearby") and P.Get(id, "bubbleTextNearby") == "ff0000"
        and P.Get(id, "bubblePadNearby") == 12 and P.Get(id, "bubbleSizeNearby") == 17)
    color.restoreState(saved)
    assert(not P.Get(id, "bubbleOwnNearby") and P.Get(id, "bubblePadNearby") == 5
        and P.Get(id, "bubbleTextNearby") == "112233" and L.Get(id, "bubbleTextNearby") == "aabbcc")

    id = "dataTexts"
    assert(P.SetMany(id, { enabled = true, bar1Enabled = true, bar1StyleOverride = false,
        customColors = false, bar1CustomColors = true, bar1ValueColor = "312456", valueClassColor = false,
        bar1FontSize = 9, fontSize = 17, fontRendering = 1, fontShadow = false }))
    local tint = P.RuleColorTarget(id, P.catalog[id].rules.bar1ValueColor)
    local prior, background = assert(tint.captureState()), P.Get(id, "backgroundColor")
    assert(tint.set(1, 0, 0))
    assert(P.Get(id, "bar1StyleOverride") and P.Get(id, "bar1CustomColors")
        and P.Get(id, "bar1ValueColor") == "ff0000" and P.Get(id, "bar1BackgroundColor") == background)
    tint.restoreState(prior)
    assert(not P.Get(id, "bar1StyleOverride") and P.Get(id, "bar1ValueColor") == "312456"
        and P.Get(id, "bar1FontSize") == 9, "color cancel did not restore the dormant bar")
    Needs(id, "bar1FontShadowDistance", false, "shared shadow is off")
    Row(id, "bar1FontShadow").set(true)
    Needs(id, "bar1FontShadowDistance", true, "local shadow did not expose its distance")
    Row(id, "bar1FontShadowDistance").set(2)
    assert(P.Get(id, "bar1StyleOverride") and P.Get(id, "bar1FontSize") == 17 and P.Get(id, "bar1FontShadow")
        and P.Get(id, "bar1FontShadowDistance") == 2 and not P.Get(id, "fontShadow"))
end

-- Damage meter: the shadow settings serve every text, so a text with a shadow of its own opens them.
do
    local ID, SHADOW, OUTLINE, SMOOTH, SLUG = "damageMeter", 1, 2, 1, P.Suite.FontRendering.SLUG
    local function Shadows(values, want, key)
        P.SetMany(ID, values)
        for _, name in ipairs({ "shadowOpacity", "shadowDistance" }) do
            local on, _, need = P.RuleEnabled(ID, P.catalog[ID].rules[name], nil, true)
            assert(on == want and need == key, ("%s: %s (%s), expected %s (%s)"):format(name, tostring(on), tostring(need), tostring(want), tostring(key)))
        end
    end
    Shadows({ enabled = true, outline = OUTLINE, rendering = SMOOTH }, false, "outline")
    Shadows({ namesFontCustom = true, namesOutline = SHADOW, namesRendering = SMOOTH }, true)
    Shadows({ outline = SHADOW, rendering = SLUG }, true)
    Shadows({ namesRendering = SLUG }, false, "rendering")
    Shadows({ namesFontCustom = false, namesRendering = SMOOTH }, false, "rendering")
    Shadows({ rendering = SMOOTH }, true)
end
print("PASS menu setting rules " .. tostring(arg[2]))
