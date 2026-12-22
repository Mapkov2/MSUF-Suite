-- Exercise the actual page builders with the shared menu stand-in. Add a
-- Section-capable host: the older contract deliberately uses a legacy host
-- for Bags, Buff Reminders and Damage Meter.
local root = assert(arg[1], "repository root required")
local mutations = {
    duplicate = { "Pages/BuffReminders/BuffRemindersEditor.lua", "token = tostring(id)", "token = token" },
    combat = { "Pages/BuffReminders/BuffRemindersEditor.lua", "if P.Combat() then return false end", "-- missing combat refusal" },
    inheritance = { "Pages/BuffReminders/BuffRemindersVisibility.lua", "values[rule.key] = true", "values[rule.key] = false" },
    inlineQoL = { "Pages/QualityOfLife/QualityOfLifeAccordions.lua", "record.details = body",
        'record.details = body\n        body:ClearAllPoints()\n        body:SetPoint("TOPLEFT", ui.body, "BOTTOMLEFT", 0, -1000)' },
    lazyQoL = { "Pages/QualityOfLife/QualityOfLifeNavigation.lua", "ui.panels[category.id], ui.frames[category.id] = panel, frame",
        "ui.panels[category.id], ui.frames[category.id] = panel, frame\n    panel.building = false\n    P.M.TrackRefresh(ui.ctx, function() Layout(ui) end)" },
    itemSearch = { "Pages/BuffReminders/BuffRemindersEditor.lua", 'if key == "item" then state.kind = "item" end', 'if key == "item" then state.kind = "spell" end' },
    filteredSearch = { "Pages/QualityOfLife/QualityOfLifeNavigation.lua", "if ui.retained == group then return true end",
        "if ui.retained == group and ui.rows[V.FeatureSectionId(group)].hasDetails then return true end" },
    filterTitle = { "Pages/QualityOfLife/QualityOfLifeNavigation.lua", "P.HideControlTitle(ui.filterControl)", "-- visible title" },
    copyWrap = { "Pages/ActionBars/ActionBars.lua", "(popup.suiteCopySummary:GetStringHeight() or 42)", "42" },
    meterDefault = { "Pages/DamageMeter/DamageMeter.lua", "choice:SetShown(index <= count + 1)",
        "choice:SetShown(index > 1 and index - 1 <= count)" },
    reminderRelease = { "Pages/BuffReminders/BuffRemindersPreview.lua", "S.BuffRemindersReleasePreview(stage)", "do end" },
    reminderScale = { "Pages/BuffReminders/BuffRemindersPreview.lua", "stage:SetScale(nativeScale * fit)", "stage:SetScale(.25)" },
    reminderIdle = { "Pages/BuffReminders/BuffRemindersPreview.lua", "viewport:UnregisterAllEvents()", "-- kept hidden listeners" },
}
local originalLoad, P, skin = loadfile, nil, nil
local function Chunk(path)
    local chunk
    local mutation = mutations[arg[3]]
    if mutation and path:find("MSUF_Suite_Options/" .. mutation[1], 1, true) then
        local file = assert(io.open(path, "rb"))
        local source = file:read("*a")
        file:close()
        local first, last = assert(source:find(mutation[2], 1, true))
        chunk = assert(loadstring(source:sub(1, first - 1) .. mutation[3] .. source:sub(last + 1), "@" .. path))
    else chunk = assert(originalLoad(path)) end
    return chunk
end
loadfile = function(path)
    local chunk = Chunk(path)
    if path:find("MSUF_Suite_Options/Menu/Workspace.lua", 1, true) then
        return function(addon, namespace) P = namespace; return chunk(addon, namespace) end
    end
    if path:find("MSUF_Suite_Options/Pages/Appearance/Appearance.lua", 1, true) then
        return function(addon, namespace)
            local register = namespace.RegisterPage
            namespace.RegisterPage = function(spec)
                local build = spec.build
                spec.build = function(ctx)
                    if MapkoSkin then skin = MapkoSkin end
                    return build(ctx)
                end
                return register(spec)
            end
            chunk(addon, namespace)
            namespace.RegisterPage = register
        end
    end
    return chunk
end
assert(originalLoad(root .. "/tools/tests/suite_options_menu_contract.lua"))()
loadfile = originalLoad
-- This renderer fixture omits the optional LoD skin; motion has its own real-provider contracts.
MSUFSuite.Skin.RegisterMenu = function() end
assert(P and P.MenuWorkspace and P.ReminderEditor and P.ReminderVisibility)
C_Spell = { GetSpellName = function(id) return "Spell " .. id end,
    GetSpellTexture = function(id) return id end, GetSpellInfo = function() end }
