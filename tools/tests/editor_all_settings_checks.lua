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
local env, P, mod, ui, Check, ID, OpenAll, scopes = ...
local Registry, Nav, AllSettings, Inspector, Rows = mod.registry, mod.nav, mod.allSettings, mod.inspector, mod.rows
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
local function Show(part, scope)
    if not Nav.SelectPart(part.key, { kind = scope, tab = "all" }) then return nil end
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
local function StartState(scope, part, panel, fresh)
    local split, label = Inspector.Split(ui, part, scope), scope .. " " .. part.key
    Check(next(Saved(part)) == nil, label .. ": showing the full list saved a fold")
    for index, group in ipairs(panel.order) do
        local count = SettingRows(scope, group)
        local style = count >= 1 and "fold" or "none"
        if count == 1 then seen.single = seen.single + 1 end
        Check(group.style == style, ("%s %s: %s heading for %d rows"):format(label, group.registry.id, group.style, count))
        if group.style == "fold" then
            Check(group.open == (not split or index == 1), ("%s %s: starts %s"):format(label, group.registry.id,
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
    local same = list ~= nil and header.baseHeight == list.baseHeight and header.hover ~= nil and header:IsMouseEnabled()
    for _, region in ipairs({ { "fold", "LEFT" }, { "title", "LEFT" }, { "count", "RIGHT" } }) do
        local x, y = Anchor(header[region[1]], region[2])
        local lx, ly = Anchor(list and list[region[1]] or header[region[1]], region[2])
        same = same and x ~= nil and x == lx and y == ly
    end
    local line, other = header.line and header.line.colorTexture or {}, list and list.line.colorTexture or {}
    same = same and header.line ~= nil and line[1] == other[1] and line[4] == other[4]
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
local big, one, lone
for _, scope in ipairs(scopes) do
    for _, part in ipairs(Registry.PartsFor(scope)) do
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
                    if SettingRows(scope, group) == 1 then lone = { part = part, scope = scope, id = group.registry.id } break end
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
        if not (spec.note or spec.overlay or spec.checklist) and Shown(spec, scope) and home == part
            and homeGroup == group.registry and record and not record.showWhen then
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
    local paths = {
        { "search", true, function() return SearchOpen(key, scope) end },
        { "Nav.Reveal", true, function() return Nav.Reveal(key, { kind = scope, quiet = true }) end },
        { "RevealGroup", false, function() return AllSettings.RevealGroup(ui, id) ~= nil end },
        { "section link", false, function() return Nav.RevealSection(Rows.SectionId(part, group.registry)) end },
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
        if SettingRows(scope, other) == 1 then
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
print(("all settings sections %s: %d parts (%d big, %d one-page); one-page %s, big %s; reveal paths %s/%s; Shift-click in place %s; "
    .. "%d one-row folding headings; %d dependent rows of %d with a requirement"):format(ID, seen.parts, seen.big, seen.one,
    one and one.part.key or "-", big and big.part.key or "-", tostring(one and one.paths), tostring(big and big.paths),
    tostring(big and big.kept or one and one.kept), seen.single, seen.indented, seen.requires))
return seen
