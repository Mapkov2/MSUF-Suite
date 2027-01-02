local _, P = ...
-- Live spell, buff, cooldown, DoT, and reminder search rows across Suite pages.
-- Resolves localized client names via C_Spell / C_Item next to English fallbacks
-- and Spell IDs, and routes clicks to the exact setting, bar, or spell tile.
local Suite, S, Tr = P.Suite, P.S, P.Tr
local Public = Suite.Public

local RAID_BUFF_SPELLS = {
    { id = 462854, name = "Skyfury", rule = "classBuff", section = "tracking", client = "retail" },
    { id = 1126, name = "Mark of the Wild", rule = "classBuff", section = "tracking" },
    { id = 1459, name = "Arcane Intellect", rule = "classBuff", section = "tracking" },
    { id = 21562, name = "Power Word: Fortitude", rule = "classBuff", section = "tracking", client = "retail" },
    { id = 1243, name = "Power Word: Fortitude", rule = "classBuff", section = "tracking", client = "forever" },
    { id = 6673, name = "Battle Shout", rule = "classBuff", section = "tracking" },
    { id = 364342, name = "Blessing of the Bronze", rule = "classBuff", section = "tracking", client = "retail" },
    { id = 14752, name = "Divine Spirit", rule = "classBuff", section = "tracking", client = "forever" },
    { id = 976, name = "Shadow Protection", rule = "foreverShadowProtection", section = "tracking", client = "forever" },
    { id = 53563, name = "Beacon of Light", rule = "beaconOnAlly", section = "tracking", client = "retail" },
    { id = 156910, name = "Beacon of Faith", rule = "beaconOnAlly", section = "tracking", client = "retail" },
    { id = 200025, name = "Beacon of Virtue", rule = "beaconOnAlly", section = "tracking", client = "retail" },
    { id = 20707, name = "Soulstone", rule = "soulstoneOnAlly", section = "tracking" },
    { id = 6262, name = "Healthstone", rule = "healthstoneFromWarlock", section = "tracking" },
    { id = 2823, name = "Deadly Poison", rule = "autoRoguePoisons", section = "recommended", client = "retail" },
    { id = 315584, name = "Instant Poison", rule = "autoRoguePoisons", section = "recommended", client = "retail" },
    { id = 381664, name = "Amplifying Poison", rule = "autoRoguePoisons", section = "recommended", client = "retail" },
    { id = 8679, name = "Wound Poison", rule = "autoRoguePoisons", section = "recommended", client = "retail" },
    { id = 381637, name = "Atrophic Poison", rule = "autoRoguePoisons", section = "recommended", client = "retail" },
    { id = 5761, name = "Numbing Poison", rule = "autoRoguePoisons", section = "recommended", client = "retail" },
    { id = 3408, name = "Crippling Poison", rule = "autoRoguePoisons", section = "recommended", client = "retail" },
}

local QOL_SPELL_SHORTCUTS = {
    { id = "innervateCue", spell = 29166, english = "Innervate" },
    { id = "groupBloodlust", spell = 2825, english = "Bloodlust" },
    { id = "groupBloodlust", spell = 32182, english = "Heroism" },
    { id = "groupBloodlust", spell = 80353, english = "Time Warp" },
    { id = "groupBloodlust", spell = 264667, english = "Primal Rage" },
    { id = "groupBloodlust", spell = 390386, english = "Fury of the Aspects" },
    { id = "burningRushCue", spell = 111400, english = "Burning Rush" },
    { id = "igniteTracker", spell = 412538, english = "Ignite" },
    { id = "powershiftPreview", spell = 768, english = "Cat Form" },
    { id = "powershiftPreview", spell = 17056, english = "Furor" },
    { id = "totemSets", spell = 66842, english = "Call of the Elements" },
    { id = "battleRes", spell = 20484, english = "Rebirth" },
    { id = "battleRes", spell = 61999, english = "Raise Ally" },
    { id = "battleRes", spell = 20707, english = "Soulstone" },
    { id = "battleRes", spell = 391054, english = "Intercession" },
}

-- The plate types with DoT health colors.
local DOT_KINDS = { "enemy", "neutral" }

local function PlainString(value)
    if Public(value) and type(value) == "string" and value ~= "" then return value end
    return nil
end

local function SafeSpellName(spellID)
    spellID = tonumber(spellID)
    if not spellID or spellID <= 0 then return nil end
    return PlainString(C_Spell.GetSpellName(spellID))
