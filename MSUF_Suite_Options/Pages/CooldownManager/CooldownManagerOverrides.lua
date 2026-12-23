local _, P = ...
local Page, Tr = P.CDMPage, P.Tr
local Overrides = {}
P.CDMOverrides = Overrides

function Overrides.Entries()
    local data, spec = Page.SpellOverrides(), Page.Spec()
    local personal = spec and data.s and data.s[spec] or {}
    local rows = {}
    for _, entry in ipairs(Page.Entries(Page.selected) or {}) do
        local key = Page.EntryKey(entry)
        local shared, own = data.e[key], personal[key]
        if shared and next(shared) or own and next(own) then
            rows[#rows + 1] = { entry = entry, key = key, shared = shared and next(shared) ~= nil,
                personal = own and next(own) ~= nil }
        end
    end
    return rows
end

function Overrides.Open(anchor)
    if P.Combat() then return end
    local rows = Overrides.Entries()
    if #rows == 0 then return end
    local slot, spec, config = Page.selected, Page.Spec(), P.S.Config(Page.ID)
    P.ContextMenu(anchor, function(_, menu)
        menu:CreateTitle(Tr("Customized spells"))
        menu:SetScrollMode(420)
        for _, row in ipairs(rows) do
            local entry, key = row.entry, row.key
            local scope = row.personal and row.shared and Tr("Shared and this specialization")
                or row.personal and Tr("This specialization") or Tr("All bars and specializations")
            local name = Page.Public(entry.name) and entry.name or key
            menu:CreateButton(Tr("%s - %s"):format(name, scope), function()
                if P.Combat() or not anchor:IsVisible() then return end
                if Page.selected ~= slot or Page.Spec() ~= spec or P.S.Config(Page.ID) ~= config then return end
                Page.spellSpecScope = row.personal == true
                Page.TogglePopover({ key = key, name = name, texture = entry.texture,
                    family = Page.Family(Page.selected), aura = Page.Plain(entry.hasAura) == true, unit = entry.unit, auraHelpful = entry.auraHelpful }, anchor)
            end)
        end
    end)
end

