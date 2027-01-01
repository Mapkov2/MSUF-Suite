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

-- A bulk edit only copies appearance. Conditions, sounds and spell IDs stay
-- individual. The currently selected shared/spec scope owns the changes.
local LOOK = { "glowStyle", "glowColor", "desat", "swipe", "cdAlpha", "readyAlpha", "blackCooldown", "blackNoCharges", "timeText",
    "stackText", "textTop", "chargeSwipe", "chargeEdge", "threshold", "thresholdColor", "tenthsSeconds", "barColor", "showGCD" }
function Page.SpellLook(key)
    local fields = Page.OwnSpellFields(key)
    local look = {}
    for _, name in ipairs(LOOK) do
        if fields and fields[name] ~= nil then look[name] = fields[name] end
    end
    if next(look) then return look end
end

function Page.ApplyLook(slot, key)
    local look, targets = Page.SpellLook(key), {}
    if not look then return end
    for _, entry in ipairs(Page.Entries(slot) or {}) do
        local other = Page.EntryKey(entry)
        if other and other ~= key and CDM.EntryKind(other) ~= "x" then targets[#targets + 1] = other end
    end
    if #targets == 0 then return end
    local text, spec, scope, config = P.Get(ID, "spellsData"), Page.Spec(), Page.spellSpecScope, P.S.Config(ID)
    local sourceLists = P.Get(ID, "listsData")
    local label = scope and Tr("This specialization") or Tr("Shared")
    P.Confirm("suite.cdm.useLook", Tr("Apply this look to %d other spells on %s? (%s)"):format(#targets, Page.BarName(slot), label),
        function()
            if P.Combat() or spec ~= Page.Spec() or scope ~= Page.spellSpecScope or text ~= P.Get(ID, "spellsData")
                or config ~= P.S.Config(ID) then return end
            if sourceLists ~= P.Get(ID, "listsData") then return end
            local spells, lists = Page.EditSpells()
            local map = Page.SpellEditMap(spells, true)
            local count = 0
            for _ in pairs(map) do count = count + 1 end
            for _, other in ipairs(targets) do
                if not map[other] then count = count + 1 map[other] = {} end
                for field, value in pairs(look) do map[other][field] = value end
            end
            if count > CDM.LIMITS.spells then return Page.Fail("Too many spell choices.") end
            local keys = lists and { "listsData", "spellsData" } or { "spellsData" }
            local ok, why = Page.WithUndo(Tr("Applied the look to this bar."), keys,
                function() return Page.Commit("Apply spell look", lists, spells) end)
            if not ok then Page.Fail(why) end
        end, Tr("Apply"), Tr("Cancel"))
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
