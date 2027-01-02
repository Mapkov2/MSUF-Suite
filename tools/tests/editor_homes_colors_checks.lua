-- The colors of a homes page (Menu/EditorHomes.lua, EditorHomesList.lua), run by suite_editor_shell_contract.lua on
-- every Suite homes page, client and host:
--   (a) no color is a row of its own on any scope, font variant or picked tile (only palette pages keep color rows);
--   (b) a section with colors shows MSUF's ::: at the right end of its heading, left of its switch or value;
--   (c) its click opens one picker that lists every color of the section a showWhen keeps;
--   (d) a jump to one of them (search, link) opens the section and pulses its :::;
--   (e) while no color of the section can change the ::: is greyed with the reason and opens nothing;
--   (f) a color picked there is one undo step;
--   (g) no tile writes a color, and no button of the page (the preview's strip and tools, the inspector's chips) is a
--       color action: its text never ends in "color" or "colors" (MSUF's core rule, menu_editor_homes_color_dots_smoke);
--   (h) every color behind a ::: is reached on every scope: a jump to it ends on its section's dots and pulses them;
--   (i) the parts list finds the homes that show something without planning their sections.
local c = ...
local P, M, mod, Check, ID = c.P, c.M, c.mod, c.Check, c.ID
local homes, Nav, Registry, List = P.EditorHomes.Of(mod), mod.nav, mod.registry, P.EditorHomesList
if not homes then return end
local ui = Nav.ui or c.ui
local palette = homes.Data().palette
local function IsColor(key)
    local record = Registry.Setting(key)
    local rule = record and not record.editor and mod.rows.Rule(key)
    return record ~= nil and (record.color or rule and rule.color) and true or false
end

------------------------------------------------------------------ (a)
local sections = 0
for _, scope in ipairs(Registry.Scopes()) do
    for _, variant in ipairs({ false, true }) do
        for _, home in ipairs(homes.List()) do
            local focuses = { false }
            for _, part in ipairs(home.picker and homes.PartsOn(home, scope) or {}) do
                if homes.HomeOf(part) == home then focuses[#focuses + 1] = part end
            end
            for _, focus in ipairs(focuses) do
                for _, group in ipairs(homes.Sections(home.panel, scope, variant, focus or nil)) do
                    for _, spec in ipairs(group.plan) do
                        local where = ("%s %s %s/%s: %s"):format(ID, scope, home.key, group.id, tostring(spec.keys[1]))
                        Check(palette or spec.editor ~= "homeColor" and spec.editor ~= "homeSwatches",
                            where .. " is a color row")
                        for _, key in ipairs(spec.editor == "homeTiles" and spec.keys or {}) do
                            Check(not IsColor(key), where .. ": a tile writes the color " .. key)
                        end
                    end
                    if group.dotColors then sections = sections + 1 end
                end
            end
        end
    end
end

-- Page-owned colors share the section picker with its ordinary colors. Their modes remain rows.
local function BehindDots(key, scope, mode)
    local part = Registry.HomeOf(key)
    local home = part and homes.HomeOf(part)
    local group = home and homes.GroupOf(home.panel, key, scope, false, part)
    local dotted, choice = false, not mode
    for _, candidate in ipairs(group and group.dotColors and group.dotColors.keys or {}) do
        if key == candidate then dotted = true end
    end
    for _, spec in ipairs(group and group.plan or {}) do
        for _, candidate in ipairs(spec.keys) do
            if candidate == mode then choice = true end
            Check(candidate ~= key, key .. " still has a row")
        end
    end
    Check(dotted and choice, key .. " lost its section dots or mode " .. tostring(mode))
end
if ID == "dataTexts" then
    for _, suffix in ipairs({ "LabelColor", "ValueColor" }) do
        BehindDots("bar1Slot1" .. suffix, "bar1", "bar1Slot1TextColorMode")
    end
elseif ID == "chat" then
    BehindDots("skin:color.blizzardYellow", "all", "skin:theme.nativeSystemChatColor")
elseif ID == "announcements" then
    local headline
    for _, home in ipairs(homes.List()) do
        if home.key == "headline" then headline = home break end
    end
    local group = headline and homes.GroupOf(headline.panel, "colorStyle", "all", false, Registry.Part("headline"))
    local keys = {}
    for _, key in ipairs(group and group.dotColors and group.dotColors.keys or {}) do keys[key] = true end
    for _, key in ipairs({ "zoneColor", "questColor", "achievementColor", "levelColor", "scenarioColor", "noticeColor" }) do
        Check(keys[key], "announcements headline/Colors is missing " .. key .. " behind its dots")
    end
elseif ID == "nameplates" then
    BehindDots("colors.npc.color.friendly", "friendlyNpc")
    local entry = mod.search.EntryFor("nameplates.nameColorR")
    if P.NameplateFonts.HostTypography() then
        Check(entry and entry.key == "nameplates.nameColorR" and entry == mod.search.EntryFor("nameplates.nameColorB"),
            "custom name color search lands on the mode")
    end
    for _, mode in ipairs({ "nameColorMode", "nameClassColor", "npcNameRed", "nameNpcClassColor" }) do
        for _, channel in ipairs({ "R", "G", "B" }) do BehindDots("nameplates.nameColor" .. channel, "enemy", "nameplates." .. mode) end
    end
end

------------------------------------------------------------------ (b)-(f) on each home's first scope with colors
local W, T = P.W, P.T
local open, flash = W.OpenContextColors, T.PlayNeonFlash
local picked, flashed
W.OpenContextColors = function(_, _, targets) picked = targets end
T.PlayNeonFlash = function(widget) flashed = widget end
local function Press(button) button:GetScript("OnClick")(button, "LeftButton") end
local function Listed(spec, scope)
    local shown = mod.adapter.RowShown
    return not (shown and shown(spec, scope) == false)
end

-- A missing host target must not leave a clickable, empty picker.
if ID == "chat" or ID == "nameplates" then
    local key = ID == "chat" and "skin:color.blizzardYellow" or "colors.npc.color.friendly"
    Check(Nav.Reveal(key, { quiet = true }), key .. " cannot be revealed")
    local _, group = mod.allSettings.Reveal(ui, key, { quiet = true })
    local host, dots = mod.adapter.HostColor, group.header.colorDots
    mod.adapter.HostColor = function() return nil, "Host unavailable." end
    mod.allSettings.Refresh(ui)
    picked = nil
    Press(dots)
    Check(dots.greyed and dots.reason == "Host unavailable." and dots:GetAlpha() < .5 and not picked,
        key .. " has active dots without a target")
    mod.adapter.HostColor = host
    mod.allSettings.Refresh(ui)
    local target = host(key, Registry.Setting(key))
    if target then
        Press(dots)
        Check(not dots.greyed and picked and #picked == 1 and picked[1].settingKey == target.settingKey,
            key .. " is missing from its picker")
    end
end

-- (c): every rule color the section lists has its target (host colors add theirs).
local function Covers(group, scope, where)
    local bySetting, rules = {}, {}
    for _, target in ipairs(picked or {}) do bySetting[target.settingKey or ""] = target end
    for _, spec in ipairs(group.registry.dotColors.specs) do
        for _, key in ipairs(Listed(spec, scope) and not spec.record.color and spec.keys or {}) do
            rules[key] = bySetting["msufsuite." .. ID .. "." .. key]
            Check(rules[key], where .. ": the picker does not list " .. key)
        end
    end
    Check(picked ~= nil, where .. ": the ::: opened no picker")
    return rules
end

-- (f): a rule color written through its picker target is one undo step and Undo brings it back.
local undone = false
local function OneStep(byKey, where)
    for _, target in pairs(byKey) do
        if not undone and target.isEnabled and target.isEnabled() and M.historyUndo then
            undone = true
            local before, steps = { target.get() }, #M.historyUndo
            local r = math.abs(before[1] - 0.25) < 0.1 and 0.75 or 0.25
            target.set(r, 0.5, 0.75)
            Check(#M.historyUndo == steps + 1 and math.abs(select(1, target.get()) - r) < 0.01, where .. ": a color pick is not one undo step")
            -- Put back by a write: the world's MSUF apply after an Undo needs runtime frames this page has not built.
            target.set(unpack(before))
        end
    end
end

-- (e): every color of a rule-only section blocked: greyed, the reason kept for the tooltip, a click opens nothing.
local greyed = false
local function Greyed(group, where)
    for _, spec in ipairs(group.registry.dotColors.specs) do
        if spec.record.color then return end
    end
    greyed = true
    local enabled = P.RuleEnabled
    P.RuleEnabled = function() return false, "Test reason" end
    mod.allSettings.Refresh(ui)
    local dots = group.header.colorDots
    Check(dots.greyed and dots.reason == "Test reason" and dots:GetAlpha() < 0.5, where .. ": a blocked ::: is not greyed with its reason")
    picked = nil
    Press(dots)
    Check(picked == nil, where .. ": a greyed ::: opened the picker")
    P.RuleEnabled = enabled
    mod.allSettings.Refresh(ui)
end

local checked = 0
for _, home in ipairs(homes.List()) do
    local done = false
    for _, scope in ipairs(Registry.Scopes()) do
        local part
        for _, candidate in ipairs(done and {} or homes.PartsOn(home, scope)) do
            if not part and homes.HomeOf(candidate) == home then part = candidate end
        end
        local panel = part and Nav.SelectPart(part.key, { kind = scope, tab = "all" }) and mod.allSettings.Current(ui)
        for _, group in ipairs(panel and panel.part.home == home and panel.order or {}) do
            local colors, header = group.registry.dotColors, group.header
            local key = header.homeKey
            if not group.open and (ID == "bags" and key == "stackSplitter" or ID == "damageMeter" and key == "smoothFill") then
                local toggle, before = header.homeSwitch, P.Get(ID, key)
                if key == "stackSplitter" then
                    local old = ui.inspector.lockedPart
                    mod.allSettings.LockPart(ui, group.plan[1].part)
                    Check(header.homeLocked and group.offCover:IsShown(), "a folded child switch escaped the off cover")
                    Press(toggle)
                    Check(P.Get(ID, key) == before, "locked shortcut wrote a value")
                    mod.allSettings.LockPart(ui, old)
                end
                if toggle.enabled and not header.homeLocked then
                    local steps = #M.historyUndo
                    Press(toggle)
                    Check(not group.open and P.Get(ID, key) ~= before and #M.historyUndo == steps + 1, key .. " did not toggle in one step")
                    Press(toggle)
                    Check(not group.open and P.Get(ID, key) == before, key .. " did not switch back")
                end
            end
            -- A folded boolean value is a shortcut to its own row, never to the whole part.
            if group.style == "fold" and not group.open and not group.registry.switchKey then
                local spec = group.plan[1]
                local key = spec and not spec.editor and not spec.note and spec.keys[1]
                local rule = key and not key:find(".", 1, true) and Listed(spec, scope) and mod.rows.Rule(key)
                if rule and (type(rule.default) == "boolean" and not rule.choices or
                    rule.choices and #rule.choices == 2 and rule.choices[1] == "Off" and rule.choices[2] == "On") then
                    local toggle = header.homeSwitch
                    Check(toggle and toggle:IsShown() and header.homeKey == key and not header.homePart and group.count:GetText() == "",
                        ID .. "/" .. key .. " missing folded switch")
                elseif rule and rule.choices and #rule.choices > 2 then
                    Check(not (header.homeSwitch and header.homeSwitch:IsShown()), key .. " lost a choice")
                end
            end
            if colors then
                done, checked = true, checked + 1
                local where = ("%s %s %s/%s"):format(ID, scope, home.key, group.registry.id)
                local dots, switch = header.colorDots, header.homeSwitch
                -- (b)
                Check(dots and dots:IsVisible(), where .. ": the section with colors shows no :::")
                local point, to = dots:GetPoint(1)
                Check(point == "RIGHT" and (to == header.count or switch and switch:IsShown() and to == switch),
                    where .. ": the ::: is not at the heading's right end")
                -- (c), (f)
                picked = nil
                if not dots.greyed then
                    Press(dots)
                    OneStep(Covers(group, scope, where), where)
                else
                    Check(dots.reason ~= nil, where .. ": a greyed ::: gives no reason")
                end
                -- (d)
                flashed = nil
                Check(Nav.Reveal(colors.keys[1], { kind = scope }), where .. ": a jump to " .. colors.keys[1] .. " failed")
                local shown = mod.allSettings.Current(ui)
                local again = shown and shown.groups[group.registry.id]
                Check(again and flashed == again.header.colorDots, where .. ": a jump to " .. colors.keys[1] .. " does not pulse the :::")
                -- (e)
                if not greyed and again then Greyed(again, where) end
            end
        end
    end
end
-- (h)
local reached = 0
for _, scope in ipairs(Registry.Scopes()) do
    for _, home in ipairs(homes.List()) do
        for _, group in ipairs(homes.Sections(home.panel, scope, mod.rows.SuiteFont())) do
            for _, key in ipairs(group.dotColors and group.dotColors.keys or {}) do
                flashed = nil
                local where = ("%s %s %s/%s %s"):format(ID, scope, home.key, group.id, key)
                Check(Nav.Reveal(key, { kind = scope }), where .. ": the jump failed")
                local shown = mod.allSettings.Current(ui)
                local section = shown and shown.groups[group.id]
                if home.def.headerColors == group.id and #group.plan == 0 then
                    section = ui.inspector.headerPalette
                    if Check(section and section.frame:IsVisible() and section.registry == ui.inspector.colorGroup,
                        where .. ": missing inspector palette") and not section.frame.greyed then
                        picked = nil
                        Press(section.frame)
                        Covers(section, scope, where)
                    end
                end
                if Check(section and flashed == section.header.colorDots, where .. ": the jump does not end on the section's :::") then
                    reached = reached + 1
                end
            end
        end
    end
end

-- (g) a button's text, walked over the editor (the dots and chips carry no text; the menu's own navigation to the
-- Colors page is a link, not a color). A section's header names the section ("Colors" holds its ::: and folds), it is
-- no action: its own subtree is checked.
local function Walk(frame, visit)
    visit(frame)
    for _, child in ipairs({ frame:GetChildren() }) do Walk(child, visit) end
end
Check(not (ui.inspector and ui.inspector.chips and ui.inspector.chips.colors:IsShown()), ID .. ": the inspector shows a :::")
Walk(ui.body, function(frame)
    local text = not frame.count and frame:IsVisible() and frame:GetObjectType() == "Button" and frame.GetText and frame:GetText()
    Check(not (type(text) == "string" and text:lower():find("colou?rs?$")), ID .. ": the button " .. tostring(text) .. " is a color action")
end)

local function ColorGroup(key)
    assert(Nav.Reveal(key, { quiet = true }), key)
    local _, group = mod.allSettings.Reveal(ui, key, { quiet = true })
    return group
end

local cancelCases = {
    skyriding = { "panelColor", "look", 1, 4 },
    buffReminders = { "borderColor", "classStyle", true, false },
    minimap = { "infoClockBoxColor", "infoClockBox", 2, 3 },
}
if cancelCases[ID] then
    local key, mode, original, custom = unpack(cancelCases[ID])
    local state, db = P.S.ModuleState(ID), P.Suite.DB.suite
    if ID == "minimap" then assert(P.Set(ID, "infoClock", true)) end
    assert(P.Set(ID, mode, original))
    local marked = ID == "skyriding" and mode or key
    state.edited = { [marked] = true }
    db.moduleLooks = db.moduleLooks or {}
    db.moduleLooks[ID] = "cleanModern"
    local before = P.Get(ID, key)
    picked = nil
    local group = ColorGroup(key)
    Press(group.header.colorDots)
    local target = assert(Covers(group, Nav.Current(), ID)[key])
    local saved, rgb = target.captureState and target.captureState(), { target.get() }
    target.set(.14, .25, .36)
    assert(P.Get(ID, key) ~= before and P.Get(ID, mode) == custom)
    if saved then target.restoreState(saved) else target.set(unpack(rgb)) end
    Check(P.Get(ID, key) == before and P.Get(ID, mode) == original and db.moduleLooks[ID] == "cleanModern"
        and P.Edited(ID, mode) == (marked == mode) and P.Edited(ID, key) == (marked == key),
        ID .. ": Cancel lost the original color, style or edit marks")
elseif ID == "xpBar" then
    local dots = ColorGroup("customText").header.colorDots
    local function CanPick(look, separate)
        assert(P.SetMany(ID, { look = look, separateTextColor = separate }))
        mod.allSettings.Refresh(ui)
        picked = nil
        Press(dots)
        return picked and picked[1].isEnabled() or false
    end
    Check(not CanPick(1, true) and not CanPick(4, false) and CanPick(4, true),
        "XP text color needs both Custom and separate text color")
elseif ID == "damageMeter" then
    assert(P.SetMany(ID, { headerColor = "123456", titleColor = mod.rows.Rule("titleColor").default, headerAlpha = 55,
        barTexture = "Solid", look = 4 }))
    local reset = ColorGroup("headerColor").header.colorReset
    local shown = reset and reset:IsVisible()
    if shown then Press(reset) end
    mod.allSettings.Refresh(ui)
    Check(shown and not reset:IsShown() and P.Get(ID, "headerColor") == mod.rows.LookValue("headerColor")
        and not P.Edited(ID, "headerColor") and P.Edited(ID, "titleColor") and P.Get(ID, "headerAlpha") == 55
        and P.Get(ID, "barTexture") == "Solid", "the reset beside the dots must reset only changed colors")
end

------------------------------------------------------------------ (i)
-- On fresh homes: the list shows exactly the homes whose sections show something, without planning their sections,
-- and keeps the answer; a plan asks for each setting's row once.
do
    local index, registry, rows = mod.homesIndex, mod.registry, mod.rows
    local rowId, plan, rowIds, plans, planned, twice = registry.RowId, rows.Plan, 0, 0, nil, nil
    registry.RowId = function(record, key, ...)
        rowIds = rowIds + 1
        if planned then
            twice = planned[key] and key or twice
            planned[key] = true
        end
        return rowId(record, key, ...)
    end
    rows.Plan = function(...)
        plans, planned = plans + 1, {}
        return plan(...)
    end
    local function Filled(home, scope, variant)
        if #homes.PartsOn(home, scope) == 0 then return false end
        local switch = home.switch and registry.Part(home.switch)
        if switch and registry.HasScope(switch.applies, scope) and #registry.PresenceFor(switch, scope) > 0 then return true end
        for _, group in ipairs(homes.Sections(home.panel, scope, variant)) do
            if group.id ~= "picker" and (#group.plan > 0 or group.dotColors or group.headed) then return true end
        end
        return false
    end
    local total = { list = { 0, 0 }, sections = { 0, 0 } }
    local function Counted(name, call, ...)
        rowIds, plans, planned = 0, 0, nil
        local result = call(...)
        total[name][1], total[name][2] = total[name][1] + plans, total[name][2] + rowIds
        return result, plans
    end
    for _, scope in ipairs(Registry.Scopes()) do
        for _, variant in ipairs({ false, true }) do
            mod.homesIndex = nil
            for _, home in ipairs(homes.List()) do
                local where = ("%s %s/%s (%s)"):format(ID, scope, home.key, tostring(variant))
                local shows = Counted("list", List.Shows, mod, home, scope, variant)
                Check(not shows or next(home.plans) == nil, where .. ": the list planned a whole home")
                local again, repeated = Counted("list", List.Shows, mod, home, scope, variant)
                Check(again == shows and repeated == 0, where .. ": the list planned a home again")
                Check(shows == Counted("sections", Filled, home, scope, variant), where .. ": the list and the sections disagree")
                homes.Sections(home.panel, scope, variant)
            end
        end
    end
    Check(not twice, ID .. ": a plan asked twice for the row of " .. tostring(twice))
    registry.RowId, rows.Plan, mod.homesIndex = rowId, plan, index
    print(("homes plans %s: list %d plans, %d row ids; sections %d plans, %d row ids"):format(ID, total.list[1], total.list[2],
        total.sections[1], total.sections[2]))
end

W.OpenContextColors, T.PlayNeonFlash = open, flash
Check(checked > 0 or sections == 0 or palette, ID .. ": no section with colors was opened")
print(("ok homes colors %s: %d sections with colors, %d opened, %d colors reached, greyed %s, undo %s"):format(ID, sections,
    checked, reached, tostring(greyed), tostring(undone)))
