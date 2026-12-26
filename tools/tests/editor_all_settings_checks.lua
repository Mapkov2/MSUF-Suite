-- The inspector's full list as MSUF 8.0's sections (Menu/EditorAllSettings.lua) on one editor page, run by
-- suite_editor_shell_contract.lua with the page open:
--   * a group's heading is the parts list's (caret, title, count, rule, hover) with the fold tooltip;
--   * every group of one or more setting rows folds on every part (caret, hover, click, Shift-click), and one of
--     notes only has no heading;
--   * never set, a one-page part's groups start open and a big part's first one only; showing saves nothing and a
--     folded group builds no rows;
--   * a click folds or opens from the shown state; a Shift-click folds or opens every group at once and keeps the
--     clicked heading in place;
--   * the search, Nav.Reveal, RevealGroup, a section link (breadcrumb) and Mark open a folded group;
--   * a row whose registry `requires` names a switch above it in its group sits one step under it, every other row
--     flush; the rows span Basics' edges;
--   * a fold moves with the host's fold (W.PlayLayoutMotion); "Reduce menu motion" or a host without the helper lays
--     it out at once.
-- A homes page (Menu/EditorHomes.lua) runs the same on every listed home's column (a part of the home in focus): its
-- plain sections fold and start folded, its open sections and captions carry a title that does not fold, a section
-- heading has its own caret, title, count and rule (the list has no headings), and a section link or RevealGroup names
-- the setting's old group.
local env, P, mod, ui, Check, ID, OpenAll, scopes = ...
local Registry, Nav, AllSettings, Inspector, Rows = mod.registry, mod.nav, mod.allSettings, mod.inspector, mod.rows
local homes = P.EditorHomes.Of(mod)
local W, M = env.MSUF2.Widgets, P.M
local holder, general = ui.inspector.allHolder, env.MSUF_DB.general
local reduced = general.reduceMotion
-- EditorAllSettings INDENT and SCROLL_ROOM; Basics' rows: x 16, clip width - 26 (EditorInspector, BasicsPanel Build).
local INDENT, ROOM = 12, 10
local TIP = { "Click: fold or open this section", "Shift-click: fold or open all sections" }
local seen = { parts = 0, big = 0, one = 0, single = 0, indented = 0, requires = 0 }

-- Records the calls of a host helper; the helper still runs.
local function Spy(owner, name)
    local real, calls = owner[name], {}
    owner[name] = function(...)
        local call = { ... }
        call.result = real(...)
        calls[#calls + 1] = call
        return call.result
    end
    return calls, function() owner[name] = real end
end
-- A region's anchor `name`: the client replaces an anchor of the same name, this world adds it, so the last one counts.
local function Anchor(region, name)
    for index = region and region:GetNumPoints() or 0, 1, -1 do
        local point, _, _, x, y = region:GetPoint(index)
        if point == name then return x, y end
    end
end
local function Top(frame) return -select(2, Anchor(frame, "TOPLEFT")) end
-- The plays of the full list's fold driver (the host's carets play the same helper).
local function Folded(plays)
    local count = 0
    for _, call in ipairs(plays) do
        if call[1] == (holder.allFold and holder.allFold.driver) then count = count + 1 end
    end
    return count