C_Item = { GetItemNameByID = function(id) return "Item " .. id end, GetItemIconByID = function(id) return id end }
local M, W, HM = P.M, P.W, P.HM
local nativeFrame, frames = CreateFrame, {}
CreateFrame = function(...)
    local frame = nativeFrame(...)
    if select(4, ...) == "ScrollFrameTemplate" then frame.ScrollBar = nativeFrame("Frame") end
    frames[#frames + 1] = frame
    return frame
end
local originalBuilder = W.PageBuilder
local active, buildingPage, immediate = nil, false, false
local originalTrack = M.TrackRefresh
M.TrackRefresh = function(ctx, refresh)
    originalTrack(ctx, refresh)
    if immediate then refresh() end
end
M.RequestRefresh = function()
    if active then for _, refresh in ipairs(active.refreshers) do refresh() end end
end
W.PageBuilder = function(ctx)
    local builder = originalBuilder(ctx)
    function builder:Section(_, height)
        local body = CreateFrame("Frame", nil, ctx.wrapper)
        body._msuf2Width, body.title = ctx.width, CreateFrame("Frame")
        body:SetHeight(height)
        return body
    end
    function builder:LazyCollapsibleSection(id, title, height, open, build, opts)
        local body = self:CollapsibleSection(id, title, height, open)
        body._uxBuild = function()
            if body._uxBuilt then return end
            body._uxBuilt = true
            local previous = immediate
            immediate = not buildingPage
            build(body)
            immediate = previous
        end
        if opts and opts.shell then opts.shell(body) end
        if open and (not opts.deferWhileHidden or body.parent:IsVisible()) then body._uxBuild() end
        return body
    end
    return builder
end
W.EnsureSectionContent = function(body) body._uxBuild() end
local focused
W.FocusCollapsibleSection = function(body)
    focused = body
    local entry = HM.GetSectionEntry(body)
    if entry then entry.SetOpenByUser(true) else body:Show() end
    if body._uxBuild then body._uxBuild() end
end
local function Context(page, width)
    local ctx = { key = page, width = width, sections = {}, widgets = {}, refreshers = {}, pageItems = {},
        wrapper = CreateFrame("Frame"), entry = { sections = {} } }
    active = ctx
    return ctx
end
local function Build(page, width)
    local ctx = Context(page, width)
    buildingPage = true
    M.pages[page].build(ctx)
    buildingPage = false
    M.RequestRefresh()
    return ctx, ctx.suiteWorkspace
end
local function Control(ctx, suffix)
    for _, widget in ipairs(ctx.widgets) do
        local id = widget.meta and widget.meta.controlId
        if id and id:sub(-#suffix) == suffix then return widget end
    end
    error("missing control " .. suffix)
end
local function Ensure(ctx)
    for _, section in ipairs(ctx.sections) do if section._uxBuild then section._uxBuild() end end
    M.RequestRefresh()
end
local function Serialize(config)
    local rows = {}
    for key, value in pairs(config) do rows[#rows + 1] = tostring(key) .. "=" .. tostring(value) end
    table.sort(rows)
    return table.concat(rows, "|")
end
-- Bags, the Damage meter and Buff Reminders left the tab workspace (editor shell v2): suite_bags_inspector_contract,
-- suite_damage_meter_inspector_contract and suite_buff_reminders_page_contract check their rows. What stays here is
-- the composer of the player's own reminders: a settings row whose fields exact search reaches.
local function Composer(width)
    local ctx = Context("suite_buffReminders", width)
    local body = CreateFrame("Frame", nil, ctx.wrapper)
    body:SetSize(width + 32, 700)
    P.ReminderEditor.Content(ctx, body, width, "suite_buffReminders_ownReminders")
    M.RequestRefresh()
    return ctx, body
end
do
    local before = Serialize(P.S.Config("buffReminders"))
    for _, width in ipairs({ 340, 760 }) do
        local ctx, body = Composer(width)
        local checked = 0
        for _, row in ipairs(frames) do
            if row.parent == body and rawget(row, "entry") ~= nil then
                assert(row:IsShown() == (row.entry ~= false), "empty reminder row remained visible")
                checked = checked + 1
            end
        end
        assert(checked == 12, "composer rows were not checked")
        assert(HM.GetSearchTargetPrepare(Control(ctx, ".composer.item"))())
        assert(Control(ctx, ".composer.kind").get() == "item", "item search left the consumable input hidden")
    end
    assert(Serialize(P.S.Config("buffReminders")) == before, "composer navigation modified saved settings")
end
-- Item data is requested once it is needed. Its native completion event
-- refreshes the visible editor; collapsing the section releases the listener.
do
    local c, items, loaded = P.S.Config("buffReminders"), C_Item, false
    local previous, requested = c.items, 0
    c.items = "501:601"
    C_Item = { GetItemNameByID = function() return loaded and "Known consumable" or nil end,
        GetItemIconByID = function() return 501 end,
        RequestLoadItemDataByID = function(id) assert(id == 501); requested = requested + 1 end }
    local _, body = Composer(760)
    local events, row
    for _, frame in ipairs(frames) do
        if frame.parent == body then
            if frame.scripts.OnEvent then events = frame end
            if rawget(frame, "entry") and frame.entry.id == 501 then row = frame end
        end
    end
    assert(events and row and requested > 0, "uncached item data was not requested")
    events.scripts.OnShow(events)
    assert(events._events.ITEM_DATA_LOAD_RESULT, "visible editor has no cache completion listener")
    loaded = true
    events.scripts.OnEvent(events, "ITEM_DATA_LOAD_RESULT", 501, true)
    assert(row.label.text:find("Known consumable", 1, true), "loaded item name did not reach the editor")
    events.scripts.OnHide(events)
    assert(not next(events._events), "hidden editor kept its item data listener")
    c.items, C_Item = previous, items
end
-- The Damage Meter editor retains the old exact search destinations and saved preferences.
do
    local config = P.S.Config("damageMeter")
    local saved = { enabled = config.enabled, combatTime = config.combatTime, headerTimer = config.headerTimer, timer = config.timer }
    config.enabled = true
    local ctx = Build("suite_damageMeter", 340)
    local mod = P.EditorRegistry.Module("damageMeter")
    local ui = assert(mod.nav.ui)
    -- A first visit opens on the looks (DamageMeterLooks.lua); leaving them shows the settings.
    if P.DamageMeterLooks.Active() then P.DamageMeterLooks.Leave() end
    assert(mod.registry.Scopes()[1] == "all" and ui.selector.buttons[1]:IsShown() and ui.inspector:IsShown(),
        "damage meter hid general settings on first open")
    if not P.SearchRows then
        M.RegisterSearchProvider = function() return true end
        Chunk(root .. "/MSUF_Suite_Options/Menu/SearchProvider.lua")("MSUF_Suite_Options", P)
        Chunk(root .. "/MSUF_Suite_Options/Menu/Search.lua")("MSUF_Suite_Options", P)
    end
    local indexed = {}
    for _, row in ipairs(P.SearchRows()) do indexed[row.settingKey or ""] = row end
    for _, key in ipairs({ "headerVisible", "combatTime", "iconBorder", "targetSelector", "showNames", "showValues",
        "showTitle", "detailsFontCustom", "timerFontCustom" }) do
        assert(indexed["msufsuite.damageMeter." .. key], key .. " lost its cold search identity")
        local part = assert(mod.registry.PartOf(key))
        assert(mod.nav.Reveal(key, { quiet = true }), key .. " did not reveal its editor")
        assert(ui.inspector.part == (part.checklistParent or part), key .. " revealed the wrong part")
    end
    local header, floating = mod.registry.Part("headerTimer"), mod.registry.Part("floatingTimer")
    assert(mod.registry.PartOf("combatTime") == header and not mod.registry.PartOf("combatTime").checklistParent)
    local beforeHeader, beforeFloating = config.headerTimer, config.timer
    assert(P.Set("damageMeter", "combatTime", false))
    assert(not mod.adapter.Presence(header) and not mod.adapter.Presence(floating), "timer master did not gate both displays")
    assert(config.headerTimer == beforeHeader and config.timer == beforeFloating, "master switch erased timer choices")
    local function Switch(part)
        assert(mod.nav.SelectPart(part.key))
        for _, row in ipairs(ui.elementPanel.rows) do
            if row.def.key == part.key then return assert(row.switch) end
        end
        -- The list shows homes: a part that is not its home's switch has a switch row there (EditorHomes.lua).
        assert(mod.nav.Reveal(part.presenceKey, { quiet = true }), "timer switch did not reveal: " .. part.key)
        local row = mod.allSettings.Current(ui).rowByKey[part.presenceKey]
        return assert(row and row.widgets[1], "timer has no switch: " .. part.key)
    end
    -- A list switch takes a click; a settings row's switch (this world's toggle: get/set) is set as a click sets it.
    local function Toggle(control)
        local click = control:GetScript("OnClick")
        if click then return click(control) end
        return control.set(not control.get())
    end
    local toggle = Switch(header)
    local combat = P.Combat
    P.Combat = function() return true end
    Toggle(toggle)
    assert(not config.combatTime and config.headerTimer == beforeHeader, "timer list switch wrote in combat")
    P.Combat = combat
    Toggle(toggle)
    assert(config.combatTime and config.headerTimer and config.timer == beforeFloating,
        "enabling the header timer failed to restore its gate or changed the floating timer")
    assert(mod.rows.Reset({ "combatTime" }) ~= false)
    assert(config.combatTime == P.catalog.damageMeter.rules.combatTime.default)
    assert(P.SetMany("damageMeter", saved))
end
-- A cold combat open waits for the native combat-end event. The real LoD
-- renderer is the only drawing provider, including after cached page reuse.
do
    local load, draw, release, combat = C_AddOns.LoadAddOn, P.S.BuffRemindersDrawPreview,
        P.S.BuffRemindersReleasePreview, P.Combat
    local locked, loads, released, paints, dirtyPaints, lastDirty = true, 0, 0, 0, 0
    local before = Serialize(P.S.Config("buffReminders"))
    P.Combat = function() return locked end
    P.S.BuffRemindersDrawPreview, P.S.BuffRemindersReleasePreview = nil, nil
    Chunk(root .. "/MSUF_Suite_Options/Pages/BuffReminders/BuffRemindersPreview.lua")("test", P)
    C_AddOns.LoadAddOn = function(name)
        assert(name == "MSUF_Suite_BuffReminders")
        loads = loads + 1
        P.S.BuffRemindersDrawPreview = function(stage, config, dirty)
            paints, lastDirty = paints + 1, dirty
            if dirty then dirtyPaints = dirtyPaints + 1 end
            assert(config == P.S.Config("buffReminders"))
            stage:SetSize(660, 300)
            return 660, 300, 6
        end
        P.S.BuffRemindersReleasePreview = function() released = released + 1 end
        return true
    end
    Build("suite_buffReminders", 760)
    local preview = P.BuffRemindersAdapter.preview
    preview.frame:SetWidth(800)
    preview:Refresh()
    assert(loads == 0 and paints == 0 and preview.status:GetText() ~= "", "combat open drew a fake preview")
    locked = false
    preview.viewport.scripts.OnEvent(preview.viewport, "PLAYER_REGEN_ENABLED")
    assert(loads == 1 and paints > 0 and dirtyPaints > 0, "combat end did not load the real reminder renderer")
    assert(preview.stage:GetHeight() == 300 and preview.viewport:GetHeight() == 180 and preview.stage.scale == 1,
        "reminder preview shrank the native icons to a fixed height")
    local priorPaints = paints
    M.RequestRefresh()
    assert(paints == priorPaints, "unchanged reminder refresh redrew the preview")
    local config = P.S.Config("buffReminders")
    local size = config.size
    config.size = size + 1
    M.RequestRefresh()
    assert(paints == priorPaints + 1 and not lastDirty, "appearance refresh rescanned reminder entries")
    config.size = size
    preview.viewport.GetEffectiveScale = function() return 2 end
    M.RequestRefresh()
    assert(preview.stage.scale == .5, "preview did not cancel menu scale")
    preview.viewport.scripts.OnHide(preview.viewport)
    assert(released == 1, "hidden reminder preview did not release its renderer")
    assert(not next(preview.viewport._events), "hidden reminder preview kept native listeners")
    preview.viewport.scripts.OnShow(preview.viewport)
    assert(lastDirty and preview.viewport._events.BAG_UPDATE_DELAYED, "cached reminder page did not reactivate")
    assert(Serialize(P.S.Config("buffReminders")) == before, "preview activation modified saved settings")
    C_AddOns.LoadAddOn, P.S.BuffRemindersDrawPreview, P.S.BuffRemindersReleasePreview, P.Combat = load, draw, release, combat
end
-- Old menu hosts can omit these optional presentation APIs.
do
    local widgets = M.Widgets
    local preview, focus, relayout, segments = widgets.FixedPreviewSection, widgets.FocusCollapsibleSection,
        M.RelayoutPageHeaderHost, widgets.SegmentTabs
    widgets.FixedPreviewSection, widgets.FocusCollapsibleSection, M.RelayoutPageHeaderHost, widgets.SegmentTabs = nil, nil, nil, nil
    -- Bags is an editor shell page (pattern v2): it builds on an old host and an old
    -- section id still lands on its part (suite_bags_appearance -> Whole bag window, Look).
    Build("suite_bags", 340)
    local part, group = P.EditorRegistry.Module("bags").registry.LegacySection("suite_bags_appearance")
    assert(part and part.key == "window" and group and group.id == "look", "legacy host lost navigation")
    widgets.FixedPreviewSection, widgets.FocusCollapsibleSection, M.RelayoutPageHeaderHost, widgets.SegmentTabs = preview, focus, relayout, segments
end
-- The composer keeps the existing persistence keys. Invalid/duplicate input
-- and combat refusal never write; item and spell removal are independent.
do
    local config, writes, locked = { spellIDs = "001,2", items = "10:20" }, 0, false
    local getConfig, set, get, setMany, combat, spells = P.S.Config, P.Set, P.Get, P.SetMany, P.Combat, C_Spell
    P.S.Config = function() return config end
    P.Get = function(_, key) return config[key] end
    P.Set = function(_, key, value) config[key] = value; writes = writes + 1; return true end
    P.SetMany = function(_, values)
        for key, value in pairs(values) do config[key] = value end
        writes = writes + 1
        return true
    end
    P.Combat = function() return locked end
    C_Spell = { GetSpellInfo = function(name) return name == "Known buff" and { spellID = 30 } or nil end }
    local editor = P.ReminderEditor
    assert(not editor.Add("spell", "1", "") and writes == 0, "leading zero bypassed duplicate validation")
    assert(not editor.Add("item", "20", nil) and writes == 0, "missing item wrote a malformed pair")
    assert(not editor.Add("spell", "Unknown buff", "") and writes == 0, "unknown spell name was accepted")
    assert(not editor.Add("spell", "10000000", "") and writes == 0, "an ID the reminders never run was accepted")
    assert(editor.Add("spell", "Known buff", "") and config.spellIDs == "001,2,30", "spell name did not resolve")
    assert(editor.Add("item", "|Hspell:40|hBuff|h", "|Hitem:50|hItem|h") and config.items == "10:20,50:40",
        "item/aura links did not create a pair")
    assert(editor.Remove(editor.Entries(config)[4]) and config.items == "50:40" and config.spellIDs == "001,2,30",
        "removing an item altered personal spells")
    local before = writes
    locked = true
    assert(not editor.Add("spell", "60", "") and not editor.Remove(editor.Entries(config)[1]) and writes == before,
        "composer wrote settings in combat")
    locked = false
    config.spellIDs, config.items = "0,10000000,1459", "-5512:123,xx456:789,11:22:33,8:9xx,2:4 5512 : 123"
    local listed = editor.Entries(config)
    assert(#listed == 3 and listed[1].token == "1459" and listed[2].token == "2:4" and listed[3].token == "5512:123",
        "the composer listed a malformed pair or invalid spell")
    assert(editor.Remove(listed[2]) and config.items == "5512:123", "removing a sibling activated a malformed pair")
    config.spellIDs, config.items = "0,10000000,1,2,3,4,5,6,7,8,9,10,11", "0:1,1:0,10000000:2,3:10000000"
    assert(editor.Add("item", "9999999", "20") and #editor.Entries(config) == 12, "invalid IDs consumed a reminder slot")
    before = writes
    assert(not editor.Add("spell", "60", "") and writes == before, "the composer allowed a thirteenth reminder")
    config.personal_showWorld, config.personal_showRaidNormal, config.class_showWorld = false, false, false
    assert(not P.ReminderVisibility.UsesGlobal("personalVisibility"))
    assert(P.ReminderVisibility.Inherit("personalVisibility") and config.personal_showWorld and config.personal_showRaidNormal
        and config.class_showWorld == false, "global inheritance changed another reminder type")
    P.S.Config, P.Set, P.Get, P.SetMany, P.Combat, C_Spell = getConfig, set, get, setMany, combat, spells
end
-- Window tabs reveal controls bound to that window and keep the shared header visible.
do
    local count = P.Get("damageMeter", "windowCount")
    assert(P.Set("damageMeter", "windowCount", 2))
    local ctx = Build("suite_damageMeter", 760)
    local mod = P.EditorRegistry.Module("damageMeter")
    assert(mod.nav.Reveal("w2Type", { quiet = true }))
    local meter = Control(ctx, ".w2Type")
    assert(mod.scope == "w2" and meter.get() == P.Get("damageMeter", "w2Type"), "window tab and meter control disagree")
    assert(mod.nav.ui.head:IsVisible(), "window tabs scrolled into the inspector")
    assert(P.Set("damageMeter", "windowCount", count))
end
-- Selected QoL details sit between their row and the following row. The
-- Filters update built rows without rebuilding; exact search reveals a hidden row.
do
    local ctx = Build("suite_qualityOfLife", 760)
    local ui = assert(ctx.entry.qualityOfLifeView)
    assert(not rawget(ui.body, "title") and not HM.GetControlTitle(ui.filterControl):IsShown(),
        "QoL filter overlaps the section title")
    -- Deferred category construction must tolerate eager widget refreshers.
    for _, category in ipairs(P.QoLView.GetCategories()) do
        if not ui.panels[category.id] then
            immediate = true
            ui:SelectCategory(category.id)
            immediate = false
            break
        end
    end
    ui:SelectCategory("interface")
    local chosen = assert(ctx.qualityOfLifeFeatureRows.suite_qualityOfLife_dailyComfort_daily_comfort)
    Control(ctx, ".view.enabled").set("enabled")
    assert(chosen.reveal(true), "QoL settings did not open")
    M.RequestRefresh()
    local point = chosen.details.points[1]
    assert(chosen.details.parent == chosen.row and point and point[2] == chosen.row
        and point[5] < 0 and point[5] > -90, "QoL details stayed below the whole feature list")
    assert(chosen.row:IsShown() and chosen.details:IsShown(), "filter hid the currently edited feature")
    local point, moves = chosen.row.SetPoint, 0
    chosen.row.SetPoint = function(self, ...) moves = moves + 1; return point(self, ...) end
    M.RequestRefresh()
    assert(moves == 0, "unchanged QoL refresh repeated native layout writes")
    chosen.row.SetPoint = point
    local plain
    for _, feature in ipairs(P.QualityOfLifeSearchFeatures) do
        local _, rules = P.QoLView.FeatureRules(feature)
        if P.QoLView.GetFeaturePage(feature) == "suite_qualityOfLife" and P.Available(feature.id)
            and not P.QoLView.HasDetails(feature, rules) then plain = feature break end
    end
    assert(plain, "filtered-search fixture needs a client-available one-switch feature")
    ui:SelectCategory(plain.category)
    local record = assert(ctx.qualityOfLifeFeatureRows[P.QoLView.FeatureSectionId(plain)])
    assert(not record.hasDetails, "filtered-search fixture no longer exercises a one-switch feature")
    local config = P.S.Config(plain.id)
    local previous = config.enabled
    config.enabled = false
    Control(ctx, ".view.enabled").set("enabled")
    M.RequestRefresh()
    assert(not record.row:IsShown(), "enabled-only filter kept a disabled feature")
    Control(ctx, ".view.enabled").set("all")
    M.RequestRefresh()
    assert(record.row:IsShown(), "All filter did not restore the feature")
    Control(ctx, ".view.enabled").set("enabled")
    M.RequestRefresh()
    assert(not record.row:IsShown(), "disabled feature was not filtered")
    record.reveal(true)
    assert(record.row:IsShown(), "search could not reveal a filtered feature without details")
    config.enabled = true
    Control(ctx, ".view.enabled").set("disabled")
    M.RequestRefresh()
    assert(not record.row:IsShown(), "disabled-only filter kept an enabled feature")
    config.enabled = false
    M.RequestRefresh()
    assert(record.row:IsShown(), "disabled-only filter did not show a disabled feature")
    config.enabled = previous
    Control(ctx, ".view.enabled").set("all")
end
-- The skin tab route uses the same native skin surfaces and setting keys.
if (arg[2] or "Mainline") == "Mainline" then
    assert(skin, "skin fixture missing")
    MapkoSkin = skin
    local ctx = Build("suite_skin", 340)
    local mod = P.EditorRegistry.Module("skinning")
    local ui = mod.nav.ui
    assert(ui.ctx == ctx and ui.skinPreview and ui.preview and ui.preview.frame:IsShown() and ui.previewColumn:IsShown()
        and table.concat(mod.registry.Scopes(), ",") == "style,windows,addons",
        "the narrow Skinning page lost a tab or its preview")
    assert(mod.nav.Reveal("skin:icons.windowActions.style", { quiet = true })
        and P.EditorRegistry.Scope(mod) == "style", "window symbols did not open in Style")
    assert(mod.nav.Reveal("skin:windowControls.enabled", { quiet = true })
        and P.EditorRegistry.Scope(mod) == "windows", "window controls did not open on Blizzard windows")
    MapkoSkin = nil
end
-- Override discovery includes shared/current-spec entries only and opens
-- the existing editor in the declared scope without writing its data.
do
    local page, entries = P.CDMPage, { { key = "s1", name = "One" }, { key = "s2", name = "Two" },
        { key = "s3", name = "Three" }, { key = "s4", name = "Four" } }
    local data = { e = { s1 = { size = 30 }, s3 = {} }, s = { [62] = { s2 = { size = 40 } }, [63] = { s4 = { size = 50 } } } }
    local overrides, spec, getEntries, key, family, popover, context, combat = page.SpellOverrides, page.Spec,
        page.Entries, page.EntryKey, page.Family, page.TogglePopover, P.ContextMenu, P.Combat
    page.SpellOverrides, page.Spec, page.Entries = function() return data end, function() return 62 end, function() return entries end
    page.EntryKey, page.Family = function(entry) return entry.key end, function() return "cooldown" end
    P.Combat = function() return false end
    local buttons, opened = {}, nil
    P.ContextMenu = function(_, build)
        build(nil, { CreateTitle = function() end, SetScrollMode = function() end,
            CreateButton = function(_, label, run) buttons[#buttons + 1] = { label = label, run = run } end })
    end
    page.TogglePopover = function(entry) opened = entry end
    local rows = P.CDMOverrides.Entries()
    assert(#rows == 2 and rows[1].shared and rows[2].personal, "override list mixed specs or included empty records")
    P.CDMOverrides.Open(CreateFrame("Frame"))
    buttons[1].run()
    assert(opened.key == "s1" and page.spellSpecScope == false, "shared override opened in the spec scope")
    buttons[2].run()
    assert(opened.key == "s2" and page.spellSpecScope == true, "spec override opened in shared scope")
    assert(data.e.s1.size == 30 and data.s[62].s2.size == 40 and data.s[63].s4.size == 50, "override navigation wrote settings")
    page.SpellOverrides, page.Spec, page.Entries, page.EntryKey, page.Family, page.TogglePopover, P.ContextMenu, P.Combat =
        overrides, spec, getEntries, key, family, popover, context, combat
end
-- The copy summary follows destination/category clicks and grows for wrapped
-- translated text without applying the copy operation.
do
    local shared, options = M.UnitSectionsShared, nil
    local make = shared.MakeScopeCopyPopup
    shared.MakeScopeCopyPopup = function(_, opts)
        options = opts
        return { Hide = function() end, Show = function() end, Refresh = function() end }
    end
    local before = Serialize(P.S.Config("actionbars"))
    local ctx = Build("suite_actionbars", 760)
    Ensure(ctx)
    assert(options and options.onPopupCreated, "copy popup has no review summary")
    local popup, toggle = CreateFrame("Frame"), CreateFrame("Button")
    function popup:GetChildren() return toggle end
    function toggle:IsObjectType(kind) return kind == "Button" end
    toggle:SetScript("OnClick", function() options.scopes[options.categories[1].key] = not options.scopes[options.categories[1].key] end)
    options.onPopupCreated(popup)
    local text = popup.suiteCopySummary
    assert(text.text:find("Positions", 1, true), "summary omitted the unchanged positions")
    function text:GetStringHeight() return 196 end
    toggle.scripts.OnClick(toggle)
    assert(popup:GetHeight() >= 460, "wrapped summary overlaps the footer")
    assert(Serialize(P.S.Config("actionbars")) == before, "reviewing the copy changed settings")
    shared.MakeScopeCopyPopup = make
end
print("Suite menu UX: narrow/legacy tabs, lazy exact navigation, read-only previews, reminder input/removal/combat/inheritance, sticky meter and inline QoL passed")
