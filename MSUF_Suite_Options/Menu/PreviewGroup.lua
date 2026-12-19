local _, P = ...
-- The preview kit's group (MSUF_Suite/Core/PreviewKit.lua opts.group) on the menu's previews: Shift-click several
-- elements, then one drag or arrow press moves them all, in one history step. A page gives the regions that join
-- (member), their limits and, where one write is cheaper, its write; this file adds the profile guard, the history
-- step, the hint line above the canvas and the parts list's Shift-click. Nothing here runs until a click.
local Tr = P.Tr
local Group = {}
P.PreviewGroup = Group
Group.HINT = "Shift-click to select multiple elements, then drag them together."

-- The kit's opts.group for module `id`: the page's hooks, a group valid for the profile it was made on, and the
-- members' own writes folded into one history step.
function Group.Options(id, hooks)
    hooks.guard = hooks.guard or function()
        local config = P.S.Config(id)
        return function() return config == P.S.Config(id) end
    end
    hooks.batch = hooks.batch or function(fn)
        return P.WithHistory(Tr("%s settings"):format(Tr(P.catalog[id].title)), "suite:" .. id .. ".multiple", fn, "provider:MSUF_Suite")
    end
    return hooks
end

-- The hint line across the top of a preview's body (the page puts the canvas under it, Minimap), or with `above`
-- one line in a ROW over that frame, the canvas (the page leaves the room).
Group.ROW = 18
function Group.Hint(frame, above)
    local hint = P.T.Font(frame, "GameFontHighlightSmall", Tr(Group.HINT), P.T.colors.text)
    if above then
        hint:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 5, 3)
        hint:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -5, 3)
        hint:SetWordWrap(false)
    else
        hint:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, 0)
        hint:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, 0)
    end
    hint:SetJustifyH("CENTER")
    return hint
end

-- The parts list (Menu/ElementList.lua) on an editor whose adapter finds a part's region in its preview:
-- find(ui, partKey) -> the preview's kit, the region. Shift-click adds or removes the part's element, the row
-- marks a member and names the gesture; a plain row pick ends the group. An adapter's own hook wins.
function Group.List(model, find)
    local function Member(ui, def)
        local kit, region = find(ui, def.key)
        local group = kit and region and kit.opts.group
        return kit, group and group.member(region) or nil
    end
    model.ToggleSelection = model.ToggleSelection or function(ui, def)
        local kit, member = Member(ui, def)
        return member ~= nil and kit:Toggle(member)
    end
    model.IsMarked = model.IsMarked or function(ui, def)
        local kit, member = Member(ui, def)
        return member ~= nil and kit:Grouped(member)
    end
    model.SelectionHelp = model.SelectionHelp or function(ui, def)
        local _, member = Member(ui, def)
        if member then return Tr(Group.HINT) end
    end
    local inspect = model.Inspect
    function model.Inspect(ui, def, show)
        local kit = find(ui, def.key)
        if kit then kit:Ungroup() end
        return inspect(ui, def, show)
    end
end
