local _, P = ...
local S, Tr, HM = P.S, P.Tr, P.HM
local PAGE, V = "suite_qualityOfLife", P.QoLView
-- A button and the gap under it in a card.
local BUTTON_STEP = P.T.controlHeights.button + P.T.spacing.md
local function PageFor(id)
    local group = V.FindFeature(id)
    return group and V.GetFeaturePage(group) or PAGE
end
local function GroupEnabled(group)
    return P.Get(group.id, "enabled") == true and P.Get(group.id, group.switch) == true
end
local function SetGroupEnabled(group, value)
    if group.switch == "enabled" then return P.Set(group.id, "enabled", value) end
    local otherActive = P.Get(group.id, "enabled") == true and P.Get(group.id, group.other) == true
    return P.SetMany(group.id, { [group.switch] = value, enabled = value or otherActive })
end

local function GroupRules(group, source)
    local rules = {}
    for _, rule in ipairs(source) do
        local moved = P.TooltipLayoutOwnsRule(group.id, rule.key)
            or group.id == "tooltipDetails" and P.TooltipPositionTarget(group.id, rule.key)
        if rule.key ~= group.switch and not rule.hidden and not moved then rules[#rules + 1] = rule end
    end
    return rules
end

-- A helper's Style list starts with "Same as Suite style (<style>)": chosen while the helper wears what the
-- Suite-wide style gives it; hovering it shows those values, picking it writes them again. The stored choices stay
-- as they are.
local SAME_STYLE = 0
local function SuiteStyleValues(id)
    local suite, values = P.Suite.DB and P.Suite.DB.suite, {}
    if suite and P.Suite.SuiteLooks.ApplyToConfig(id, values, suite.globalLook) then return values end
end
local RuleRow = P.RuleRow
function P.RuleRow(pageKey, id, rule, keyFn, sectionId)
    local row = RuleRow(pageKey, id, rule, keyFn, sectionId)
    local spec = P.catalog[id]
    local look = spec and spec.addon == "MSUF_Suite_QualityOfLife" and spec.look
    if not (row and look and rule.key == look.key and row.kind == "dropdown") then return row end
    local base, get, list = row.values, row.get, {}
    row.values = function()
        local suite = SuiteStyleValues(id)
        local choice = suite and rule.choices[suite[rule.key]]
        local first = choice and 1 or 0
        if choice then list[1] = { value = SAME_STYLE, text = Tr("Same as Suite style") .. " (" .. Tr(choice) .. ")" } end
        for index = 1, #base do list[first + index] = base[index] end
        for index = first + #base + 1, #list do list[index] = nil end
        return list
    end
    row.get = function()
        local suite, value = SuiteStyleValues(id), get()
        return suite and value == suite[rule.key] and SAME_STYLE or value
    end
    P.MapDropdown(row, id, rule.key, function(value)
        value = tonumber(value) or rule.default
        if value == SAME_STYLE then return SuiteStyleValues(id) end
        return { [rule.key] = value }, rule.key
    end)
    return row
end

local function HasPlayerTarget()
    local spec = P.catalog.innervateCue
    if not spec or not P.RuleEnabled("innervateCue", spec.rules.targetName, nil, nil, true) then return false end
    local player = UnitIsPlayer("target")
    return P.Suite.Public(player) and player == true
end

local function SelectInnervateTarget()
    if not HasPlayerTarget() then return end
    local name, realm = UnitFullName("target")
    if not P.Suite.PublicText(name) or not P.Suite.Public(realm) then return end
    P.Set("innervateCue", "targetName", realm and realm ~= "" and (name .. "-" .. realm) or name)
end

local function AddInnervateTargetAction(ctx, body, group, sectionId, y, width)
    local button = P.Button(ctx, body, "Use current player target", 16, y, width,
        SelectInnervateTarget, HasPlayerTarget,
        P.Meta(V.GetFeaturePage(group), group.id, "action.target", "action", sectionId))
    local function Sync() button:SetEnabled(HasPlayerTarget()) end
    local function Shown()
        button:RegisterEvent("PLAYER_TARGET_CHANGED")
        Sync()
    end
    button:SetScript("OnEvent", Sync)
    button:HookScript("OnShow", Shown)
    button:HookScript("OnHide", function() button:UnregisterEvent("PLAYER_TARGET_CHANGED") end)
    if button:IsVisible() then Shown() end
    return y - BUTTON_STEP
end

local function AddLoadoutAction(ctx, body, id, sectionId, y, width)
    P.Button(ctx, body, "Show the reminder now", 16, y, width,
        function() if S.LoadoutReminder then S.LoadoutReminder:Test() end end,
        function() return S.Status(id) == "Active" and not P.Combat() end,
        P.Meta(PageFor(id), id, "action.test", "action", sectionId))
    y = y - BUTTON_STEP
    P.Button(ctx, body, "Save current build and loot spec", 16, y, width,
        function() if S.LoadoutReminder then S.LoadoutReminder:SaveCurrent() end end,
        function() return S.Status(id) == "Active" and not P.Combat() end,
        P.Meta(PageFor(id), id, "action.saveCurrent", "action", sectionId))
    y = y - BUTTON_STEP
    P.Button(ctx, body, "Clear saved selection", 16, y, width,
        function() if S.LoadoutReminder then S.LoadoutReminder:ClearSaved() end end,
        function() return S.Status(id) == "Active" and not P.Combat() end,
        P.Meta(PageFor(id), id, "action.clearSaved", "action", sectionId))
    y = y - BUTTON_STEP
    P.Button(ctx, body, "Set required abilities for this dungeon", 16, y, width,
        function()
            local reminder = S.LoadoutReminder
            if not reminder then return end
            local zone, guid, config = reminder:DungeonAbilityContext()
            if not zone then return end
            P.AskText("loadoutDungeonAbilities",
                Tr("Up to six spell names or IDs, separated by commas; 0 clears this dungeon."),
                function(value)
                    if not reminder:SetDungeonAbilities(value, zone, guid, config) then
                        print(Tr("The dungeon ability list could not be saved."))
                    end
                end, 240, 720)
        end,
        function() return S.LoadoutReminder and S.LoadoutReminder:CanSetDungeonAbilities() end,
        P.Meta(PageFor(id), id, "action.dungeonAbilities", "action", sectionId))
    return y - BUTTON_STEP
end


-- The Edit Mode element of each module that has one (spec.editElement).
local EDIT_ELEMENTS = {}
for id, spec in pairs(P.catalog) do
    if spec.editElement then EDIT_ELEMENTS[id] = spec.editElement end
end
-- Edit Mode elements that exist only in one setup: the cursor's global
-- cooldown circle is placed only while it stands on its own.
local EDIT_READY = {
    cursorEffects = function() return P.Get("cursorEffects", "showGCD") and P.Get("cursorEffects", "gcdDetached") end,
}
-- Search lands on each helper's Edit Mode entry (Menu/SearchActions.lua).
P.QualityOfLifeEditElements = EDIT_ELEMENTS

local EDIT_MODE_LINE, EDIT_MODE_BUTTON = "Use Move & resize (top right) to change position.", "Move / resize in Edit Mode"
-- A helper's Edit Mode entry as this host shows it, text and kind (its search row reads it: Menu/SearchActions.lua).
function P.QualityOfLifeEditEntry()
    if P.MoveToolbar() then return EDIT_MODE_LINE, "label" end
    return EDIT_MODE_BUTTON, "button"
end
-- Stands where a helper's Move button stood and keeps that button's search identity (meta).
function V.EditModeLine(body, y, width, meta)
    local line = CreateFrame("Frame", nil, body)
    line:SetPoint("TOPLEFT", body, "TOPLEFT", 16, y)
    local text = P.Text(line, EDIT_MODE_LINE, 0, 0, width, P.T.colors.muted)
    local height = math.max(14, math.ceil(text:GetStringHeight() or 14))
    line:SetSize(width, height)
    P.M.RegisterControlMetadata(line, meta, EDIT_MODE_LINE, "label")
    return y - height - P.T.spacing.md
end

-- The menu's own Edit Mode button (top right) is the way in; a host without it keeps the helper's button.
local function AddEditModeAction(ctx, body, id, sectionId, y, width, element)
    local meta = P.Meta(PageFor(id), id, "action.edit", "action", sectionId)
    if P.MoveToolbar() then return V.EditModeLine(body, y, width, meta) end
    local function Move() P.OpenEditMode(id, element) end
    local function Ready()
        return P.EditModeReady() and S.Status(id) == "Active" and (not EDIT_READY[id] or EDIT_READY[id]())
    end
    P.Button(ctx, body, EDIT_MODE_BUTTON, 16, y, width, Move, Ready, meta)
    return y - ((id == "xpBar" or id == "innervateCue") and BUTTON_STEP - P.T.spacing.xs or BUTTON_STEP)
end

local function FeatureSectionId(group)
    return PAGE .. "_" .. group.id .. "_" .. group.sections[1]
end

-- nil until the host has built the page.
local function SectionResolver(page)
    local entry = P.M.cache and P.M.cache[page]
    return entry and HM.GetMissingSectionResolver(entry)
end

-- Edit Mode uses the same exact feature route as search. A relocated feature
-- must build its destination before its lazy row can be resolved.
function P.Suite.Menu.FocusQualityOfLifeModule(id)
    if P.PlayerAurasPage.Open(id) then return true end
    local group = V.FindFeature(id)
    -- Multi-feature modules such as loot/merchant helpers open the overview.
    if not group then return true end
    local page = V.GetFeaturePage(group)
    if (page ~= PAGE or not SectionResolver(page)) and not P.Suite.Menu.Open(page) then return false end
    local switch = group.switch
    if switch then
        local editor, key = P.QoLOwners.EditorFor(page, id, switch)
        if editor and editor.nav then return editor.nav.Reveal(key) end
    end
    local resolve = SectionResolver(page)
    local section = resolve and resolve(FeatureSectionId(group))
    if not section then return false end
    -- Focus the detail panel itself, after selecting its category.
    local called, opened, focused = P.M.SearchBridge.OpenSearchTarget(page, "", nil, section, {},
        { pageKey = page, sectionId = FeatureSectionId(group) })
    return called == true and opened == true and focused == true
end

local function FeatureRules(group)
    local sections, all = {}, {}
    for _, key in ipairs(group.sections) do
        local source = P.SectionRules(group.id, key)
        local rules = GroupRules(group, source)
        sections[#sections + 1] = { key = key, source = source, rules = rules }
        for _, rule in ipairs(rules) do all[#all + 1] = rule end
    end
    return sections, all
end

local function FeatureKeywords(group, includeAliases)
    local words = { group.title, Tr(group.title), group.categoryTitle, Tr(group.categoryTitle) }
    if includeAliases then
        for _, word in ipairs(group.aliases or {}) do words[#words + 1] = word end
    end
    for _, word in ipairs(group.keywords or {}) do words[#words + 1] = word end
    if group.tabTitle then
        words[#words + 1], words[#words + 2] = group.tabTitle, Tr(group.tabTitle)
    end
    -- Each detail owns its search words; colors route to the feature shortcut.
    if not includeAliases then return words end
    for _, section in ipairs(group.sections) do
        for _, rule in ipairs(P.SectionRules(group.id, section)) do
            if rule.color and not rule.hidden then
                words[#words + 1], words[#words + 2] = rule.label, Tr(rule.label)
            end
        end
    end
    return words
end

local function AddFeatureHelp(details, group, sections)
    local helpText = {}
    for _, section in ipairs(sections) do helpText[#helpText + 1] = P.QoLHelpText(section.key) end
    local title, text = Tr(group.title), table.concat(helpText, "\n\n")
    -- A tooltip that would only repeat the feature's title stays off.
    if text == "" then return end
    local entry = HM.GetSectionEntry(details)
    P.M.AddTooltip(entry and entry.header or details, title, text, { hook = true })
end

local function RuleSearchKind(rule)
    if rule.font or rule.texture or rule.choices then return "dropdown" end
    if type(rule.default) == "boolean" then return "toggle" end
    if type(rule.default) == "number" then return "slider" end
    return "textinput"
end

local function RegisterFeatureRuleSearch(group, sectionId, entries, keywords, prepare)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then
            local rule = entry.rule
            local meta = P.Meta(V.GetFeaturePage(group), group.id, rule.key, "setting", sectionId)
            meta.pageKey, meta.kind = V.GetFeaturePage(group), RuleSearchKind(rule)
            local words = { rule.label, Tr(rule.label) }
            for _, word in ipairs(keywords) do words[#words + 1] = word end
            meta.label, meta.keywords = Tr(rule.label), words
            P.M.RegisterSearchWidget(entry.widget, meta)
            HM.SetSearchTargetPrepare(entry.widget, function()
                if group.reveal(true) == nil then return false end
                if prepare then prepare() end
                return true
            end)
        end
    end
end

local function BuildIndicatorSettings(ctx, details, group, sectionId, width, bottom, keywords, resize, sections, ui)
    local id = group.id
    if id ~= "floatingCombatText" and id ~= "actionTracker" and not (ui and ui.editor) then return bottom end
    local function Register(entries, prepare)
        RegisterFeatureRuleSearch(group, sectionId, entries, keywords, prepare)
    end
    local page = V.GetFeaturePage(group)
    if id == "floatingCombatText" then
        return P.BuildFloatingCombatTextSettings(ctx, details, bottom, width - 32, page, sectionId,
            sections, ui, Register, resize), true
    end
    if id == "actionTracker" then
        bottom = AddEditModeAction(ctx, details, id, sectionId, bottom, width - 32, EDIT_ELEMENTS[id])
        local settingsBottom, select = P.BuildActionTrackerSettings(ctx, details, bottom, width - 32, page, sectionId,
            sections, Register, resize)
        if ui then ui.prepareOpenTarget = function() select("layout") end end
        return settingsBottom, true
    end
    return ui.editor.BuildProperties(ui, details, bottom, width - 32, page, sectionId, Register)
end

local function FeatureColors(ctx, details, group, sectionId, rules)
    local shortcut = P.AttachSectionColors(ctx, details, group.title, group.id, rules)
    if shortcut then
        P.M.RegisterControlMetadata(shortcut,
            P.Meta(V.GetFeaturePage(group), group.id, "action.colors." .. group.switch, "action", sectionId),
            Tr("%s Colors"):format(Tr(group.title)), "button")
    end
    return shortcut
end

-- Movement ability cue: the player's class's movement spells (core CDM.MovementSpells, the Cooldown Manager's
-- Movement group) as switches, two a row, that add or drop their ID in "Movement spell IDs".
local MOVEMENT = "combatMovementCue"
-- The IDs the cue reads: the first eight valid ones (ParseIDs in Combat/CombatMovementCue.lua).
local function MovementSpells()
    local read, count = {}, 0
    for token in (P.Get(MOVEMENT, "spellIDs") or ""):gmatch("%d+") do
        local id = tonumber(token)
        if count < 8 and id > 0 and id < 10000000 and not read[id] then read[id], count = true, count + 1 end
    end
    return read, count
end

local function MovementAllowed()
    local spec = P.catalog[MOVEMENT]
    return spec ~= nil and P.RuleEnabled(MOVEMENT, spec.rules.spellIDs, nil, nil, true) == true
end

local function CanToggleMovementSpell(spell)
    if not MovementAllowed() then return false end
    local read, count = MovementSpells()
    return read[spell] == true or count < 8
end

local function ToggleMovementSpell(spell)
    if not MovementAllowed() then return end
    local kept, found = {}, false
    for token in (P.Get(MOVEMENT, "spellIDs") or ""):gmatch("%d+") do
        if tonumber(token) == spell then found = true else kept[#kept + 1] = token end
    end
    if not found then
        if not CanToggleMovementSpell(spell) then return end
        kept[#kept + 1] = tostring(spell)
    end
    P.Set(MOVEMENT, "spellIDs", table.concat(kept, ", "))
end

local function AddMovementChoices(ctx, details, y, width)
    local _, _, classID = UnitClass("player")
    local spells = P.Suite.CDM.MovementSpells[classID]
    if not spells then return y end
    local title = P.Text(details, "Your class's movement spells", 16, y, width)
    y = y - math.max(16, math.ceil(title:GetStringHeight() or 16)) - 8
    local half, column = math.floor((width - 8) / 2), 0
    for _, spell in ipairs(spells) do
        local name, icon = P.Suite.PublicText(C_Spell.GetSpellName(spell)), C_Spell.GetSpellTexture(spell)
        if name then
            local label = P.Suite.Public(icon) and icon and ("|T" .. icon .. ":16:16|t " .. name) or name
            local button = P.Button(ctx, details, label, 16 + column * (half + 8), y, half,
                function() ToggleMovementSpell(spell) end,
                function() return CanToggleMovementSpell(spell) end)
            -- The columns meet in the middle of the section, also after the menu window is resized.
            button:ClearAllPoints()
            button:SetPoint("TOPLEFT", details, column == 0 and "TOPLEFT" or "TOP", column == 0 and 16 or 4, y)
            button:SetPoint("TOPRIGHT", details, column == 0 and "TOP" or "TOPRIGHT", column == 0 and -4 or -16, y)
            P.M.TrackRefresh(ctx, function() button:SetActive(MovementSpells()[spell] == true) end)
            column = 1 - column
            if column == 0 then y = y - BUTTON_STEP end
        end
    end
    return column == 1 and y - BUTTON_STEP or y
end

-- The settings rows of a feature: its tool actions, the rule grids of its sections, the
-- Edit Mode entry and the feature's own extra buttons. Returns the next y. preview: the feature's preview,
-- whose fields replace the rows of preview.inFields (QoLPreviewFields.lua).
local function SoundGroupLabels(ctx, entries)
    for _, entry in ipairs(entries) do
        local key, label = entry.rule.key, entry.stateLabel
        if label and key:match("^muteGroup%d$") then
            local fallback = Tr(entry.rule.label)
            P.M.TrackRefresh(ctx, function()
                local name = P.Get("soundProfiles", key .. "Name")
                if name and name ~= "" then
                    label:SetText(Tr("Mute %s"):format((name:gsub("|", "||"))))
                else
                    label:SetText(fallback)
                end
            end)
        end
    end
end

local function InstanceHint(frame, y, width)
    local S = P.Suite
    local label = P.Text(frame, "", 16, y, width, P.T.colors.muted)
    local function Update()
        local name, kind, _, _, _, _, _, id = GetInstanceInfo()
        if S.Public(kind) and (kind == "party" or kind == "raid") and S.Finite(id) and id > 0 then
            label:SetText(Tr("Current instance: %s (ID %d)"):format(S.PublicText(name) or "–", id))
        else
            label:SetText(Tr("Enter a dungeon or raid to see its instance ID here."))
        end
    end
    frame:HookScript("OnShow", Update)
    Update()
    return y - 32
end

local function BuildSettingRows(ctx, details, group, sectionId, y, width, sections, keywords, preview)
    y = P.BuildNewToolActions(ctx, details, group.id, sectionId, y, width - 32)
    for _, section in ipairs(sections) do
        if P.QoLLayerSection(group.id, section.key) then break end
        if #sections > 1 and section.source[1] and section.source[1].sectionTitle ~= group.title then
            local subtitle = P.Text(details, section.source[1].sectionTitle, 16, y, width - 32, P.T.colors.text, "editorSection")
            y = y - math.max(14, math.ceil(subtitle:GetStringHeight() or 14)) - 6
        end
        if group.id == "combatLog" and section.key == "log_other" then y = InstanceHint(details, y, width - 32) end
        if #section.rules > 0 then
            local _, entries
            local rules = group.id == "xpBar" and P.XPBarTextOptions.BarRules(section.rules)
                or group.id == "lootRolls" and P.LootRollPreviewProperties.GridRules(section.rules)
                or preview and P.QoLPreviewFields.Without(section.rules, preview.inFields) or section.rules
            local page, built = V.GetFeaturePage(group)
            if page == "suite_tooltips" and group.id == "tooltipDetails" and ctx.suiteWorkspace then
                built = P.RuleRows(page, group.id, rules, nil, sectionId)
                P.BindTooltipDetailPreview(ctx.suiteWorkspace, built.rows)
            end
            if P.QoLColumns.HasPairs(group.id) then
                y, entries = P.QoLColumns.RuleGrid(ctx, details, page, group.id, rules, y, width - 32, sectionId)
            else
                y, entries = P.RuleGrid(ctx, details, page, group.id, rules, y, width - 32, nil, sectionId, nil, built, true)
            end
            if group.id == "soundProfiles" and section.key == "sound_files" then SoundGroupLabels(ctx, entries) end
            RegisterFeatureRuleSearch(group, sectionId, entries, keywords)
        end
        y = y - 12
    end
    if group.id == MOVEMENT then y = AddMovementChoices(ctx, details, y, width - 32) - 4 end
    local element = EDIT_ELEMENTS[group.id]
    if element then y = AddEditModeAction(ctx, details, group.id, sectionId, y, width - 32, element) end
    if group.id == "xpBar" then
        P.Button(ctx, details, "Reset session", 16, y, width - 32,
            function() if S.ResetXPSession then S.ResetXPSession() end end,
            function() return S.Status(group.id) == "Active" end,
            P.Meta(V.GetFeaturePage(group), group.id, "action.resetSession", "action", sectionId))
        y = y - BUTTON_STEP
    elseif group.id == "innervateCue" then
        y = AddInnervateTargetAction(ctx, details, group, sectionId, y, width - 32)
    elseif group.id == "loadoutReminder" then
        y = AddLoadoutAction(ctx, details, group.id, sectionId, y, width - 32)
    end
    return y
end

-- Editors that can share a row with their settings.
local COLUMN_FEATURES = { lootRolls = true, lootWindow = true, cursorEffects = true }

local function BuildRollSettings(ctx, column, group, sectionId, width, y, keywords, section, resize)
    local page = V.GetFeaturePage(group)
    y = P.BuildNewToolActions(ctx, column, group.id, sectionId, y, width - 32)
    local footer = CreateFrame("Frame", nil, column)
    footer:SetWidth(width)
    local footerEnd = AddEditModeAction(ctx, footer, group.id, sectionId, 0, width - 32, EDIT_ELEMENTS[group.id])
    footer:SetHeight(-footerEnd)
    local function PlaceFooter(bottom)
        footer:ClearAllPoints()
        footer:SetPoint("TOPLEFT", column, "TOPLEFT", 0, bottom - 12)
        return bottom - 12 + footerEnd
    end
    local rules = P.LootRollPreviewProperties.GridRules(section.rules)
    local bottom, entries = P.QoLColumns.RuleGrid(ctx, column, page, group.id, rules, y, width - 32, sectionId,
        function(newBottom) resize(PlaceFooter(newBottom)) end)
    RegisterFeatureRuleSearch(group, sectionId, entries, keywords)
    return PlaceFooter(bottom)
end

local function BuildPreviewColumns(ctx, details, group, sectionId, width, keywords, resize, sections)
    local id, page = group.id, V.GetFeaturePage(group)
    return P.QoLColumns.Build(ctx, details, width, resize, {
        stacked = not COLUMN_FEATURES[id],
        preview = function(column, y, columnWidth, stageHeight)
            if id == "cursorEffects" then
                P.Text(column, "Live Preview", 16, y, columnWidth - 32, P.T.colors.accent)
                y = y - 24
            end
            if id == "glimmer" then
                local warning = P.Text(column, "Needs Interact Key on in Blizzard's Controls settings for mouse and keyboard.",
                    16, y, columnWidth - 32, P.T.colors.warning or P.T.colors.accent2)
                y = y - math.max(16, math.ceil(warning:GetStringHeight() or 16)) - 10
            end
            return P.BuildQoLIndicatorPreview(ctx, column, id, columnWidth, y, stageHeight)
        end,
        settings = function(column, y, columnWidth, onResize, ui)
            if id == "lootRolls" and #sections == 1 then
                return BuildRollSettings(ctx, column, group, sectionId, columnWidth, y, keywords, sections[1], onResize)
            end
            local editor = id == "cursorEffects" and P.CursorSettings or ui and ui.editor
            if not (editor and editor.BuildSettings and COLUMN_FEATURES[id]) then
                local bottom, complete = BuildIndicatorSettings(ctx, column, group, sectionId, columnWidth, y, keywords, onResize, sections, ui)
                if complete then return bottom end
                return BuildSettingRows(ctx, column, group, sectionId, bottom, columnWidth, sections, keywords, ui)
            end
            local function Register(entries, prepare)
                RegisterFeatureRuleSearch(group, sectionId, entries, keywords, prepare)
            end
            local function BuildFooter(footer)
                return AddEditModeAction(ctx, footer, id, sectionId, 0, columnWidth - 32, EDIT_ELEMENTS[id])
            end
            return editor.BuildSettings(ui, column, y, columnWidth - 32, page, sectionId, Register, BuildFooter, onResize)
        end,
    })
end

local function BuildFeatureDetails(ctx, details, group, sectionId, width, sections, allRules, keywords, resize)
    if group.id == "navigation" then
        local y, height = P.BuildNavigationDetails(ctx, details, group, sectionId, width, sections, keywords, RegisterFeatureRuleSearch, resize)
        return y, height, FeatureColors(ctx, details, group, sectionId, allRules)
    end
    if not V.HasDetails(group, allRules) then return nil, 0 end
    details._msufSuiteSkipSummary = true
    AddFeatureHelp(details, group, sections)
    local y
    if P.HasQoLIndicatorPreview(group.id) then
        y = BuildPreviewColumns(ctx, details, group, sectionId, width, keywords, resize, sections)
    else
        y = BuildSettingRows(ctx, details, group, sectionId, -18, width, sections, keywords)
    end
    return y, math.max(72, -y + 12), FeatureColors(ctx, details, group, sectionId, allRules)
end

local function FeatureSwitchMeta(group, sectionId)
    return P.Meta(V.GetFeaturePage(group), group.id, group.switch, "setting", sectionId)
end

local function PrepareFeatureSwitch(group)
    return function()
        return group.reveal(true) ~= nil
    end
end

local function BindFeatureSwitch(ctx, group, sectionId, onChanged, toggle, body)
    local meta = FeatureSwitchMeta(group, sectionId)
    local title = group.id == "glimmer" and Tr(group.title) or V.FeatureTitle(group)
    meta.keywords = FeatureKeywords(group, true)
    local function GetEnabled() return GroupEnabled(group) end
    local function SetEnabled(value)
        if P.Combat() then return end
        onChanged(group)
        SetGroupEnabled(group, value == true)
    end
    if body then
        toggle = P.BindSectionSwitch(ctx, body, {
            label = title, displayLabel = Tr("Enable"), get = GetEnabled, set = SetEnabled, meta = meta,
        })
    else
        P.M.BindBoolWidget(ctx, toggle, GetEnabled, SetEnabled, meta)
        toggle:SetChecked(GetEnabled())
    end
    local searchMeta = FeatureSwitchMeta(group, sectionId)
    searchMeta.pageKey, searchMeta.kind = V.GetFeaturePage(group), "toggle"
    searchMeta.label, searchMeta.keywords = title, meta.keywords
    searchMeta.searchPrepareKind, searchMeta.searchPrepareValue = "qolFeatureSwitch", group.id
    searchMeta.prepareExactSearchTarget = PrepareFeatureSwitch(group)
    HM.SetSearchTargetPrepare(toggle, searchMeta.prepareExactSearchTarget)
    P.M.RegisterSearchWidget(toggle, searchMeta)
    P.M.AddTooltip(toggle, Tr(group.title), P.QoLHelpText(group.sections[1]), { hook = true })
    P.M.TrackRefresh(ctx, function() P.W.SetControlEnabled(toggle, not P.Combat()) end)
    return FeatureKeywords(group), toggle
end

V.GroupEnabled, V.SetGroupEnabled = GroupEnabled, SetGroupEnabled
V.FeatureSectionId, V.FeatureRules = FeatureSectionId, FeatureRules
V.BindFeatureSwitch, V.BuildFeatureDetails = BindFeatureSwitch, BuildFeatureDetails
function V.HasDetails(group, rules)
    return #rules > 0 or group.id == "mailTemplates" or group.id == "mailReceipts"
        or group.id == "bonusRollConfirm" or group.id == "manualRolls"
        or EDIT_ELEMENTS[group.id] ~= nil or group.id == "xpBar"
        or group.id == "innervateCue" or group.id == "loadoutReminder" or group.id == "worldQuestTab"
end

local function SectionWords(group)
    local words = FeatureKeywords(group)
    for _, alias in ipairs(group.aliases or {}) do words[#words + 1] = alias end
    return table.concat(words, " ")
end

-- A signpost section has no settings: its hit lands on the QoL section id, which the owner resolvers redirect.
function V.SearchSections(ctx, categories)
    local sections = {}
    for _, category in ipairs(categories) do
        for _, group in ipairs(category.features) do
            local _, rules = FeatureRules(group)
            local switch = P.catalog[group.id].rules[group.switch]
            table.insert(rules, 1, switch)
            sections[#sections + 1] = {
                id = FeatureSectionId(group), title = V.FeatureTitle(group), group = category.id, module = group.id,
                rules = rules, switch = switch, words = SectionWords(group),
                read = function(rule)
                    if rule == switch then return GroupEnabled(group) end
                    return P.Get(group.id, rule.key)
                end,
            }
        end
        if category.id == "interface" then sections[#sections + 1] = P.GraphicsPageSearchSection(ctx, category.id) end
        for _, group in ipairs(category.moved or {}) do
            sections[#sections + 1] = { id = FeatureSectionId(group), title = V.SignpostText(group), group = category.id,
                rules = {}, words = SectionWords(group) }
        end
    end
    return sections
end

local function Build(ctx)
    P.SortQualityOfLifeCategories()
    local builder = P.W.PageBuilder(ctx)
    local categories = V.GetCategories()
    local searched = { unpack(categories) }
    -- The Gameplay category moved whole and has no tab here: the search alone keeps its features as signposts.
    if P.GameplayPage.registered then
        local moved = {}
        for _, group in ipairs(V.GameplayCategory.features) do
            if P.Available(group.id) then moved[#moved + 1] = group end
        end
        searched[#searched + 1] = { features = {}, moved = moved }
    end
    P.PageSearch.Attach(ctx, builder, { title = "Quality of Life", page = PAGE, groups = categories,
        Sections = function() return V.SearchSections(ctx, searched) end })
    V.BuildSelected(ctx, builder, categories, PAGE)
end

P.RegisterPage({ key = PAGE, label = "Quality of Life", title = "Quality of Life", build = Build, notice = P.BuildGraphicsNotice, icon = { 7, 1 },
    nav = "general", navOrder = 1,
    aliases = { "qol", "qualityoflife", "quality_of_life", "actiontracker", "actions", "casts", "merchant",
        "itemlevel", "vault", "lootspec", "loot", "quests", "combatlog", "logging", "comfort",
        "innervate", "whisper", "durability", "repairwarning", "battleres", "brez",
        "combatres", "groupfinder", "keys", "keystone", "bloodlust" } })
