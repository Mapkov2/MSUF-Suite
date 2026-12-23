local _, P = ...
local NS, S, AB = P.NS, P.Suite, P.ActionBars
-- A button the player cannot see needs no key: its bar is switched off
-- (Never) or it lies beyond the bar's button count.
local function Drawn(rec)
    local bar = rec.bar
    return rec.index <= (bar.count or AB.BUTTONS) and NS.ActionBarVisibilityMode(AB.M.config, bar.index) ~= AB.ENUM.VISIBILITY.NEVER
end
function S.ActionKeyAuditRows(onlyIssues)
    local rows = {}
    if not AB.M.active or NS.InCombat() then return rows end
    for _, rec in ipairs(AB.owned) do
        -- Bar 10 has no slots, only saved actions.
        local action, slot = rec.virtualAction, not rec.virtual and rec.button:GetAttribute("action")
        if Drawn(rec) and (action or S.Finite(slot)) and S.PublicText(rec.command) then
            local kind, id, sub
            if action then
                kind, id = action.kind, action.id
            else
                kind, id, sub = GetActionInfo(slot)
            end
            -- Battle pets and equipment sets report a string ID.
            if S.PublicText(kind) and (action or S.Finite(id) or S.PublicText(id)) then
                local first, second = GetBindingKey(rec.command)
                local hasFirst = S.PublicText(first) and first ~= ""
                local hasSecond = S.PublicText(second) and second ~= ""
                local bound = hasFirst or hasSecond
                if not onlyIssues or not bound then
                    local name
                    if kind == "spell" then
                        local info = C_Spell.GetSpellInfo(id)
                        name = S.Public(info) and type(info) == "table" and S.PublicText(info.name)
                    elseif kind == "item" or kind == "toy" then
                        name = S.PublicText(C_Item.GetItemNameByID(id))
                    elseif kind == "macro" and action then
                        name = id
                    elseif kind == "macro" and S.Public(sub) and (sub == "spell" or sub == "item") then
                        -- Such a macro reports its spell or item, not its index.
                        name = S.PublicText(C_ActionBar.GetActionText(slot))
                    elseif kind == "macro" then
                        name = S.PublicText(GetMacroInfo(id))
                    elseif kind == "mount" or kind == "summonmount" then
                        -- Saved actions use the cursor's words, GetActionInfo says summonmount and summonpet.
                        name = S.PublicText(C_MountJournal.GetMountInfoByID(id))
                    elseif kind == "battlepet" or kind == "summonpet" then
                        local _, custom, _, _, _, _, _, species = C_PetJournal.GetPetInfoByPetID(id)
                        name = S.PublicText(custom) or S.PublicText(species)
                    elseif kind == "equipmentset" then
                        name = S.PublicText(id)
                    end
                    name = name or S.Text("Action %d"):format(slot or rec.index)
                    local keys = hasFirst and hasSecond and (first .. ", " .. second) or (hasFirst and first or second)
                    rows[#rows + 1] = { key = "slot:" .. rec.command, unbound = not bound,
                        label = S.Text("%s · %s · Button %d", true):format(name, S.Text(NS.ActionBarTitles[rec.bar.index]), rec.index),
                        detail = bound and S.Text("Bound to %s"):format(keys) or S.Text("No key assigned. This action can still be clicked.") }
                end
            end
        end
    end
    return rows
end
