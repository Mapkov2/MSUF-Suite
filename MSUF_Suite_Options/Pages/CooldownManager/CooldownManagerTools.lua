local _, P = ...
local Page, CDM, Tr = P.CDMPage, P.Suite.CDM, P.Tr
if not Page then return end

-- Extra choices are built only in the editor. Store the form spell, not the
-- transient position it occupies on the player's stance bar.
function Page.DynamicChoices(field, key, value)
    if field.key == "share" then return Page.CanShare(key) end
    if field.kind == "placeChoice" then return Page.SharedPlace(key) ~= nil end
    local menu = field.menu
    if menu and field.key == "potionItem" then return Page.PotionChoices(menu, key) end
    if not menu or Page.ForeignSpec() then return false end
    local hero = field.key == "glowHero"
    if hero and P.Suite.Client.isForever then return false end
    local n = 1
    local function Offer(choice, label)
        if not Page.Public(choice) or not Page.Public(label) or not choice or not label then return end
        n = n + 1
        local item = menu[n] or {}
        item.value, item.text, item.translate = choice, label, false
        menu[n] = item
    end
    if hero then
        local ct = C_ClassTalents
        local config = ct.GetActiveConfigID()
        if Page.Public(config) and type(config) == "number" then
            local ids = ct.GetHeroTalentSpecsForClassSpec(config)
            if not Page.Public(ids) or type(ids) ~= "table" then return false end
            for _, id in ipairs(ids) do
                local info = C_Traits.GetSubTreeInfo(config, id)
                if Page.Public(info) and info then Offer(id, info.name) end
            end
        end
    else
        local count = GetNumShapeshiftForms()
        if not Page.Public(count) or type(count) ~= "number" then return false end
        local stored = value or key and Page.SpellField(key, field.key)
        local formKey = P.Suite.Client.isForever and type(stored) == "number" and stored > 2
            and P.S.CooldownManagerFormKey
        local storedKey = formKey and formKey(stored)
        if count > 0 then Offer(1, Tr("No form")) end
        for i = 1, count do
            local _, _, _, spell = GetShapeshiftFormInfo(i)
            if Page.Public(spell) and spell then
                local offered = storedKey and spell ~= stored and formKey(spell) == storedKey and stored or spell
                Offer(offered, C_Spell.GetSpellName(spell))
            end
        end
        local _, class = UnitClass("player")
        if Page.Public(class) and class == "ROGUE" then Offer(2, C_Spell.GetSpellName(1784)) end
    end
    for i = #menu, n + 1, -1 do menu[i] = nil end
    return n > 1
end

function Page.SpacePick(n, item)
    local taken, lists = {}, Page.ListsView()
    local function Check(bars)
        for _, list in pairs(bars or {}) do
            for _, key in ipairs(list) do taken[key] = true end
        end
    end
    for _, bars in pairs(lists.specs) do Check(bars) end
    Check(lists.shared)
    local data = Page.SpellOverrides()
    for key in pairs(data.e) do taken[key] = true end
    for _, fields in pairs(data.s or {}) do for key in pairs(fields) do taken[key] = true end end
    local id = 1
    while taken["x" .. id] do id = id + 1 end
    item(n + 1, "header", Tr("Layout"))
    local row = item(n + 2, "entry", Tr("Empty space"), "x" .. id, Page.QUESTION, true, nil, CDM.FAMILY.COOLDOWN)
    row.tip = Tr("Reserves one icon space that you can drag into position.")
    return n + 2
end

local function TalentEntry(config, node, id, menu)
    local entry = C_Traits.GetEntryInfo(config, id)
    if not entry or not entry.definitionID then return end
    local def = C_Traits.GetDefinitionInfo(entry.definitionID)
    local spell = def and def.spellID
    if not Page.Public(spell) or not spell or spell <= 0 then return end
    local name = C_Spell.GetSpellName(spell)
    if not Page.Public(name) or not name then return end
    local picked = node.activeEntry and node.activeEntry.entryID == id and (node.currentRank or 0) > 0
    menu[#menu + 1] = { value = node.ID .. ":" .. id .. ":" .. spell, text = name, translate = false,
        icon = C_Spell.GetSpellTexture(spell), picked = picked == true }
end

local function PickTalent(button)
    if P.Combat() or Page.ForeignSpec() then return end
    local config = C_ClassTalents.GetActiveConfigID()
    if not Page.Public(config) or type(config) ~= "number" then return end
    local info = C_Traits.GetConfigInfo(config)
    local menu = {}
    for _, tree in ipairs(info and info.treeIDs or {}) do
        for _, id in ipairs(C_Traits.GetTreeNodes(tree) or {}) do
            local node = C_Traits.GetNodeInfo(config, id)
            if node and node.isVisible ~= false then
                for _, choice in ipairs(node.entryIDs or {}) do TalentEntry(config, node, choice, menu) end
            end
        end
    end
    if #menu == 0 then return end
    table.sort(menu, function(a, b)
        if a.picked ~= b.picked then return a.picked end
        return a.text < b.text
    end)
    local pop = Page.popover
    local key, field, scope = pop.key, button.field, Page.spellSpecScope
    Page.dropdownOpen = true
    P.W.OpenDropdown(button, menu, Page.SpellField(key, field), function(value)
        if not pop:IsShown() or pop.key ~= key or P.Combat() or scope ~= Page.spellSpecScope
            or config ~= C_ClassTalents.GetActiveConfigID() then return end
        pop.draft = nil
        local ok, why = Page.SetSpellField(key, field, value)
        if not ok then Page.Fail(why) end
    end)
