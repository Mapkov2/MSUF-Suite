-- Keyboard focus stays in the Suite's styled list. The selection mark
-- belongs to the setting and only a row's normal click can change it.
local _, Private = ...
local NS = Private.NS
local Keys = {}
Private.ContextMenuKeys = Keys

function Keys.Clear(panel)
    local row = panel.keyRow
    if row then
        panel.keyRow, panel.keyIndex = nil, nil
        row.highlight:SetDrawLayer("HIGHLIGHT")
        row:GetScript("OnLeave")(row)
    end
end

local function Focus(panel, index)
    local row = panel.rows[index]
    if not (row and row.entry and row:IsEnabled()) then return end
    Keys.Clear(panel)
    panel.keyRow, panel.keyIndex = row, index
    local scroll = panel.scroll
    local offset, height = scroll:GetVerticalScroll(), row:GetHeight()
    local top = (index - 1) * height
    if top < offset then
        scroll:SetVerticalScroll(top)
    elseif top + height > offset + scroll:GetHeight() then
        scroll:SetVerticalScroll(top + height - scroll:GetHeight())
    end
    row.highlight:SetDrawLayer("ARTWORK")
    row:GetScript("OnEnter")(row)
end

local function Start(panel, count)
    if panel.keyIndex then return panel.keyIndex end
    for i = 1, count do
        local row = panel.rows[i]
        if row:IsEnabled() and row.mark:IsShown() then return i end
    end
end

local function Move(panel, key)
    local count = #panel.entries
    local back = key == "UP" or key == "END" or (key == "TAB" and IsShiftKeyDown())
    local index = Start(panel, count)
    if key == "HOME" or key == "END" or not index then index = back and count + 1 or 0 end
    for _ = 1, count do
        index = index + (back and -1 or 1)
        if index < 1 or index > count then index = back and count or 1 end
        if panel.rows[index]:IsEnabled() then return Focus(panel, index) end
    end
end

local function Same(a, b)
    return a and b and a.kind == b.kind and not NS.IsSecret(a.text)
        and not NS.IsSecret(b.text) and a.text == b.text
end

-- Refresh builds new elements. Only follow the same path through enabled
-- branches, so removing one cannot arm a similarly named action elsewhere.
function Keys.RestoreBranch(previous, root, enabled)
    if not (previous and previous.parent) then return root end
    local parent = Keys.RestoreBranch(previous.parent, root, enabled)
    if not parent then return end
    for i, old in ipairs(previous.parent.children) do
        if old == previous then
            local fresh = parent.children[i]
            if not Same(fresh, old) or #fresh.children == 0 or not enabled(fresh) then return end
            fresh.parent = parent
            return fresh
        end
    end
end

local function Activate(panel, key)
    local row = panel.keyRow
    if key == "LEFT" then
        if not (panel.branch and panel.branch.parent) then return end
        row = panel.rows[1]
    end
    if not (row and row.entry and row:IsEnabled()) then return end
    local element = row.entry.element
    if key == "RIGHT" and not (element and #element.children > 0) then return end
    local entries, owner, index = panel.entries, panel.owner, panel.keyIndex
    local previous = panel.branch
    local branch = row.entry.back and previous
    Keys.Clear(panel)
    row:Click("LeftButton")
    if not panel:IsShown() or panel.owner ~= owner or panel.entries == entries then return end
    -- Back returns to the opener. A checkbox that rebuilt the same list
    -- keeps its place, even when it was below the first screen.
    if branch then
        for i, entry in ipairs(panel.entries) do
            if entry.element == branch then return Focus(panel, i) end
        end
    elseif element and #element.children == 0 then
        if previous.parent and not panel.branch.parent then return end
        local entry = panel.entries[index]
        if entry and Same(entry.element, element) and panel.rows[index]:IsEnabled() then return Focus(panel, index) end
        return
    end
    Move(panel, "HOME")
end

local function KeyDown(panel, key)
    -- Propagation is restricted in combat; giving the keyboard up is not.
    if NS.InCombat() then return panel:EnableKeyboard(false) end
    if not panel.entries then return end
    local focus, known = NS.PreviewKit.KeyboardFocus()
    if not known or (focus and focus:IsObjectType("EditBox")) then
        panel:SetPropagateKeyboardInput(true)
        return
    end
    local move = key == "UP" or key == "DOWN" or key == "TAB" or key == "HOME" or key == "END"
    local pick = key == "ENTER" or key == "SPACE" or key == "LEFT" or key == "RIGHT"
    panel:SetPropagateKeyboardInput(not (move or pick or key == "ESCAPE"))
    if move then
        Move(panel, key)
    elseif pick then
        Activate(panel, key)
    elseif key == "ESCAPE" then
        if panel.branch and panel.branch.parent then
            Activate(panel, "LEFT")
        else
            panel:Hide()
        end
    end
end

function Keys.Bind(panel, pad)
    if pad or NS.InCombat() then
        if panel:GetScript("OnKeyDown") == KeyDown then panel:EnableKeyboard(false) end
        return
    end
    panel:SetScript("OnKeyDown", KeyDown)
    panel:EnableKeyboard(true)
    -- A menu that a picked row opens leaves the key which picked the row to KeyDown.
    if not panel.picking then panel:SetPropagateKeyboardInput(true) end
end