end
local function Near(a, b) return a ~= nil and b ~= nil and math.abs(a - b) < 0.01 end
local function Click(header) header:Click("LeftButton") end
local function Shift(on) env.IsShiftKeyDown = function() return on end end
local function Saved(part) return AllSettings.State().open[part.key] or {} end
local function Forget(part) AllSettings.State().open[part.key] = nil end
local function Folds(panel)
    local list = {}
    for _, group in ipairs(panel.order) do
        if group.style == "fold" then list[#list + 1] = group end
    end
    return list
end
-- A part that has its own inspector (not a checklist item, not the castbar's shield).
local function Own(part) return not part.checklistParent and not (ID == "nameplates" and part.key == "castShield") end
-- The part a home's column shows for: one of its own parts on the scope (`part` is the home's panel part).
local function Focus(part, scope)
    if not part.home then return part end
    for _, other in ipairs(homes.PartsOn(part.home, scope)) do
        if homes.HomeOf(other) == part.home and Own(other) then return other end
    end
end
local function Show(part, scope)
    local focus = Focus(part, scope)
    if not (focus and Nav.SelectPart(focus.key, { kind = scope, tab = "all" })) then return nil end
    local panel = AllSettings.Current(ui)
    return panel and panel.part == part and panel or nil
end
local function Shown(spec, scope)
    local rowShown = mod.adapter.RowShown
    return not rowShown or rowShown(spec, scope) ~= false
end
local function SettingRows(scope, group)
    local count = 0
    for _, spec in ipairs(group.plan) do
        if not spec.note and Shown(spec, scope) then count = count + 1 end
    end
    return count
end

------------------------------------------------------------------ start state, styles, rows
-- A home's section: an open one or a caption keeps its title style, a plain one folds and starts folded.
local function StartState(scope, part, panel, fresh)
    local split, label = homes ~= nil or Inspector.Split(ui, part, scope), scope .. " " .. part.key
    Check(next(Saved(part)) == nil, label .. ": showing the full list saved a fold")
    for index, group in ipairs(panel.order) do
        local count, section = SettingRows(scope, group), homes and group.registry
        -- A homes section with colors and no rows is its heading and ::: alone; one with its part's switch, heading and switch.
        local titled = section and (section.caption or section.headed or section.dotColors)
        local style = count >= 1 and (section and section.style or "fold") or titled and "title" or "none"
        if count == 1 then seen.single = seen.single + 1 end
        Check(group.style == style, ("%s %s: %s heading for %d rows"):format(label, group.registry.id, group.style, count))
        if group.style == "fold" then
            local expected = not split or index == 1
            if section and section.closed ~= nil then expected = not section.closed end
            Check(group.open == expected, ("%s %s: starts %s"):format(label, group.registry.id,
                group.open and "open" or "folded"))
            Check(group.open or not fresh or next(group.rows) == nil, ("%s %s: a folded group built rows"):format(label,
                group.registry.id))
        end
    end
    return split
end

-- Whether a row's registry `requires` names a switch (an on/off setting) a row above it in its group holds.
local function Needs(group, row)
    local requires = row.spec.record and row.spec.record.requires
    if not requires then return false end
    local above = {}
    for _, other in ipairs(group.shown) do
        if other == row then break end
        for _, key in ipairs(other.keys) do above[key] = true end
    end
    for key in requires:gmatch("([^;=]+)=") do
        local rule = above[key] and Rows.Rule(key)
        if rule and type(rule.default) == "boolean" then return true end
    end
    return false
end

-- Every group open: dependent rows one step in, the rows between Basics' edges, a heading's rule and count ending where
-- the rows' controls end (left of their reset slot).
local function CheckRows(scope, part, panel)
    local clip = holder.clip:GetWidth()
    Check(Anchor(panel.frame, "TOPLEFT") == 0 and panel.width == 16 + math.max(120, clip - 26) and panel.width == clip - ROOM,
        ("%s %s: the full list's rows do not span Basics' edges"):format(scope, part.key))
    for _, group in ipairs(panel.order) do
        Check(Anchor(group.header, "TOPRIGHT") == -Rows.RESET_SLOT, ("%s %s %s: the heading does not end where the rows' "
            .. "controls end"):format(scope, part.key, group.registry.id))
        for _, row in ipairs(group.shown or {}) do
            local want = Needs(group, row) and INDENT or 0
            seen.indented = seen.indented + (want > 0 and 1 or 0)
            seen.requires = seen.requires + (row.spec.record and row.spec.record.requires and 1 or 0)
            Check(Anchor(row.frame, "TOPLEFT") == want and Near(row.frame:GetWidth(), panel.width - want),
                ("%s %s %s: indent %s, expected %d"):format(scope, part.key, row.id, tostring(Anchor(row.frame, "TOPLEFT")), want))
        end
    end
end

------------------------------------------------------------------ the heading
local function ListHeader()
    for _, header in pairs(ui.elementPanel.headers or {}) do
        if header.fold then return header end
    end
end

local function CheckAnatomy(group, tips)
    local header, list = group.header, ListHeader()
    if homes then list = nil end
    local same = (homes or list ~= nil) and header.baseHeight == (list or header).baseHeight and (header.baseHeight or 0) > 0
        and header.hover ~= nil and header:IsMouseEnabled()
    for _, region in ipairs({ { "fold", "LEFT" }, { "title", "LEFT" }, { "count", "RIGHT" } }) do
        local x, y = Anchor(header[region[1]], region[2])
        local lx, ly = Anchor(list and list[region[1]] or header[region[1]], region[2])
        same = same and x ~= nil and x == lx and y == ly
    end
    local line = header.line and header.line.colorTexture or {}
    local other = list and list.line.colorTexture or homes and line or {}
    same = same and header.line ~= nil and (not homes or line[1] ~= nil) and line[1] == other[1] and line[4] == other[4]
        and Anchor(header.line, "BOTTOMLEFT") == Anchor(list and list.line or header.line, "BOTTOMLEFT")
    Check(same, ID .. ": a full-list heading is not drawn as the parts list's")
    local tip = tips[header]
    Check(tip and tip[2] == TIP[1] and tip[3] == TIP[2], ID .. ": a folding heading has no fold tooltip")
end

local function CheckSingleRow(part, group, tipsByHeader)
    CheckAnatomy(group, tipsByHeader)
    local id, was = group.registry.id, group.open
    Click(group.header)
    Check(group.open == not was and Saved(part)[id] == not was, ID .. " " .. part.key .. ": a one-row group did not fold on click")
    Click(group.header)
    Check(group.open == was and Saved(part)[id] == was, ID .. " " .. part.key .. ": a one-row group did not reopen on click")
end

------------------------------------------------------------------ pass 1: every part
local tipCalls, restoreTip = Spy(M, "AddTooltip")
AllSettings.Discard(ui)
-- The parts whose full list shows on a scope: on a homes page every listed home's panel part.
local function Parts(scope)
    if not homes then return Registry.PartsFor(scope) end
    local list = {}
    for _, home in ipairs(homes.List()) do
        if P.EditorHomesList.Shows(mod, home, scope, Rows.SuiteFont()) then list[#list + 1] = home.panel end
    end
    return list
end
local big, one, lone
for _, scope in ipairs(scopes) do
    for _, part in ipairs(Parts(scope)) do
        Forget(part)
        local fresh = holder.panels[part.key] == nil
        local panel = Own(part) and Show(part, scope)
        if panel then
            seen.parts = seen.parts + 1
            local split, folds = StartState(scope, part, panel, fresh), Folds(panel)
            if split and #folds > 1 and not big then big = { part = part, scope = scope } end
            if not split and #folds > 0 and (not one or #folds > 1 and one.folds < 2) then
                one = { part = part, scope = scope, folds = #folds }
            end
            if not lone then
                for _, group in ipairs(panel.order) do
                    if SettingRows(scope, group) == 1 and group.style == "fold" then lone ={ part = part, scope = scope, id = group.registry.id } break end
                end
            end
            seen.big, seen.one = seen.big + (split and 1 or 0), seen.one + (split and 0 or 1)
            OpenAll(part)
            AllSettings.Layout(ui, panel)
            CheckRows(scope, part, panel)
            Forget(part)
        end
    end
end
restoreTip()
local tips = {}
for _, call in ipairs(tipCalls) do tips[call[1]] = call end
Check(seen.parts > 0, ID .. ": no part has a full list")

------------------------------------------------------------------ pass 2: click, reveal, Shift-click, motion
-- The key of a row of `group` that a reveal lands on directly (no overlay, checklist or showWhen detour).
local function RevealKey(part, group, scope)
    for _, spec in ipairs(group.plan) do
        local key = spec.keys[1]
        local home, homeGroup = Registry.HomeOf(key)
        local record = Registry.Setting(key)
        -- A homes page: the setting's section is this one, in the home of its own part.
        local section, at
        if homes and home then section, at = homes.Place(home, key) end
        local opens = homes and home and homes.GroupOfGroup(part, home, homeGroup.id, scope, Rows.SuiteFont(), home)
        local here = homes and section == group.registry.section and at == part.home and homes.HomeOf(home) == at
            and opens and opens.id == group.registry.id or not homes and home == part and homeGroup == group.registry
        if not (spec.note or spec.overlay or spec.checklist) and Shown(spec, scope) and here and record and not record.showWhen then
            return key
        end
    end
end

local function SearchOpen(key, scope)
    for _, entry in ipairs(mod.search.Entries()) do
        if entry.key == key then
            for _, item in ipairs(mod.search.Query(entry.label, scope).settings) do
                if item.key == key then return mod.search.Open(item) end
            end
        end
    end
    return nil
end

-- Each way into a setting or group opens its folded group; the ways to a setting show its row.
local function CheckReveals(target, group)
    local part, scope = target.part, target.scope
    local key, id = RevealKey(part, group, scope), group.registry.id
    if not Check(key ~= nil, ID .. " " .. part.key .. ": no row of " .. id .. " to reveal") then return end
    -- A homes page's links name the setting's old part and group; they open the section that holds it.
    local linkPart, linkGroup = part, group.registry
    if homes then linkPart, linkGroup = Registry.HomeOf(key) end
    local paths = {
        { "search", true, function() return SearchOpen(key, scope) end },
        { "Nav.Reveal", true, function() return Nav.Reveal(key, { kind = scope, quiet = true }) end },
        { "RevealGroup", false, function()
            -- The old group belongs to the part in focus: a homes page brings the setting's part into focus first.
            if homes then Nav.SelectPart(linkPart.key, { kind = scope, tab = "all" }) end
            return AllSettings.RevealGroup(ui, linkGroup.id) ~= nil
        end },
        { "section link", false, function() return Nav.RevealSection(Rows.SectionId(linkPart, linkGroup)) end },
        { "Mark", true, function() AllSettings.Mark(ui, key) return AllSettings.Marked(ui) end },
    }
    for _, path in ipairs(paths) do
        local panel = Show(part, scope)
        local shown = panel and panel.groups[id]
        if shown and shown.open then Click(shown.header) end
        Check(shown and not shown.open, ID .. " " .. part.key .. ": " .. id .. " did not fold")
        local landed = path[3]()
        local now = AllSettings.Current(ui)
        local row = now and now.rowByKey[key]
        target.paths = (target.paths or 0) + (landed ~= nil and 1 or 0)
        Check(landed == nil or landed and now and now.groups[id] and now.groups[id].open and (not path[2] or row
            and row.frame:IsVisible()), ("%s %s: the %s did not open the folded %s"):format(ID, part.key, path[1], id))
    end
    AllSettings.Mark(ui, nil)
end

local function CheckClicks(target, tipsByHeader)
    local part, scope = target.part, target.scope
    Forget(part)
    local panel = Show(part, scope)
    local group = Folds(panel)[1]
    CheckAnatomy(group, tipsByHeader)
    local id, was = group.registry.id, group.open
    Click(group.header)
    Check(group.open == not was and Saved(part)[id] == not was, ID .. " " .. part.key .. ": a click did not fold from the shown state")
    Click(group.header)
    Check(group.open == was and Saved(part)[id] == was, ID .. " " .. part.key .. ": a second click did not undo the first")
    for _, other in ipairs(panel.order) do
        if SettingRows(scope, other) == 1 and other.style == "fold" then
            CheckSingleRow(part, other, tipsByHeader)
        end
    end
end

local function CheckShift(target)
    local part, scope = target.part, target.scope
    general.reduceMotion = nil
    Forget(part)
    local panel = Show(part, scope)
    local folds = Folds(panel)
    local clicked = folds[#folds]
    local plays, restore = Spy(W, "PlayLayoutMotion")
    Shift(true)
    -- One Shift-click folds every group when one is open, the next opens them all with the clicked heading in place.
    for _ = 1, 2 do
        local opening = true
        for _, group in ipairs(folds) do opening = opening and not group.open end
        local at = clicked.top - (holder.offset or 0)
        Click(clicked.header)
        local wrong = {}
        for _, group in ipairs(folds) do
            if group.open ~= opening then wrong[#wrong + 1] = group.registry.id end
        end
        Check(#wrong == 0, ("%s %s: a Shift-click on %s did not %s %s"):format(ID, part.key, clicked.registry.id,
            opening and "open" or "fold", table.concat(wrong, " ")))
        if opening then
            local want = math.max(0, math.min(holder.contentHeight - holder.clip:GetHeight(), clicked.top - at))
            Check(Near(holder.offset, want), ("%s %s: an opening Shift-click moved its heading (offset %s, %s)"):format(ID,
                part.key, tostring(holder.offset), tostring(want)))
            target.kept = target.kept or want > 0
        end
    end
    Check(Folded(plays) == 0, ID .. ": a Shift-click moved a fold")
    Shift(false)
    restore()
    general.reduceMotion = reduced
end

-- A closing then an opening fold with the host's motion; then Reduce menu motion and a host without the helper.
local function CheckMotion(target)
    local part, scope = target.part, target.scope
    general.reduceMotion = nil
    Forget(part)
    local panel = Show(part, scope)
    local group, index = Folds(panel)[1], 0
    for i, other in ipairs(panel.order) do
        if other == group then index = i end
    end
    local after = panel.order[index + 1]
    local plays, restore = Spy(W, "PlayLayoutMotion")
    local from = group.height
    Click(group.header)
    local driver = holder.allFold and holder.allFold.driver
    local moving = driver and driver:GetScript("OnUpdate") ~= nil
    Check(Folded(plays) == 1 and moving, ID .. ": a fold did not play the host's fold")
    if moving then
        Check(Near(group.frame:GetHeight(), from) and group.body:IsShown(),
            ID .. ": a closing fold did not start open")
        driver.channels[1].value = 0.5
        driver.paint(driver)
        local height = from + (group.height - from) * 0.5
        Check(Near(group.frame:GetHeight(), height) and (not after or Near(Top(after.frame), after.top + height - group.height)),
            ID .. ": a moving fold does not carry what follows")
        driver:Stop()
    end
    Check(driver and driver:GetScript("OnUpdate") == nil and Near(group.frame:GetHeight(), group.height) and not group.body:IsShown()
        and (not after or Near(Top(after.frame), after.top)) and Near(holder.contentHeight, panel.height),
        ID .. ": a closed fold does not stand as laid out")
    Click(group.header)
    if driver and driver:GetScript("OnUpdate") then
        local last = group.shown[#group.shown]
        Check(last and not last.frame:IsShown(), ID .. ": an opening fold showed its rows before the edge passed them")
        driver:Stop()
    end
    Check(group.open and group.shown[#group.shown].frame:IsShown(), ID .. ": an opened fold does not show its rows at rest")
    general.reduceMotion = true
    Click(group.header)
    Check(Folded(plays) == 2 and not group.open and Near(group.frame:GetHeight(), group.height),
        ID .. ": Reduce menu motion did not fold at once")
    Click(group.header)
    general.reduceMotion = nil
    -- An older host: no fold helpers and no turning caret.
    local T = env.MSUF2.Theme
    local make, play, visual, turn = W.CreateLayoutMotion, W.PlayLayoutMotion, T.ApplyCollapseVisual, T.ApplyCollapseRotation
    W.CreateLayoutMotion, W.PlayLayoutMotion, T.ApplyCollapseVisual, T.ApplyCollapseRotation = nil, nil, nil, nil
    Click(group.header)
    Check(not group.open and Near(group.frame:GetHeight(), group.height) and not group.body:IsShown(),
        ID .. ": an older host did not fold at once")
    Click(group.header)
    W.CreateLayoutMotion, W.PlayLayoutMotion, T.ApplyCollapseVisual, T.ApplyCollapseRotation = make, play, visual, turn
    restore()
    general.reduceMotion = reduced
end

-- The shown part's first folding group with a row a reveal lands on (a checklist group's rows are the items' switches).
local function Revealable(target)
    for _, group in ipairs(Folds(AllSettings.Current(ui))) do
        if RevealKey(target.part, group, target.scope) then return group end
    end
end

if one then
    CheckClicks(one, tips)
    local group = Revealable(one)
    if group then CheckReveals(one, group) end
    CheckMotion(one)
    if one.folds > 1 then CheckShift(one) end
    Forget(one.part)
end
if big then
    CheckClicks(big, tips)
    local group = Revealable(big)
    if group then CheckReveals(big, group) end
    CheckShift(big)
    Forget(big.part)
end
if lone then
    Forget(lone.part)
    local panel = Show(lone.part, lone.scope)
    local group = panel and panel.groups[lone.id]
    if Check(group ~= nil, ID .. " " .. lone.part.key .. ": missing one-row group " .. lone.id) then
        CheckSingleRow(lone.part, group, tips)
    end
    Forget(lone.part)
end
general.reduceMotion = reduced
Shift(false)

-- A page whose tabs set their own inspector width (Buff Reminders: the tab "Reminders" takes the parts list's room):
-- a second switch to a tab shows the panel the first one built (each width keeps its panels), the counts are printed.
local tabHomes, tabSeen = {}, {}
for _, home in ipairs(homes and homes.List() or {}) do
    local part = home.tab and not tabSeen[home.tab] and homes.PartsOn(home, scopes[1])[1]
    if part then tabSeen[home.tab], tabHomes[#tabHomes + 1] = true, part end
end
if #tabHomes > 1 then
    local function Switch(part)
        Nav.SelectPart(part.key, { kind = scopes[1], tab = "all" })
        Inspector.Refresh(ui)
        return AllSettings.Current(ui), math.floor(ui.inspector:GetWidth() + 0.5)
    end
    Switch(tabHomes[1])
    local first, toWidth = Switch(tabHomes[2])
    local _, fromWidth = Switch(tabHomes[1])
    local frames, ticks, create = 0, 0, env.CreateFrame
    env.CreateFrame = function(...) frames = frames + 1 return create(...) end
    debug.sethook(function() ticks = ticks + 1 end, "", 1000)
    local again = Switch(tabHomes[2])
    debug.sethook()
    env.CreateFrame = create
    print(("tab switch back %s (inspector %d -> %d px): %d k instructions, %d frames built"):format(ID, fromWidth, toWidth, ticks, frames))
    Check(first and again == first, ID .. ": a second switch to a tab rebuilt its All settings panel")
end

-- The inspector's Reset, confirmed, is one undo step, also when its keys belong to two modules (Chat's Messages
-- resets chat and chatComfort, each module in its own history step).
do
    local reset, confirm, changed, with = Rows.Reset, P.Confirm, Inspector.ChangedKeys, P.WithHistory
    local depth, steps = 0, 0
    P.WithHistory = function(...)
        if depth == 0 then steps = steps + 1 end
        depth = depth + 1
        local result = with(...)
        depth = depth - 1
        return result
    end
    Rows.Reset = function()
        P.WithHistory("one", "test:one", function() return true end)
        return P.WithHistory("two", "test:two", function() return true end)
    end
    P.Confirm = function(_, _, yes) yes() end
    Inspector.ChangedKeys = function() return { "resetTest" } end
    ui.inspector.statusReset:GetScript("OnClick")(ui.inspector.statusReset)
    Rows.Reset, P.Confirm, Inspector.ChangedKeys, P.WithHistory = reset, confirm, changed, with
    Check(steps == 1, ("%s: a confirmed Reset over two modules made %d undo steps"):format(ID, steps))
end

-- A search hit on a home's own switch (no row in the column) scrolls its row of the flat homes list into view.
local list = homes and ui.elementPanel
if list and list:IsShown() then
    local scope, target = scopes[1], nil
    if P.ElementList.BuildRest(list) then P.ElementList.Layout(list) end
    for _, row in ipairs(list.rows) do
        local home = row.def.home
        local part = home and home.switch and not row.def.dim and Registry.Part(home.switch)
        local key = part and row.switch and row:IsShown() and Registry.PresenceFor(part, scope)[1]
        -- Only a switch without a row of its own lands on the list (EditorNav Outside); another lands on its row.
        local record = key and Registry.Setting(key)
        key = record and Registry.SwitchOnly(record, key) and key
        if key and (not target or row.listY > target.row.listY) then target = { row = row, key = key } end
    end
    if target and target.row.listY > 60 then
        local width, height = list.clip:GetWidth(), list.clip:GetHeight()
        list.clip:SetSize(width, 60)
        P.ElementList.Scroll(list, 0)
        Nav.Reveal(target.key, { kind = scope })
        local offset, row = list.offset or 0, target.row
        Check(not list:IsShown() or row.listY >= offset - 0.5 and row.listY + row:GetHeight() <= offset + 60.5,
            ("%s: a search hit on %s left its list row out of view (row at %d, view %d..%d)"):format(ID, target.key,
            row.listY, offset, offset + 60))
        list.clip:SetSize(width, height)
    end
    -- A jump to a list switch that the typed filter hides clears the filter; a mere section jump keeps it.
    for _, row in ipairs(list.find and list.rows or {}) do
        local home = row.def.home
        local part = home and home.switch and not home.picker and not row.def.dim and Registry.Part(home.switch)
        local key = part and row.switch and row:IsShown() and list.model.Presence(ui, row.def)
        local record = key and Registry.Setting(key)
        if record and Registry.SwitchOnly(record, key) and row.switch:IsVisible() then
            local box = list.find.box
            box:SetText("zzqx")
            box:GetScript("OnTextChanged")(box, true)
            assert(list.query == "zzqx" and not row:IsShown(), "the typed filter hides no row")
            Nav.Reveal(key, { kind = scope, quiet = true, sectionOnly = true })
            Check(list.query == "zzqx", ("%s: a section jump to %s dropped the typed filter"):format(ID, key))
            Nav.Reveal(key, { kind = scope, quiet = true })
            Check(list.query == nil and row.switch:IsVisible(),
                ("%s: a search hit on %s leaves its switch hidden by the filter"):format(ID, key))
            break
        end
    end
end

-- The parts list's All | On: the chosen part's text keeps 4.5:1 on its fill, also under a white accent (custom ffffff).
local filterList = ui.elementPanel
if filterList and filterList.filterButtons then
    local colors = P.T.colors
    local accent = colors.accent
    colors.accent = { 1, 1, 1, 1 }
    local chosen = filterList.onlyOn and filterList.filterOn or filterList.filterAll
    chosen:Click("LeftButton")
    colors.accent = accent
    local function Luminance(c)
        local sum = 0
        for index, weight in ipairs({ 0.2126, 0.7152, 0.0722 }) do
            local v = c[index]
            sum = sum + weight * (v <= 0.03928 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4)
        end
        return sum
    end
    local a, b = Luminance(chosen.fill.colorTexture), Luminance(chosen.text.textColor)
    local ratio = (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
    Check(ratio >= 4.5, ("%s: the chosen All | On part's text is %.2f:1 on its fill under a white accent"):format(ID, ratio))
    chosen:Click("LeftButton")
end

-- A home of several parts with their own switches (Chat's Filters: Spam and Crafting chat): one part off locks only its
-- own sections; the column stays live for the home's other parts (only the module or the home's own switch covers it).
for _, home in ipairs(homes and homes.List() or {}) do
    local scope, parts = scopes[1], {}
    for _, part in ipairs(home.picker and {} or homes.PartsOn(home, scope)) do
        if homes.HomeOf(part) == home and part.key ~= home.switch and #Registry.PresenceFor(part, scope) > 0 then
            parts[#parts + 1] = part
        end
    end
    if #parts > 1 and Nav.SelectPart(parts[1].key, { kind = scope, tab = "all" }) then
        local _, wasOn = Rows.Presence(parts[1], scope)
        Rows.SetPresence(parts[1], scope, false)
        Inspector.Refresh(ui, true)
        Check(not ui.inspector.offCover:IsShown() and holder:GetAlpha() == 1, ("%s %s: %s off covers the whole column"):format(ID,
            home.key, parts[1].key))
        -- The sections that hold rows of the home's other parts only.
        for _, group in ipairs(AllSettings.Current(ui).order) do
            local own, others = false, false
            for _, spec in ipairs(group.plan) do
                if spec.part == parts[1] then own = true elseif spec.part and not spec.note then others = true end
            end
            Check(own or not others or not (group.offCover and group.offCover:IsShown()) and group.frame:GetAlpha() == 1,
                ("%s %s: %s off locks the section %s of another part"):format(ID, home.key, parts[1].key, group.registry.id))
        end
        Rows.SetPresence(parts[1], scope, wasOn == true)
        Inspector.Refresh(ui, true)
    end
end

-- A picker home: a pick or a search hit on a tile far down the grid scrolls the tile into view, and a switch hit
-- pulses the tile's own switch (the parts list does not carry it).
local function Tiles(scope)
    local group = AllSettings.Current(ui) and AllSettings.Current(ui).groups.picker
    local row, tiles = group and group.shown and group.shown[1], {}
    for _, widget in ipairs(row and row.widgets or {}) do
        if widget.part and widget.tick then tiles[#tiles + 1] = widget end
    end
    return tiles, group, row
end
for _, home in ipairs(homes and homes.List() or {}) do
    local scope = scopes[1]
    local first = home.picker and homes.PartsOn(home, scope)[1]
    if first and Nav.SelectPart(first.key, { kind = scope, tab = "all" }) then
        local tiles = Tiles(scope)
        local last = tiles[#tiles]
        local clipWidth, clipHeight = holder.clip:GetWidth(), holder.clip:GetHeight()
        holder.clip:SetSize(clipWidth, 120)
        local function InView(label)
            local _, group, row = Tiles(scope)
            local top = group and row and group.top + group.bodyTop + row.top - select(5, last:GetPoint(1))
            Check(top and top >= (holder.offset or 0) - 0.5 and top + last:GetHeight() <= (holder.offset or 0) + 120.5,
                ("%s %s: %s %s leaves its tile out of view (tile at %s, view %d..%d)"):format(ID, home.key, label,
                last.part.key, tostring(top), holder.offset or 0, (holder.offset or 0) + 120))
        end
        if last and last.part ~= first then
            P.BasicsPanel.Scroll(holder, 0)
            Nav.SelectPart(last.part.key, { kind = scope, tab = "all", view = true })
            InView("a pick of")
            local presence = Registry.PresenceFor(last.part, scope)[1]
            if presence and last.tick:IsShown() then
                Nav.SelectPart(first.key, { kind = scope, tab = "all" })
                P.BasicsPanel.Scroll(holder, 0)
                local flashes, restoreFlash = Spy(P.EditorChips, "FlashWidget")
                Nav.Reveal(presence, { kind = scope })
                restoreFlash()
                InView("a search hit on the switch of")
                Check(flashes[1] and flashes[1][1] == Tiles(scope)[#tiles].tick,
                    ("%s %s: a search hit on %s's switch did not pulse its tile's switch"):format(ID, home.key, last.part.key))
            end
        end
        holder.clip:SetSize(clipWidth, clipHeight)
    end
end
print(("all settings sections %s: %d parts (%d big, %d one-page); one-page %s, big %s; reveal paths %s/%s; Shift-click in place %s; "
    .. "%d one-row folding headings; %d dependent rows of %d with a requirement"):format(ID, seen.parts, seen.big, seen.one,
    one and one.part.key or "-", big and big.part.key or "-", tostring(one and one.paths), tostring(big and big.paths),
    tostring(big and big.kept or one and one.kept), seen.single, seen.indented, seen.requires))
return seen