end

local function SafeItemName(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID <= 0 then return nil end
    return PlainString(C_Item.GetItemNameByID(itemID))
end

local function AddUnique(list, seen, text)
    if type(text) ~= "string" or text == "" then return end
    local key = text:lower()
    if seen[key] then return end
    seen[key] = true
    list[#list + 1] = text
end

local function AddBoth(list, seen, text)
    if type(text) ~= "string" or text == "" then return end
    AddUnique(list, seen, text)
    AddUnique(list, seen, Tr(text))
end

local function ClientMatches(clientTag)
    if not clientTag then return true end
    local isForever = Suite.Client.isForever == true
    if clientTag == "forever" then return isForever end
    return not isForever
end

local function CollectPlanSpellIDs(plan, ids, seen)
    local function Push(raw)
        local id = tonumber(raw)
        if id and id > 0 and not seen[id] then
            seen[id] = true
            ids[#ids + 1] = id
        end
    end
    if type(plan) ~= "table" then return end
    for _, list in ipairs({ plan.casts, plan.auras }) do
        for i = 1, type(list) == "table" and #list or 0 do Push(list[i]) end
    end
    for i = 1, type(plan.imbues) == "table" and #plan.imbues or 0 do
        local imbue = plan.imbues[i]
        if type(imbue) == "table" then
            Push(imbue.spell)
            for j = 1, type(imbue.spells) == "table" and #imbue.spells or 0 do Push(imbue.spells[j]) end
        end
    end
end

local function AppendRaidBuffRows(rows, page, spec, checkpoint)
    local sectionTitle = Tr("General reminders")
    for _, item in ipairs(RAID_BUFF_SPELLS) do
        if checkpoint then checkpoint() end
        if ClientMatches(item.client) and spec.rules[item.rule] then
            local live = SafeSpellName(item.id)
            local label = live or item.name
            local kw, seen = {}, {}
            AddUnique(kw, seen, item.name)
            AddUnique(kw, seen, live)
            AddUnique(kw, seen, tostring(item.id))
            AddBoth(kw, seen, "Buff Reminders")
            AddUnique(kw, seen, "raid buff")
            AddUnique(kw, seen, "buff reminder")
            local sectionId = "suite_buffReminders_" .. item.section
            rows[#rows + 1] = {
                pageKey = page.key, kind = "button", label = label,
                section = sectionTitle, sectionId = sectionId,
                suiteModuleId = "buffReminders", suiteRuleKey = item.rule,
                prepareKind = "suiteSpellTarget",
                prepareValue = "buffReminders:" .. item.rule .. ":" .. sectionId,
                keywords = kw,
            }
        end
    end
end

local CLASS_NAME_LIMIT = 8

local function AppendClassReminderRows(rows, page, spec, checkpoint)
    local isForever = Suite.Client.isForever == true
    local classTitle, trackingTitle = Tr("Class reminders"), Tr("General reminders")
    for _, item in ipairs(Suite.BuffReminderClassReminders) do
        if checkpoint then checkpoint() end
        local plan = isForever and item.forever or (not isForever and item.retail or nil)
        if plan and spec.rules[item.key] then
            local sectionId = "suite_buffReminders_" .. (item.standalone and "tracking" or "classReminders")
            local ids, idSeen = {}, {}
            CollectPlanSpellIDs(plan, ids, idSeen)
            local byName, limit, ruleLabel = {}, #rows + CLASS_NAME_LIMIT
            for i = 1, #ids do
                if checkpoint and i > 1 then checkpoint() end
                local id = ids[i]
                local live = SafeSpellName(id) or Tr(item.label)
                local kw = byName[live]
                if not kw and #rows == limit then
                    -- Keep excess names searchable under the rule, not an unrelated spell.
                    ruleLabel = ruleLabel or Tr(item.label)
                    kw = byName[ruleLabel]
                    if not kw then
                        rows[limit].label = ruleLabel
                        kw = rows[limit].keywords
                        byName[ruleLabel] = kw
                    end
                    if live ~= ruleLabel then
                        kw[#kw + 1] = live
                        byName[live] = kw
                    end
                elseif not kw then
                    local seen = {}
                    kw = {}
                    byName[live] = kw
                    AddUnique(kw, seen, live)
                    AddBoth(kw, seen, item.label)
                    AddBoth(kw, seen, "Buff Reminders")
                    AddBoth(kw, seen, "Class reminders")
                    rows[#rows + 1] = {
                        pageKey = page.key, kind = "button", label = live,
                        section = item.standalone and trackingTitle or classTitle, sectionId = sectionId,
                        suiteModuleId = "buffReminders", suiteRuleKey = item.key,
                        prepareKind = "suiteSpellTarget",
                        prepareValue = "buffReminders:" .. item.key .. ":" .. sectionId,
                        keywords = kw,
                    }
                end
                kw[#kw + 1] = tostring(id)
                -- Explicit ranks belong to this base spell and need no extra name lookups.
                local ranks = plan.ranks and plan.ranks[id]
                if ranks then
                    for j = 1, #ranks do
                        local rank = ranks[j]
                        if not idSeen[rank] then
                            idSeen[rank] = true
                            kw[#kw + 1] = tostring(rank)
                        end
                    end
                end
            end
        end
    end
end

local function AppendPersonalReminderRows(rows, page)
    local config = S.Config("buffReminders")
    local personalTitle = Tr("Personal reminders")
    local function PushPersonal(label, kw)
        rows[#rows + 1] = {
            pageKey = page.key, kind = "button", label = label,
            section = personalTitle, sectionId = "suite_buffReminders_composer",
            suiteModuleId = "buffReminders",
            prepareKind = "suiteSpellTarget",
            prepareValue = "buffReminders:composer:suite_buffReminders_composer",
            keywords = kw,
        }
    end
    for token in (config.spellIDs or ""):gmatch("%d+") do
        local id = tonumber(token)
        if id and id > 0 then
            local live = SafeSpellName(id)
            local kw, seen = {}, {}
            AddUnique(kw, seen, live)
            AddUnique(kw, seen, tostring(id))
            AddBoth(kw, seen, "Buff Reminders")
            AddBoth(kw, seen, "Personal reminders")
            PushPersonal(live or tostring(id), kw)
        end
    end
    for itemToken, auraToken in (config.items or ""):gmatch("(%d+)%s*:%s*(%d+)") do
        local itemID, auraID = tonumber(itemToken), tonumber(auraToken)
        local itemName, auraName = SafeItemName(itemID), SafeSpellName(auraID)
        local kw, seen = {}, {}
        AddUnique(kw, seen, itemName)
        AddUnique(kw, seen, auraName)
        AddUnique(kw, seen, itemToken)
        AddUnique(kw, seen, auraToken)
        AddBoth(kw, seen, "Buff Reminders")
        AddBoth(kw, seen, "Personal reminders")
        PushPersonal(itemName or auraName or (itemToken .. ":" .. auraToken), kw)
    end
end

local function AppendBuffReminderRows(rows, pagesByKey, checkpoint)
    local page = pagesByKey.suite_buffReminders
    local spec = P.catalog.buffReminders
    if not (page and spec and P.Available("buffReminders")) then return end
    AppendRaidBuffRows(rows, page, spec, checkpoint)
    AppendClassReminderRows(rows, page, spec, checkpoint)
    AppendPersonalReminderRows(rows, page)
end

-- The bar's name on its page (CDMPage.BarName, which loads with the editors).
local function CDMBarLabel(config, slot)
    local cdm = Suite.CDM
    local info = cdm.SLOTS[cdm.SLOT_INDEX[slot]]
    local custom = info.custom and config[cdm.KEYS[slot].name]
    if type(custom) == "string" and custom ~= "" then return custom end
    return Tr(info.title)
end

local function PublicID(value)
    return Public(value) and type(value) == "number" and value > 0 and value or nil
end

local function ResolveCDMEntryInfo(entryKey)
    local cdm = Suite.CDM
    if not cdm.ValidEntryKey(entryKey) then return nil, nil end
    local kind, id = cdm.EntryKind(entryKey), cdm.EntryID(entryKey)
    if kind == "a" and cdm.AURA_GROUPS[id] then
        local group = cdm.AURA_GROUPS[id]
        return SafeSpellName(group.spell) or Tr(group.name), group.spell
    end
    if kind == "s" or kind == "a" or kind == "d" or kind == "g" then
        return SafeSpellName(id), id
    end
    if kind == "i" then return SafeItemName(id), id end
    if kind == "b" then
        local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(id)
        if not Public(info) or type(info) ~= "table" then return nil, nil end
        local tooltip = PublicID(info.overrideTooltipSpellID)
        local override = PublicID(info.overrideSpellID)
        local base = PublicID(info.spellID)
        local shown = tooltip or override or base
        return shown and SafeSpellName(shown) or nil, base or shown, override, tooltip
    end
    return nil, id
end

local function ActiveSpecKey()
    local index = C_SpecializationInfo.GetSpecialization()
    if Public(index) and type(index) == "number" and index > 0 then
        local id = C_SpecializationInfo.GetSpecializationInfo(index)
        if Public(id) and type(id) == "number" and id > 0 then return Suite.CDM.PlayerSpecKey(id) end
    end
    return nil
end

local function PushCDMEntry(rows, page, config, tracked, slot, key, name, id, extra1, extra2)
    if not (slot and key and name and name ~= "") then return end
    local dedupe = slot .. "\031" .. key
    if tracked[dedupe] then return end
    tracked[dedupe] = true
    tracked[key] = true
    local barName = CDMBarLabel(config, slot)
    local kw, seen = {}, {}
    AddUnique(kw, seen, name)
    if id then AddUnique(kw, seen, tostring(id)) end
    if extra1 then AddUnique(kw, seen, tostring(extra1)) end
    if extra2 then AddUnique(kw, seen, tostring(extra2)) end
    AddUnique(kw, seen, barName)
    AddBoth(kw, seen, "Cooldown Manager")
    AddUnique(kw, seen, "cdm")
    AddUnique(kw, seen, "cooldown")
    rows[#rows + 1] = {
        pageKey = page.key, kind = "button", label = name,
        section = barName, sectionId = "suite_cooldownManager_spells",
        suiteModuleId = "cooldownManager",
        prepareKind = "suiteCDMSpellEntry",
        prepareValue = slot .. ":" .. key,
        keywords = kw,
    }
end

local function AppendCDMTrackedRows(rows, page, cdm, config, tracked, checkpoint)
    if S.CooldownManagerBarEntries then
        for _, info in ipairs(cdm.SLOTS) do
            if checkpoint then checkpoint() end
            local slot = info.key
            local entries = S.CooldownManagerBarEntries(slot)
            for i = 1, type(entries) == "table" and #entries or 0 do
                local entry = entries[i]
                local name = PlainString(entry and entry.name)
                local _, id, extra1, extra2 = ResolveCDMEntryInfo(entry and entry.key)
                PushCDMEntry(rows, page, config, tracked, slot, entry and entry.key, name, id, extra1, extra2)
            end
        end
        return
    end
    -- Before the runtime loads, follow Resolve.ListOf: custom bars use
    -- their shared list only when sharing is enabled for that bar.
    local decoded = cdm.Codec.DecodeLists(config.listsData)
    local specSlots = decoded.specs[ActiveSpecKey()]
    for _, info in ipairs(cdm.SLOTS) do
        if checkpoint then checkpoint() end
        local slot, lists = info.key, specSlots
        if info.custom and config[cdm.KEYS[slot].shareContents] then lists = decoded.shared end
        local list = lists and lists[slot]
        for i = 1, type(list) == "table" and #list or 0 do
            local key = list[i]
            local name, id, extra1, extra2 = ResolveCDMEntryInfo(key)
            PushCDMEntry(rows, page, config, tracked, slot, key, name, id, extra1, extra2)
        end
    end
end

local function AppendCDMCatalogRows(rows, page, cdm, tracked, checkpoint)
    if not (S.CooldownManagerCatalogEntries and cdm.FAMILY) then return end
    local addLabel = Tr("Add spells")
    local catalogAdded = 0
    for _, family in ipairs({ cdm.FAMILY.COOLDOWN, cdm.FAMILY.AURA }) do
        local catalog = S.CooldownManagerCatalogEntries(family)
        for i = 1, type(catalog) == "table" and #catalog or 0 do
            if checkpoint then checkpoint() end
            local entry = catalog[i]
            local key = entry and entry.key
            local name = PlainString(entry and entry.name)
            if key and name and not tracked[key] and not entry.slot and catalogAdded < 80 then
                tracked[key] = true
                catalogAdded = catalogAdded + 1
                local _, id, extra1, extra2 = ResolveCDMEntryInfo(key)
                local kw, seen = {}, {}
                AddUnique(kw, seen, name)
                if id then AddUnique(kw, seen, tostring(id)) end
                if extra1 then AddUnique(kw, seen, tostring(extra1)) end
                if extra2 then AddUnique(kw, seen, tostring(extra2)) end
                AddBoth(kw, seen, "Cooldown Manager")
                AddBoth(kw, seen, "Add spells")
                AddUnique(kw, seen, "cdm")
                rows[#rows + 1] = {
                    pageKey = page.key, kind = "button", label = name,
                    section = addLabel, sectionId = "suite_cooldownManager_spells",
                    suiteModuleId = "cooldownManager",
                    prepareKind = "suiteCDMSpellPick",
                    prepareValue = key,
                    keywords = kw,
                }
            end
        end
    end
end

local function AppendCDMRows(rows, pagesByKey, checkpoint)
    local page = pagesByKey.suite_cooldownManager
    local cdm = Suite.CDM
    if not (page and cdm and P.Available("cooldownManager")) then return end
    local config = S.Config("cooldownManager")
    local tracked = {}
    AppendCDMTrackedRows(rows, page, cdm, config, tracked, checkpoint)
    AppendCDMCatalogRows(rows, page, cdm, tracked, checkpoint)
end

local function AppendNameplatesAuraRows(rows, pagesByKey, checkpoint)
    local page = pagesByKey.suite_nameplates
    local colors = Suite.NameplateAuraColors
    local display = Suite.NameplateAuraDisplay
    if not (page and P.Available("nameplates")) then return end
    local config = S.Config("nameplates")
    local sectionId = "suite_nameplates_auraWorkspace"
    local auraTitle = Tr("Auras")
    local Key = Suite.NameplateKinds.Key
    local seenIDs = {}
    local function PushAura(id, english, ruleKey, extraWord)
        id = tonumber(id)
        if not id or id <= 0 or seenIDs[id] then return end
        seenIDs[id] = true
        local live = SafeSpellName(id)
        local label = live or english
        if not label or label == "" then return end
        local kw, seen = {}, {}
        AddUnique(kw, seen, english)
        AddUnique(kw, seen, live)
        AddUnique(kw, seen, tostring(id))
        AddBoth(kw, seen, "Nameplates")
        AddBoth(kw, seen, "Auras")
        AddUnique(kw, seen, extraWord)
        rows[#rows + 1] = {
            pageKey = page.key, kind = "button", label = label,
            section = auraTitle, sectionId = sectionId,
            suiteModuleId = "nameplates", suiteRuleKey = ruleKey,
            prepareKind = "suiteSpellTarget",
            prepareValue = "nameplates:" .. ruleKey .. ":" .. sectionId,
            keywords = kw,
        }
    end
    -- Saved DoTs come first: a suggestion saved only for neutral plates opens the neutral colors.
    for _, kind in ipairs(DOT_KINDS) do
        for _, bucket in pairs(colors.Decode(config[Key(kind, "auraColorsData")])) do
            for _, entry in ipairs(bucket) do
                if checkpoint then checkpoint() end
                PushAura(entry.id, nil, Key(kind, "auraColorsEnabled"), "dot")
            end
        end
    end
    for _, item in ipairs(colors.Suggestions()) do
        if checkpoint then checkpoint() end
        if type(item) == "table" then PushAura(item.id, item.name, Key("enemy", "auraColorsEnabled"), "dot") end
    end
    for _, scope in ipairs(display.Scopes) do
        for _, container in ipairs(display.Containers) do
            if checkpoint then checkpoint() end
            local listKey = display.ListKey(scope, container)
            local raw = listKey and config[listKey]
            if type(raw) == "string" and raw ~= "" then
                for _, id in ipairs(display.IDs(raw)) do
                    PushAura(id, nil, listKey, "tracked aura")
                end
            end
        end
    end
end

local function AppendQoLSpellRows(rows, pagesByKey, checkpoint)
    local byId = {}
    -- The page catalog is lazy. Search must work before the editor content has loaded.
    local view, features = P.QoLView, P.QualityOfLifeSearchFeatures
    if view and features then
        for _, feature in ipairs(features) do byId[feature.id] = feature end
    end
    for _, item in ipairs(QOL_SPELL_SHORTCUTS) do
        if checkpoint then checkpoint() end
        local feature = byId[item.id]
        local spec = P.catalog[item.id]
        local pageKey = (feature and view.GetFeaturePage(feature))
            or P.QoLOwners.PageFor(item.id)
            or (spec and spec.page)
        local extension = (pageKey == "gameplay" and P.GameplayPage.registered) or pageKey == "opt_misc"
        if spec and pageKey and (pagesByKey[pageKey] or extension) and P.Available(item.id) then
            local live = SafeSpellName(item.spell)
            local label = live or item.english
            local switchKey = feature and feature.switch or "enabled"
            local sectionId = feature and ("suite_qualityOfLife_" .. feature.id .. "_" .. feature.sections[1])
                or (pageKey .. "_" .. item.id .. "_module")
            local kw, seen = {}, {}
            AddUnique(kw, seen, item.english)
            AddUnique(kw, seen, live)
            AddUnique(kw, seen, tostring(item.spell))
            AddBoth(kw, seen, feature and feature.title or spec.title)
            AddBoth(kw, seen, "Quality of Life")
            rows[#rows + 1] = {
                pageKey = pageKey, kind = "button", label = label,
                section = feature and view.FeatureTitle(feature) or Tr(spec.title),
                sectionId = sectionId,
                suiteModuleId = item.id, suiteModuleSwitch = true,
                prepareKind = "suiteSpellTarget",
                prepareValue = item.id .. ":" .. switchKey .. ":" .. sectionId,
                keywords = kw,
            }
        end
    end
end

function P.AppendSpellSearchRows(rows, pagesByKey, checkpoint)
    AppendBuffReminderRows(rows, pagesByKey, checkpoint)
    AppendCDMRows(rows, pagesByKey, checkpoint)
    AppendNameplatesAuraRows(rows, pagesByKey, checkpoint)
    AppendQoLSpellRows(rows, pagesByKey, checkpoint)
end

-- Every setting the rows above are built from, by module.
local function SpellSettings()
    local list, catalog = {}, P.catalog
    if catalog.buffReminders then list[1] = { id = "buffReminders", keys = { "spellIDs", "items" }, seen = {} } end
    if catalog.cooldownManager then
        local keys = { "listsData", "spellsData", "variantLists", "raidEssentials" }
        for _, bar in pairs(Suite.CDM.KEYS) do
            for _, suffix in ipairs({ "name", "on", "kind", "shareContents" }) do keys[#keys + 1] = bar[suffix] end
        end
        list[#list + 1] = { id = "cooldownManager", keys = keys, seen = {} }
    end
    if catalog.nameplates then
        local keys, display = {}, Suite.NameplateAuraDisplay
        for _, kind in ipairs(DOT_KINDS) do keys[#keys + 1] = Suite.NameplateKinds.Key(kind, "auraColorsData") end
        for _, scope in ipairs(display.Scopes) do
            for _, container in ipairs(display.Containers) do keys[#keys + 1] = display.ListKey(scope, container) end
        end
        list[#list + 1] = { id = "nameplates", keys = keys, seen = {} }
    end
    return list
end

local spellSettings, lastSpec, lastFeed
-- Compares the values themselves: equal strings are one object in Lua, so a long list costs one comparison.
function P.SpellSearchContextChanged()
    local first = not spellSettings
    if first then spellSettings = SpellSettings() end
    local spec, feed = ActiveSpecKey(), S.CooldownManagerBarEntries
    local changed = spec ~= lastSpec or feed ~= lastFeed
    lastSpec, lastFeed = spec, feed
    for _, module in ipairs(spellSettings) do
        local config, keys, seen = S.Config(module.id), module.keys, module.seen
        for i = 1, #keys do
            local value = config[keys[i]]
            if seen[i] ~= value then seen[i], changed = value, true end
        end
    end
    return changed and not first
end

local function ResolveSpellTarget(pageKey, target)
    if type(target) ~= "table" or target.prepareKind ~= "suiteSpellTarget" then return end
    if P.Combat() then return false end
    local value = tostring(target.prepareValue or "")
    local id, ruleKey, sectionId = value:match("^([^:]+):([^:]+):(.+)$")
    if not (id and ruleKey and sectionId) then return false end
    if id == "buffReminders" and ruleKey == "composer" then
        return pageKey, { sectionId = sectionId, label = target.label }
    end
    local resolved = {
        pageKey = pageKey,
        settingKey = "msufsuite." .. id .. "." .. ruleKey,
        sectionId = sectionId,
        label = target.label,
    }
    if id == "nameplates" and P.LoadEditors() then
        local nextPage, nextTarget, nextRoute = P.NameplatesSearchHost.ResolveTarget(pageKey, resolved)
        if nextPage then return nextPage, nextTarget, nextRoute end
    end
    return pageKey, resolved
end

Suite.HostBridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite.SpellTarget", ResolveSpellTarget)