end

function Page.TalentButton(row)
    if P.Suite.Client.isForever then return end
    row.talents = Page.Button(row, "Pick talent", 86, 22, PickTalent)
    row.talents.field = row.field.key
    row.talents:SetPoint("LEFT", row.edit, "RIGHT", 4, 0)
    row.edit:SetWidth(162)
    row.label:ClearAllPoints()
    row.label:SetPoint("LEFT", row.talents, "RIGHT", 4, 0)
    row.label:SetWidth(60)
end

function Page.SpiralPick(n, item)
    if P.Suite.Client.isForever then return n end
    local id, key = 374968, "a2000374968"
    local name = C_Spell.GetSpellName(id)
    if not Page.Public(name) or not name then return n end
    local tex = C_Spell.GetSpellTexture(id)
    local row = item(n + 1, "entry", name, key, Page.Public(tex) and tex or nil, true, Page.WhereIs(key), CDM.FAMILY.AURA, id)
    row.tip = Tr("Tracks the free movement buff for your class until it is spent or expires.")
    return n + 1
end

local ID, Codec, KEYS = Page.ID, CDM.Codec, CDM.KEYS
local function Store(styles)
    local text, err = Codec.EncodeStyles(styles)
    if not text then return Page.Fail(err) end
    local ok, reason = P.Set(ID, "barStyles", text)
    if not ok then Page.Fail(reason) end
end
local function Save(slot)
    local config = P.S.Config(ID)
    P.AskText("suite.cdm.styleName", Tr("Name this bar style"), function(name)
        if P.Combat() or not name or P.S.Config(ID) ~= config or not KEYS[slot] then return end
        name = name:match("^%s*(.-)%s*$")
        if name == "" or #name > 40 or name:find("[|%c]") then return Page.Fail("Invalid value.") end
        local styles, count = Codec.DecodeStyles(P.Get(ID, "barStyles")), 0
        for _ in pairs(styles) do count = count + 1 end
        if styles[name] then return Page.Fail("This name is already in use.") end
        if count >= 20 then return Page.Fail("Delete a style before saving another.") end
        local style = {}
        for _, suffix in ipairs(CDM.BAR_STYLE_KEYS) do
            local key = KEYS[slot][suffix]
            if key and Page.Relevant(slot, suffix) then style[suffix] = P.Get(ID, key) end
        end
        styles[name] = style
        Store(styles)
    end, 40, 40)
