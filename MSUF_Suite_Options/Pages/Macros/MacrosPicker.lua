local _, P = ...
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Page = P.MacroPage
local PAGE_SIZE = 10

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, NS = P.MacroPage, P.MacroPage.helpers, P.Suite

    local function PrimarySpell(document)
        for _, step in ipairs(document.steps) do
            if step.command == "cast" then
                for _, branch in ipairs(step.branches) do
                    if not branch.useFirst and branch.value:find("%S") then return branch.value end
                end
            elseif step.command == "castsequence" then
                local value = step.sequence[1]
                if value and value:find("%S") then return value end
            end
        end
    end

    local function SpellIcon(spell)
        local icon = C_Spell.GetSpellTexture(tonumber(spell) or spell)
        if NS.Public(icon) and type(icon) == "number" and icon > 0 then return icon end
    end

    function Helpers.DisplayIcon(document)
        if document.icon ~= Page.AUTO_ICON or document.mode ~= "rules" then return document.icon end
        local spell = PrimarySpell(document)
        if not spell then return Page.AUTO_ICON end
        spell = spell:match("^%s*!?%s*(.-)%s*$")
        local icon = SpellIcon(spell)
        if not icon and NS.Client.isForever then
            local unranked = spell:match("^(.-)%s*%([^()]+%)$")
            if unranked then icon = SpellIcon(unranked) end
        end
        return icon or Page.AUTO_ICON
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, NS = P.MacroPage, P.MacroPage.helpers, P.Suite
    local Public = NS.Public
    Helpers.Add = function(list, seen, name, value, icon, spellName)
        if not Public(name) or type(name) ~= "string" or name == "" or seen[value] then return end
        seen[value] = true
        list[#list + 1] = { name = name, value = value, icon = Public(icon) and icon or 134400, spellName = spellName }
    end

    Helpers.BookSpell = function(index, bank, learned)
        local info = C_SpellBook.GetSpellBookItemInfo(index, bank)
        if not Public(info) or type(info) ~= "table" then return end
        local id = info.spellID
        if not Public(id) or type(id) ~= "number" then return end
        if learned then
            local kind, offSpec = info.itemType, info.isOffSpec
            if not Public(kind) or kind ~= Enum.SpellBookItemType.Spell or not Public(offSpec) or offSpec then return end
        end
        local passive = C_SpellBook.IsSpellBookItemPassive(index, bank)
        if Public(passive) and not passive then return info, id end
    end

    Helpers.SpellText = function(info, id, withRank)
        local data = C_Spell.GetSpellInfo(id)
        if not Public(data) or type(data) ~= "table" then return end
        local name, icon = data.name, data.iconID
        if not Public(name) or type(name) ~= "string" or name == "" then return end
        if not Public(icon) then icon = nil end
        local rank
        if withRank and NS.Client.isForever then
            local subtext = info.subName
            if not Public(subtext) or subtext == nil or subtext == "" then subtext = C_Spell.GetSpellSubtext(id) end
            if Public(subtext) and type(subtext) == "string" and subtext ~= "" then rank = subtext end
        end
        return name, icon, rank
    end

    Helpers.RankedName = function(name, rank)
        return name .. "(" .. rank .. ")"
    end

    local function CursorSpell()
        -- Blizzard's spell cursor payload ends with the spell ID, including the selected rank.
        local kind, _, _, spellID = GetCursorInfo()
        if not Public(kind) or kind ~= "spell" or not Public(spellID) or type(spellID) ~= "number" then return end
        local slot, bank = C_SpellBook.FindSpellBookSlotForSpell(spellID, true, false)
        if not Public(slot) or type(slot) ~= "number" or not Public(bank) or type(bank) ~= "number" then return end
        local info, id = Helpers.BookSpell(slot, bank, true)
        if not info then return end
        local base = info.actionID
        if id ~= spellID and (not Public(base) or base ~= spellID) then return end
        local name, icon, rank = Helpers.SpellText(info, id, true)
        if name then return rank and Helpers.RankedName(name, rank) or name, icon, name end
    end

    function Page.SpellDrop(ui, control, callback)
        if not callback then
            control:SetScript("OnReceiveDrag", nil)
            return
        end
        local function Receive()
            if not Page.Active(ui) or not control:IsVisible() then return end
            local value, icon, name = CursorSpell()
            if not value then return end
            ClearCursor()
            callback(value, icon, name)
        end
        control:SetScript("OnReceiveDrag", Receive)
        return Receive
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Helpers, Public = P.MacroPage.helpers, P.Suite.Public
    Helpers.Spell = function(list, seen, index, bank, ids, learned)
        local info, id = Helpers.BookSpell(index, bank, learned)
        if not info then return end
        local name, icon, rank = Helpers.SpellText(info, id, not ids)
        if not name then return end
        Helpers.Add(list, seen, name, ids and id or name, icon, name)
        if rank then Helpers.Add(list, seen, name .. " (" .. rank .. ")", Helpers.RankedName(name, rank), icon, name) end
    end

    Helpers.Spells = function(list, seen, pet, ids, learned)
        if pet then
            local count = C_SpellBook.HasPetSpells()
            if Public(count) and type(count) == "number" then
                for index = 1, math.min(count, 1000) do
                    Helpers.Spell(list, seen, index, Enum.SpellBookSpellBank.Pet, ids, learned)
                end
            end
            return
        end
        local bank = Enum.SpellBookSpellBank.Player
        for skill = 1, C_SpellBook.GetNumSpellBookSkillLines() do
            local line = C_SpellBook.GetSpellBookSkillLineInfo(skill)
            if Public(line) and type(line) == "table" then
                local offset, count = line.itemIndexOffset, line.numSpellBookItems
                if Public(offset) and Public(count) and type(offset) == "number" and type(count) == "number" then
                    for index = offset + 1, math.min(offset + count, offset + 1000) do
                        Helpers.Spell(list, seen, index, bank, ids, learned)
                    end
                end
            end
        end
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, T, Tr, NS = P.MacroPage, P.MacroPage.helpers, P.T, P.Tr, P.Suite
    local Public = NS.Public
    Helpers.Items = function(list, seen, ids)
        for bag = 0, 5 do
            local count = C_Container.GetContainerNumSlots(bag)
            if Public(count) and type(count) == "number" then
                for slot = 1, count do
                    local info = C_Container.GetContainerItemInfo(bag, slot)
                    if Public(info) and type(info) == "table" then
                        local id = info.itemID
                        if Public(id) and type(id) == "number" then
                            local name = C_Item.GetItemNameByID(id)
                            Helpers.Add(list, seen, name, ids and id or "item:" .. id, info.iconFileID)
                        end
                    end
                end
            end
        end
    end

    Helpers.Filter = function(frame)
        local query = frame.search:GetText():lower()
        local filtered = {}
        for _, item in ipairs(frame.items) do
            if item.name:lower():find(query, 1, true) then filtered[#filtered + 1] = item end
        end
        frame.filtered = filtered
        local maxPage = math.max(1, math.ceil(#filtered / PAGE_SIZE))
        frame.page = math.min(frame.page, maxPage)
        for i, button in ipairs(frame.rows) do
            local item = filtered[(frame.page - 1) * PAGE_SIZE + i]
            button.item = item
            button:SetShown(item ~= nil)
            local create = frame.createButtons[i]
            create:SetShown(item ~= nil and frame.create ~= nil)
            if item then
                P.SetButtonText(button, item.name)
                button.icon:SetTexture(item.icon)
            end
        end
        frame.previous:SetEnabled(frame.page > 1)
        frame.next:SetEnabled(frame.page < maxPage)
        frame.count:SetFormattedText(Tr("Page %d / %d"), frame.page, maxPage)
    end

    Helpers.Action = function(frame, text, x, y, width, fn)
        local button = T.Button(frame, text, width, 26, { history = false, noSearch = true })
        button:SetPoint("TOPLEFT", x, y)
        button:SetScript("OnClick", function() if frame:IsVisible() and not P.Combat() then fn() end end)
        return button
    end

end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, T, Tr = P.MacroPage, P.MacroPage.helpers, P.T, P.Tr
    local function Choose(frame, index, callback)
        local item = frame.rows[index].item
        if not item or not callback then return end
        frame:Hide()
        callback(item.value, item.icon, item.spellName)
    end

    Helpers.Picker = function()
        if Page.picker then return Page.picker end
        local frame = P.MenuPopupPanel(420, 415)
        Page.picker = frame
        frame.rows, frame.createButtons = {}, {}
        frame.title = P.Text(frame, "Choose a spell or item", 14, -13, 325, T.colors.text, "editorSection")
        Helpers.Action(frame, "Close", 350, -10, 58, function() frame:Hide() end)
        frame.search = PixelLayoutRegion(CreateFrame("EditBox", nil, frame, "InputBoxTemplate"))
        frame.search:SetPoint("TOPLEFT", 18, -43)
        frame.search:SetSize(384, 25)
        frame.search:SetAutoFocus(false)
        frame.search:SetMaxLetters(80)
        frame.search:SetFontObject("GameFontHighlightSmall")
        T.SkinEditBox(frame.search)
        frame.search:SetScript("OnTextChanged", function()
            if not frame:IsVisible() or P.Combat() then return end
            frame.page = 1
            Helpers.Filter(frame)
        end)
        frame.search:SetScript("OnEscapePressed", function() frame:Hide() end)
        frame:HookScript("OnHide", function()
            frame.pick, frame.create, frame.anchor = nil, nil, nil
        end)
        for i = 1, PAGE_SIZE do
            local y = -77 - (i - 1) * 28
            local button = Helpers.Action(frame, "", 14, y, 390, function() Choose(frame, i, frame.pick) end)
            frame.createButtons[i] = Helpers.Action(frame, "Add to WoW macros", 246, y, 158, function()
                Choose(frame, i, frame.create)
            end)
            button.icon = button:CreateTexture(nil, "ARTWORK")
            button.icon:SetSize(20, 20)
            button.icon:SetPoint("RIGHT", -6, 0)
            frame.rows[i] = button
        end
        frame.previous = Helpers.Action(frame, "Previous", 14, -369, 86, function() frame.page = frame.page - 1 Helpers.Filter(frame) end)
        frame.next = Helpers.Action(frame, "Next", 320, -369, 84, function() frame.page = frame.page + 1 Helpers.Filter(frame) end)
        frame.count = P.Text(frame, "", 142, -375, 136, T.colors.muted)
        frame:Hide()
        return frame
    end
end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers = P.MacroPage, P.MacroPage.helpers
    function Helpers.OpenPicker(anchor, title, items, callback, create)
        local ui, document = Page.ui, Page.document
        if not Page.Active(ui) then return end
        local frame = Helpers.Picker()
        frame:Hide()
        local function Guard(action)
            return function(...)
                if Page.Active(ui) and Page.document == document then action(...) end
            end
        end
        frame.anchor, frame.page = anchor, 1
        frame.pick, frame.create = Guard(callback), create and Guard(create)
        P.SetTranslatedText(frame.title, P.Tr(title))
        for _, row in ipairs(frame.rows) do row:SetWidth(create and 224 or 390) end
        frame.items = items
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
        frame.search:SetText("")
        frame:Show()
        Helpers.Filter(frame)
        frame.search:SetFocus()
    end

    function Page.Pick(anchor, kind, callback, create)
        if not Page.Active(Page.ui) then return end
        local items = {}
        local seen = {}
        if kind == "spell" or kind == "spellID" or kind == "any" then
            Helpers.Spells(items, seen, false, kind == "spellID", create ~= nil)
        end
        if kind == "pet" or kind == "any" then Helpers.Spells(items, seen, true) end
        if kind == "item" or kind == "itemID" or kind == "any" then Helpers.Items(items, seen, kind == "itemID") end
        table.sort(items, function(a, b) return a.name < b.name end)
        Helpers.OpenPicker(anchor, create and "From spellbook" or "Choose a spell or item", items, callback, create)
    end

end

Page.initializers[#Page.initializers + 1] = function()
    local Page, Helpers, NS = P.MacroPage, P.MacroPage.helpers, P.Suite

    local function SpellName(value, items)
        local id = tonumber(value)
        if id then
            local data = C_Spell.GetSpellInfo(id)
            if not NS.Public(data) or type(data) ~= "table" or not NS.Public(data.name) then return end
            value = data.name
        end
        if type(value) ~= "string" then return end
        value = value:lower()
        for _, item in ipairs(items) do
            if item.value:lower() == value or item.spellName:lower() == value then return item.spellName end
        end
        local name = value:match("^(.-)%s*%([^()]+%)$")
        if name then
            for _, item in ipairs(items) do
                if item.spellName:lower() == name then return item.spellName end
            end
        end
    end

    function Page.PickRank(anchor, kind, value, callback)
        if not Page.Active(Page.ui) or not NS.Client.isForever then return end
        local spell = value:match("^%s*(.-)%s*$")
        local prefix = spell:sub(1, 1) == "!" and "!" or ""
        spell = spell:sub(#prefix + 1):match("^%s*(.-)%s*$")
        local items, seen = {}, {}
        -- Lower ranks remain in the book data when Blizzard's ShowAllSpellRanks filter hides them.
        if kind ~= "pet" then Helpers.Spells(items, seen, false, false, true) end
        if kind == "pet" or kind == "any" then Helpers.Spells(items, seen, true, false, true) end
        local name = SpellName(spell, items)
        local ranks = {}
        for _, item in ipairs(items) do
            if item.spellName == name then
                if item.value == name then
                    table.insert(ranks, 1, { name = P.Tr("Highest rank (automatic)"), value = prefix .. name,
                        icon = item.icon, spellName = name })
                else
                    ranks[#ranks + 1] = { name = item.name, value = prefix .. item.value,
                        icon = item.icon, spellName = name }
                end
            end
        end
        if #ranks < 2 then Page.Error("No learned ranks found for this spell") return end
        Helpers.OpenPicker(anchor, "Choose a spell rank", ranks, callback)
    end

    function Page.RankButton(ui, key, read, kind, y, width, callback)
        if not NS.Client.isForever then return y end
        local button
        button = Page.Button(ui, key .. ":rank", "Spell rank", 16, y, math.min(180, width - 32), function()
            Page.PickRank(button, kind, read(), callback)
        end)
        return y - 38
    end
end