end
local function Styles(owner, slot, remove)
    local config, text = P.S.Config(ID), P.Get(ID, "barStyles")
    local styles, items = Codec.DecodeStyles(text), {}
    for name in pairs(styles) do items[#items + 1] = { text = name, translate = false, value = name } end
    table.sort(items, function(a, b) return a.text < b.text end)
    Page.dropdownOpen = true
    P.W.OpenDropdown(owner, items, nil, function(name)
        if P.Combat() or P.S.Config(ID) ~= config or text ~= P.Get(ID, "barStyles") or not styles[name] then return end
        if remove then
            return P.Confirm("suite.cdm.dropStyle", Tr("Delete bar style %s?"):format(name), function()
                if P.Combat() or P.S.Config(ID) ~= config or text ~= P.Get(ID, "barStyles") then return end
                styles[name] = nil
                Store(styles)
            end, Tr("Delete"), Tr("Cancel"))
        end
        local keys, values = {}, {}
        for suffix, value in pairs(styles[name]) do
            local key = KEYS[slot][suffix]
            if key and Page.Relevant(slot, suffix) then keys[#keys + 1], values[key] = key, value end
        end
        Page.CopyFill(slot, values, keys)
        local ok, reason = Page.WithUndo(Tr("Applied bar style %s."):format(name), keys,
            function() return P.SetMany(ID, values) end)
        if not ok then Page.Fail(reason) end
    end)
end

local function AutoBars(slot)
    local spec = Page.Spec()
    if not spec or Page.SharedList(slot) then return end
    local lists = Codec.DecodeLists(P.Get(ID, "listsData"))
    lists.autoBars = lists.autoBars or {}
    if lists.autoBars[spec] == slot then lists.autoBars[spec] = nil else lists.autoBars[spec] = slot end
    local ok, err = Page.WithUndo(Tr("Updated the destination for Blizzard buff bars."), { "listsData" },
        function() return Page.Commit("Blizzard buff bars", lists) end)
    if not ok then Page.Fail(err) end
end

local function Contains(groups, id)
    for _, list in ipairs(groups or {}) do
        for _, spell in ipairs(list) do if id == spell then return true end end
    end
end
local function Extras(slot)
    local out, seen = {}, {}
    local catalog = P.S.CooldownManagerConsumableCatalog
    local potions, racials
    if catalog then potions, racials = catalog() end
    for _, entry in ipairs(Page.Entries(slot, "base") or {}) do
        local key = Page.EntryKey(entry)
        local kind, id = key and CDM.EntryKind(key), key and CDM.EntryID(key)
        local equipped = entry.equipSlot or kind == "e" and id
        local spell = entry.base or entry.spell or kind == "s" and id
        if equipped == 13 or equipped == 14 then key = "e" .. equipped
        elseif kind == "g" or kind == "a" or kind == "i" and Contains(potions, id) then
            -- Portable item and buff keys can be kept as they are.
        elseif spell and Contains(racials, spell) then key = "s" .. spell
        elseif entry.itemID and Contains(potions, entry.itemID) then key = "i" .. entry.itemID
        else key = nil end
        if key and not seen[key] then seen[key] = true out[#out + 1] = key end
    end
    return out
end

-- Merge into a single selected destination without moving its existing entries.
-- A bar that is shared does not use the specialization's own list.
local function Exists(lists, spec, key)
    for slot, list in pairs(lists.specs[spec] or {}) do
        if not Page.SharedList(slot) then
            for _, other in ipairs(list) do if other == key then return true end end
        end
    end
    for slot, list in pairs(lists.shared or {}) do
        if Page.SharedList(slot) then
            for _, other in ipairs(list) do if other == key then return true end end
        end
    end
    return false
end

local function Share(owner, slot)
    local items, extras, source = {}, Extras(slot), Page.Spec()
    local config, text = P.S.Config(ID), P.Get(ID, "listsData")
    for _, spec in ipairs(Page.ClassSpecs({})) do
        local name = Page.SpecTitle(spec)
        if spec ~= source and name then items[#items + 1] = { text = name, value = spec, translate = false } end
    end
    Page.dropdownOpen = true
    P.W.OpenDropdown(owner, items, nil, function(spec)
        if P.Combat() or config ~= P.S.Config(ID) or text ~= P.Get(ID, "listsData") or source ~= Page.Spec() then return end
        local lists, n = Codec.DecodeLists(text), 0
        local spells = Page.OpenGroup(lists, spec)
        for _, key in ipairs(extras) do
            if not Exists(lists, spec, key) then
                local added, reason = Page.CopyEntry(lists, spec, slot, key)
                if reason == "full" then return Page.Fail("This bar is full.") end
                if added then n = n + 1 end
            elseif spells and not Exists(Page.ListsView(), spec, key) then
                -- It came with the group's first copy.
                n = n + 1
            end
        end
        if n == 0 then return Page.Note(Tr("All entries are already there.")) end
        local ok, why = Page.WithUndo(Tr("Added %d entries to %s."):format(n, Page.SpecTitle(spec)), { "listsData" },
            function() return Page.Commit("Copy selected entries", lists, spells) end)
        if not ok then Page.Fail(why) end
    end)
end
function Page.BarTools(slot, n, item)
    local kind = Page.Kind(slot)
    if kind == CDM.KIND.AURA_BAR or kind == CDM.KIND.COOLDOWN and P.Get(ID, KEYS[slot].cooldownDuration) then
        n = n + 1
        item(n, "styleSave", "Save bar style…")
        if P.Get(ID, "barStyles") ~= "" then
            item(n + 1, "styleUse", "Apply bar style…")
            item(n + 2, "styleDrop", "Delete bar style…")
            n = n + 2
        end
    end
    if not Page.SharedList(slot) then
        if kind == CDM.KIND.AURA_BAR and Page.Spec() then
            local auto = Page.ListsView().autoBars
            local on = auto and auto[Page.Spec()] == slot
            n = n + 1
            item(n, "autoBuffs", on and "Stop adding Blizzard buff bars here" or "Add new Blizzard buff bars here").tooltip =
                Tr("Adds unassigned Blizzard buff bars for this specialization and keeps manual placements.")
        end
        if #Extras(slot) > 0 and #Page.ClassSpecs({}) > 1 then
            n = n + 1
            item(n, "shareExtras", "Copy items, racials and buffs to…").tooltip =
                Tr("Adds only missing trinkets, potions, racials and buffs to the selected specialization.")
        end
    end
    return n
end
function Page.BarTool(value, slot, owner)
    if value == "styleSave" then Save(slot)
    elseif value == "styleUse" or value == "styleDrop" then Styles(owner, slot, value == "styleDrop")
    elseif value == "autoBuffs" then AutoBars(slot)
    elseif value == "shareExtras" then Share(owner, slot)
    else return false end
    return true
end

-- Detaching is a single click. Never recycle a parked bar, claim another
-- spec's list or turn an existing attachment/overflow target back on.
local function ReserveBars(reserved, lists)
    local count = 0
    for _, slots in pairs(lists.specs) do
        count = count + 1
        for slot in pairs(slots) do reserved[slot] = true end
    end
    for slot in pairs(lists.shared) do reserved[slot] = true end
    if lists.autoBars then
        for _, slot in pairs(lists.autoBars) do reserved[slot] = true end
    end
    return count
end
-- A competing list can claim the icon before the new bar gets it. Do not
-- rewrite other shared lists or the profile variant to resolve a conflict.
local function CompetingBar(filled, from, aliases, shared)
    local family = Page.Family(from)
    for slot, list in pairs(filled) do
        if slot ~= from and (Page.SharedList(slot) == true) == shared and Page.Family(slot) == family then
            for i = 1, #list do if aliases[list[i]] then return true end end
        end
    end
    return false
end
local function DetachSlot(from, key, aliases, shared)
    local spec = Page.Spec()
    if not spec then return nil, "Your specialization is not known yet." end
    local reserved = { [from] = true }
    local variant = P.Get(ID, "variantLists")
    if variant ~= "" then
        local lists = Codec.DecodeLists(variant)
        local filled = lists.specs[spec]
        if not shared and filled and (filled[from] or CompetingBar(filled, from, aliases, false)) then
            return nil, "This bar's contents are controlled by a profile variant."
        end
        ReserveBars(reserved, lists)
    end
    local lists = Page.ListsView()
    if shared and CDM.EntryKind(key) == "s" and P.S.CooldownManagerSharedAliases then
        P.S.CooldownManagerSharedAliases(key, Page.TargetContext(), lists.shared, aliases)
    end
    if CompetingBar(lists.shared, from, aliases, true) then
        return nil, "Remove the duplicate from the other shared bar first."
    end
    local count = ReserveBars(reserved, lists)
    if not shared and count + (lists.specs[spec] and 0 or 1) > CDM.LIMITS.specs then return nil, "Too many entries" end
    if not shared and CDM.SpecGroup(spec) == 2 then
        -- The editor preview includes copied routes and spell choices on
        -- first use. Neither map may lose another spec when encoded.
        if Page.OverSpecLimit(lists.autoBars) or Page.OverSpecLimit(Page.SpellOverrides().s) then return nil, "Too many entries" end
    end
    for _, info in ipairs(CDM.SLOTS) do
        local keys = KEYS[info.key]
        local parent = CDM.SLOTS[P.Get(ID, keys.anchor) - CDM.ANCHOR.FREE]
        local receiver = keys.overflow and CDM.SLOTS[P.Get(ID, keys.overflow) - CDM.OVERFLOW.OFF]
        if parent then reserved[parent.key] = true end
        if receiver then reserved[receiver.key] = true end
    end
    local slot, reused = Page.FreeCustom(reserved)
    if not slot or reused then return nil, "Delete a custom bar to free a slot." end
    return slot
end

local function DetachedBar(from, slot, shared)
    local keys = KEYS[slot]
    local values = { [keys.anchor] = CDM.ANCHOR.FREE, [keys.x] = 0, [keys.y] = 0,
        [keys.followCursor] = false, [keys.overflow] = CDM.OVERFLOW.OFF, [keys.shareContents] = shared }
    -- Keep inherited appearance and display rules. Position, growth, links
    -- and identity belong to the new bar. Per-icon choices stay on the key.
    for suffix, source in pairs(KEYS[from]) do
        local target = keys[suffix]
        if target and not Page.COPY_SKIP[suffix] and suffix ~= "overflow" and Page.Relevant(from, suffix) then
            local value = P.Get(ID, source)
            if value ~= P.Get(ID, target) then values[target] = value end
        end
    end
    return Page.NewBarValues(slot, Page.Kind(from), false, values)
end

-- A shared list takes precedence over spec entries. Keep the lists and
-- hidden choices it masks intact, including in an unopened talent group.
local function SplitShared(from, slot, aliases, values)
    local lists = Codec.DecodeLists(P.Get(ID, "listsData"))
    local source, moved, kept = lists.shared[from], {}, 0
    for i = 1, source and #source or 0 do
        local entry = source[i]
        if aliases[entry] then moved[#moved + 1] = entry
        else kept = kept + 1; source[kept] = entry end
    end
    if #moved == 0 then return false, "It is not on this bar." end
    for i = #source, kept + 1, -1 do source[i] = nil end
    lists.shared[slot] = moved
    return Page.Commit("Detach", lists, nil, values)
end

function Page.DetachEntry(from, key, name)
    if P.Combat() then return false, "Finish combat before editing the suite" end
    if P.Suite.ProfileVariants.IsRecording() then return false, "finish editing the variant first" end
    if not KEYS[from] or not CDM.ValidEntryKey(key) or CDM.EntryKind(key) == "x" then return false, "Invalid spell or item." end
    local shared = Page.SharedList(from) == true
    local aliases = Page.EntryAliases(key) or { [key] = true }
    local slot, reason = DetachSlot(from, key, aliases, shared)
    if not slot then return false, reason end
    if Page.popover and Page.popover:IsShown() and not Page.FlushPopoverInputs() then return false end
    local values = DetachedBar(from, slot, shared)
    local note = Tr("Moved %s to %s."):format(name or key, values[KEYS[slot].name])
    local ok, why = Page.WithUndo(note, Page.SlotKeys(slot, true), function()
        if shared then return SplitShared(from, slot, aliases, values) end
        return Page.NewBarList(from, slot, key, aliases, values)
    end, nil, function()
        if Page.selected == slot then Page.Select(from) end
    end)
    if ok then Page.Select(slot) end
    return ok, why
end

local function DetachClick(self)
    local pop = Page.popover
    if P.Combat() or not pop:IsShown() or pop.slot ~= Page.selected then return end
    local ok, why = Page.DetachEntry(pop.slot, pop.key, Page.Plain(pop.entryName))
    if not ok and why then Page.ShowTip(self, Tr("Detach"), Tr(why)) end
end
function Page.DetachButton(pop)
    local button = Page.Button(pop, "Detach", 64, 22, DetachClick)
    Page.FitSpellCaption(button)
    button:HookScript("OnEnter", function(self)
        Page.ShowTip(self, Tr("Detach"), Tr("Move this icon to a new bar. Drag the bar in Edit Mode to position it."))
    end)
    button:HookScript("OnLeave", Page.HideTip)
    return button
end
function Page.PlaceDetach(pop, kind)
    local owner = kind ~= "x" and kind ~= "m" and (pop.actions[4] or pop.reset)
    if owner ~= pop.detachOwner then
        pop.detachOwner = owner
        pop.detach:SetShown(owner ~= false)
        pop.detach:ClearAllPoints()
        if owner then pop.detach:SetPoint("RIGHT", owner, "LEFT", -6, 0) end
    end
    return owner and pop.detachWidth + 6 or 0
end

-- Right-click on a spell: copy its options, paste them on a spell or the whole bar, duplicate it or remove it.
-- What belongs to one spell stays with it: what it tracks and watches, its trigger, icons, potion, talents, shared place
-- and own texts.
local KEEP = {}
for name in ("auraUnit timerDuration timerSpell activeSeconds replaceAura icon potionItem requireSpell1 requireSpell2 requireSpell3 "
    .. "excludeSpell1 excludeSpell2 excludeSpell3 share shareStyle shareMaster barText ttsText overrideSoundSpell "
    .. "stackIcon stackIconOp stackIconFile totemCoverage totemPulse actionGlowSpell actionGlowMode actionGlowRequireSpell "
    .. "actionGlowUnit actionAuraDisplay actionAuraGlow glowHero glowWithout castUnit"):gmatch("%S+") do KEEP[name] = true end
local EMPTY, rows, copied = {}, nil, nil
local function RowOf(name)
    if not rows then
        Page.CompleteFields()
        rows = {}
        for _, field in ipairs(Page.FIELDS) do
            -- Choices of forms need the open editor; whether the entry has the option does not.
            if field.dynamic then field = setmetatable({ dynamic = false }, { __index = field }) end
            rows[field.key] = field
            if field.color then rows[field.color] = field end
        end
    end
    return rows[name]
end
-- Which options an entry of this bar has, as its editor shows them.
local function Options(slot, key, hasAura)
    local kind, family, fields = Page.Kind(slot), Page.Family(slot), Page.SpellFields(key, true)
    local bars = kind == CDM.KIND.AURA_BAR or kind == CDM.KIND.COOLDOWN and P.Get(ID, KEYS[slot].cooldownDuration) == true
    local aura = family == CDM.FAMILY.AURA or hasAura == true or ((fields and fields.replaceAura) or 0) > 0
    return function(name)
        local field = not KEEP[name] and RowOf(name)
        return field and Page.FieldApplies(field, family, CDM.EntryKind(key), aura, kind, bars, key) or false
    end
end
-- An option the copied spell does not set, stored where the target would inherit another value: the bar's setting or off.
local function Unset(slot, name)
    local field, valid = RowOf(name), CDM.SPELL_FIELDS[name]
    if field.kind == "choice" or name == "timeText" then return valid(0) and 0 or 1 end
    local key = field.global or name == "showGCD" and name or field.bar and KEYS[slot][field.bar]
    local value = key and name == field.key and P.Get(ID, key)
    if value and valid(value) then return value end
    return valid("") and "" or valid(0) and 0 or false
end
-- The values the editor shows: those of the scope under "Edit for".
local function CopyOptions(slot, tile, name)
    local has, fields = Options(slot, tile.key, tile.aura), {}
    for field, value in pairs(Page.SpellFields(tile.key) or EMPTY) do if has(field) then fields[field] = value end end
    copied = { key = tile.key, name = name, fields = fields, has = has }
    Page.Note(Tr("Copied the settings of %s."):format(name))
end
-- Options both spells can have become the copied spell's; the target's others stay.
local function PasteOptions(slot, targets, text)
    local spells, lists = Page.EditSpells()
    local map, count = Page.SpellEditMap(spells, true), 0
    if not map then return Page.Fail("Your specialization is not known yet.") end
    for _, target in ipairs(targets) do
        local has, fields = Options(slot, target.key, target.aura), {}
        for name, value in pairs(map[target.key] or EMPTY) do
            if not (has(name) and copied.has(name)) then fields[name] = value end
        end
        for name, value in pairs(copied.fields) do if has(name) then fields[name] = value end end
        for name in pairs(Page.spellSpecScope and spells.e[target.key] or EMPTY) do
            if fields[name] == nil and has(name) and copied.has(name) then fields[name] = Unset(slot, name) end
        end
        map[target.key] = next(fields) and fields or nil
    end
    for _ in pairs(map) do count = count + 1 end
    if count > CDM.LIMITS.spells then return Page.Fail("Too many spell choices.") end
    local ok, why = Page.WithUndo(text, lists and { "listsData", "spellsData" } or { "spellsData" },
        function() return Page.Commit("Paste spell settings", lists, spells) end)
    if not ok then Page.Fail(why) end
end
local function PasteOnBar(slot)
    local targets = {}
    for _, entry in ipairs(Page.Entries(slot) or EMPTY) do
        local key = Page.EntryKey(entry)
        if key and key ~= copied.key and CDM.EntryKind(key) ~= "x" then
            targets[#targets + 1] = { key = key, aura = Page.Plain(entry.hasAura) == true }
        end
    end
    PasteOptions(slot, targets, Tr("Pasted the settings on %d spells."):format(#targets))
end
function Page.OpenSpellMenu(owner, tile)
    if P.Combat() or not P.W.OpenDropdown or not Page.FlushPopoverInputs() then return end
    local slot, key, spec, scope, config = Page.selected, tile.key, Page.Spec(), Page.spellSpecScope, P.S.Config(ID)
    local name = Page.Public(tile.name) and tile.name or key
    local items = {}
    local function Item(value, text, destructive)
        items[#items + 1] = { value = value, text = text, translate = false, destructive = destructive }
    end
    if CDM.EntryKind(key) ~= "x" then
        Item("copy", Tr("Copy settings"))
        if copied and copied.key ~= key then Item("paste", Tr("Paste settings of %s"):format(copied.name)) end
        if copied then Item("bar", Tr("Paste settings of %s on the whole bar"):format(copied.name)) end
        if Page.CanDuplicate(slot, key) then Item("duplicate", Tr("Duplicate")) end
    end
    Item("delete", Tr("Delete only this entry"), true)
    Page.dropdownOpen = true
    P.W.OpenDropdown(owner, items, nil, function(value)
        if P.Combat() or Page.selected ~= slot or Page.Spec() ~= spec or Page.spellSpecScope ~= scope
            or P.S.Config(ID) ~= config then return end
        if value == "copy" then CopyOptions(slot, tile.key == key and tile or { key = key }, name)
        elseif value == "paste" then
            PasteOptions(slot, { { key = key, aura = tile.key == key and tile.aura } }, Tr("Pasted the settings on %s."):format(name))
        elseif value == "bar" then PasteOnBar(slot)
        elseif value == "duplicate" then
            local ok, why = Page.WithUndo(Tr("Duplicated %s."):format(name), { "listsData", "spellsData" },
                function() return Page.DuplicateEntry(slot, key) end)
            if not ok then Page.Fail(why) end
        elseif value == "delete" then Page.RemoveWithUndo(slot, key, name) end
    end)
end

-- Actual thresholds are more useful than generic percentages on a stack bar.
local steps, stops = {}, {}
function Page.StackSamples(slot)
    local keys = KEYS[slot]
    local limit = P.Get(ID, keys.barStackMax) or 10
    local first = P.Get(ID, keys.barStackColorAt) or 0
    local second = first > 0 and P.Get(ID, keys.barStackColorAt2) or 0
    local third = second > 0 and P.Get(ID, keys.barStackColorAt3) or 0
    if steps.limit == limit and steps.first == first and steps.second == second and steps.third == third then return steps end
    steps.limit, steps.first, steps.second, steps.third = limit, first, second, third
    stops[1], stops[2], stops[3], stops[4], stops[5] = 1, first, second, third, limit
    if first == 0 then stops[2] = math.ceil(limit / 2) end
    table.sort(stops)
    local n = 0
    for i, at in ipairs(stops) do
        if at > 0 and at ~= stops[i-1] then
            n = n + 1
            steps[n] = { at, tostring(at) }
        end
    end
    for i = #steps, n + 1, -1 do steps[i] = nil end
    return steps
end

-- Keep concrete choices visible when hovering an icon on the canvas.
function Page.SampleLabel(field, value, label, fields)
    local key = field.key
    if field.kind == "bool" and value == false then return label .. " (" .. Tr("Off") .. ")" end
    if key == "glowHealth" and value and value > 0 then
        return Tr("Health") .. (fields and fields.glowAbove and " >= " or " < ") .. value .. "%"
    elseif key == "activeSeconds" then
        if value and value > 0 then return label .. " " .. value end
    elseif key == "potionItem" then
        if value and value > 0 then
            return label .. " (" .. (value == CDM.POTION_BEST and Tr("Best in bags") or Page.ItemLabel(value)) .. ")"
        end
    elseif key == "castUnit" or key == "reserve" or key == "glowHero" or key == "formRule" then
        if not field.menu then
            for _, item in ipairs(field.values) do if item[1] == value then return Tr(item[2]) end end
            return label
        end
        if field.dynamic and not Page.DynamicChoices(field, nil, value) then return label end
        for _, item in ipairs(field.menu) do
            if item.value == value or item.value == 0 and value == field.zero then
                return item.translate == false and item.text or Tr(item.text)
            end
        end
    elseif field.kind == "spell" and value and value ~= 0 then
        local name = C_Spell.GetSpellName(CDM.TalentParts(value) or value)
        if Page.Public(name) and name then return label .. " (" .. name .. ")" end
    end
    return label
end

-- The canvas keeps every slot clickable, including rules that hide it in play.
function Page.SampleHint(ui)
    local slot = Page.selected
    local keys = KEYS[slot]
    if not keys then return end
    local function Value(name) return keys[name] and P.Get(ID, keys[name]) end
    local hints = { ui.sampleNote }
    if Value("followCursor") then
        hints[#hints + 1] = Tr("Follow the cursor") .. " (" .. Value("mouseX") .. ", " .. Value("mouseY") .. ")"
    end
    local dx, dy = Value("emptyX") or 0, Value("emptyY") or 0
    if (dx ~= 0 or dy ~= 0) and Page.Relevant(slot, "emptyX") then
        if dx ~= 0 then hints[#hints + 1] = Tr("Extra X when no slots remain") .. " " .. dx end
        if dy ~= 0 then hints[#hints + 1] = Tr("Extra Y when no slots remain") .. " " .. dy end
    end
    local kind = Page.Kind(slot)
    if kind == CDM.KIND.AURA_BAR or kind == CDM.KIND.COOLDOWN and Value("cooldownDuration") then
        local dirs = { "Left to right", "Right to left", "Bottom to top", "Top to bottom" }
        hints[#hints + 1] = Tr(dirs[Value("fillAxis") or 1])
        if Value("barSmooth") then hints[#hints + 1] = Tr("Smooth filling") end
        if kind == CDM.KIND.AURA_BAR and Value("barStacks") then
            for _, suffix in ipairs({ "", "2", "3" }) do
                local at = Value("barStackColorAt" .. suffix) or 0
                if at == 0 then break end
                hints[#hints + 1] = "|cff" .. Value("barStackColor" .. suffix) .. at .. "+|r"
            end
        end
    elseif Value("digitsOnly") then hints[#hints + 1] = Tr("Numbers only") end
    local numbers = Page.Relevant(slot, "digitsOnly") and Value("digitsOnly")
    if kind == CDM.KIND.COOLDOWN and Value("blackCooldown") and not numbers then
        hints[#hints + 1] = Value("blackNoCharges") and Tr("Black only at 0 charges") or Tr("Black icon on cooldown")
    end
    if kind == CDM.KIND.AURA_BAR and not Page.SharedList(slot) then
        local auto = Page.ListsView().autoBars
        if auto and auto[Page.Spec()] == slot then hints[#hints + 1] = Tr("Add new Blizzard buff bars here") end
    end
    if kind == CDM.KIND.COOLDOWN then
        if Value("itemCountRest") then hints[#hints + 1] = Tr("Hide item counts in combat") end
        if Value("itemQuality") and not numbers then hints[#hints + 1] = Tr("Show crafting quality") end
    end
    if #hints > 0 then return table.concat(hints, "  ·  ") end
end

-- A miniature action button next to its conditions. The user can test both
-- outcomes without altering their health, buffs, action page or talent tree.
local function ActionCaption(button)
    local f = button.fields
    local name = button.usable and Page.popover.entryName or C_Spell.GetSpellName(f.actionGlowSpell)
    if not Page.Public(name) or not name then name = tostring(f.actionGlowSpell or button.key) end
    local label = Tr(button.blocked and "Conditions not met" or "Conditions met")
    local details = { name }
    if (f.glowHealth or 0) > 0 then
        details[#details + 1] = Tr("Health") .. (f.glowAbove and " >= " or " < ") .. f.glowHealth .. "%"
    end
    local spell = f.actionGlowRequireSpell
    if spell then
        local aura = C_Spell.GetSpellName(spell)
        if not Page.Public(aura) or not aura then aura = tostring(spell) end
        details[#details + 1] = aura .. " (" .. Tr(f.glowWithout and "Missing" or "Active") .. ")"
    end
    if (f.glowHero or 0) > 0 then
        for _, field in ipairs(Page.FIELDS) do
            if field.key == "glowHero" then
                details[#details + 1] = Page.SampleLabel(field, f.glowHero, Tr(field.label))
                break
            end
        end
    end
    button.detail = table.concat(details, "  ·  ")
    Page.SetRaw(button.text, Tr("Preview") .. "  ·  " .. label .. "\n" .. button.detail)
end
-- What the button shows of the aura (Action-bar aura display) over its own icon.
local SHOWN = {
    [CDM.ACTION_AURA.ICON] = { icon = true }, [CDM.ACTION_AURA.FULL] = { icon = true, swipe = true, time = true, count = true },
    [CDM.ACTION_AURA.SWIPE] = { swipe = true }, [CDM.ACTION_AURA.TIME] = { time = true }, [CDM.ACTION_AURA.STACKS] = { count = true },
}
local NOTHING = {}
local function PaintAura(button, show)
    local icon = button.icon
    if show ~= NOTHING and not icon.cd then
        icon.cd = CreateFrame("Cooldown", nil, icon, "CooldownFrameTemplate")
        icon.cd:SetAllPoints(icon)
        icon.cd:SetReverse(true)
        icon.count = Page.Label(icon.cd, "NumberFontNormalSmall", "3")
        icon.count:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", -1, 1)
    end
    Page.SetIcon(button.art, show.icon and Page.popover.texture or button.texture)
    if not icon.cd then return end
    icon.cd:SetDrawSwipe(show.swipe == true)
    icon.cd:SetHideCountdownNumbers(not show.time)
    if show.swipe or show.time then icon.cd:SetCooldown(GetTime() - 6, 18) else icon.cd:Clear() end
    icon.count:SetShown(show.count == true)
end
local function PaintAction(button)
    local show, on = P.S.CooldownManagerPreviewAction, not button.blocked
    local f = button.fields
    local display = on and not button.usable and SHOWN[f.actionAuraDisplay] or NOTHING
    button.icon:SetAlpha(on and 1 or .4)
    PaintAura(button, display)
    if not button.usable and f.actionAuraGlow == CDM.ACTION_AURA_GLOW.HIDE then on = false end
    if show then
        show(button.icon, button.slot, on and f or nil)
        button.clearPreview = on and show or nil
    end
end
local function NewAction(page)
    local button = CreateFrame("Button", nil, page)
    button:SetWidth(page:GetWidth())
    local icon = CreateFrame("Frame", nil, button)
    button.icon = icon
    icon:SetSize(30, 30)
    icon:SetPoint("LEFT", button, "LEFT", 9, 0)
    local texture = P.Suite.PrepareIconTexture(icon:CreateTexture(nil, "ARTWORK"), true)
    texture:SetAllPoints(icon)
    button.art = texture
    local text = Page.Label(button, "GameFontHighlightSmall", "")
    button.text = text
    text:SetWidth(math.max(80, page:GetWidth() - 57))
    text:SetJustifyH("LEFT")
    text:SetWordWrap(true)
    text:SetPoint("LEFT", icon, "RIGHT", 13, 0)
    button:SetScript("OnClick", function(self)
        if P.Combat() then return end
        self.blocked = not self.blocked
        ActionCaption(self)
        PaintAction(self)
    end)
    button:SetScript("OnEnter", function(self)
        Page.ShowTip(self, Tr("Action bars"), self.detail, Tr("Click to test both outcomes without changing your character."))
    end)
    button:SetScript("OnLeave", Page.HideTip)
    button:SetScript("OnHide", function(self)
        if self.clearPreview then
            self.clearPreview(self.icon)
            self.clearPreview = nil
        end
    end)
    button:SetScript("OnShow", function(self) if self.fields then PaintAction(self) end end)
    return button
end
-- key: the row it belongs to, "Glow on action-bar spell" of a buff or
-- "Action-bar glow when usable" of a cooldown (on the spell's own button).
function Page.ActionSample(pop, page, y, fields, key)
    local samples = pop.actionSamples
    local button = samples and samples[key]
    if not (fields and fields[key]) then
        if button then button:Hide() end
        return y
    end
    if not button then
        button = NewAction(page)
        samples = samples or {}
        pop.actionSamples = samples
        samples[key] = button
    end
    pop.actionSample = button
    if button.key ~= pop.key or button.fields ~= fields then button.blocked = false end
    button.key, button.fields, button.slot = pop.key, fields, pop.slot
    button.source, button.usable = key, key == "actionUsableGlow"
    local art = button.usable and pop.texture or not button.usable and C_Spell.GetSpellTexture(fields.actionGlowSpell)
    button.texture = Page.Public(art) and art or nil
    Page.SetIcon(button.art, button.texture)
    ActionCaption(button)
    local height = math.max(50, math.ceil(button.text:GetStringHeight() or 28) + 18)
    button:SetHeight(height)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
    button:Show()
    if button:IsVisible() then PaintAction(button) end
    return y + height
end
