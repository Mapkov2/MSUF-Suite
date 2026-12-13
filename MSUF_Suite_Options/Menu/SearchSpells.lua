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
    { id = "battleRes", spell = 20484, english = "Rebirth" },
    { id = "battleRes", spell = 61999, english = "Raise Ally" },
    { id = "battleRes", spell = 20707, english = "Soulstone" },
    { id = "battleRes", spell = 391054, english = "Intercession" },
}

local CDM_SLOT_TITLES = {
    ess = "Essential Cooldowns", uti = "Utility Cooldowns", buf = "Tracked Buffs",
    bar = "Buff Bars", ext = "Received Buffs",
}

local function PlainString(value)
    if Public(value) and type(value) == "string" and value ~= "" then return value end
    return nil
end

local function SafeSpellName(spellID)
    spellID = tonumber(spellID)
    if not spellID or spellID <= 0 then return nil end
    if C_Spell and C_Spell.GetSpellName then
        local name = PlainString(C_Spell.GetSpellName(spellID))
        if name then return name end
    end
    if GetSpellInfo then
        local name = PlainString(GetSpellInfo(spellID))
        if name then return name end
    end
    return nil
end

local function SafeItemName(itemID)
    itemID = tonumber(itemID)
    if not itemID or itemID <= 0 then return nil end
    if C_Item and C_Item.GetItemNameByID then
        local name = PlainString(C_Item.GetItemNameByID(itemID))
        if name then return name end
    end
    return nil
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
    local isForever = Suite.Client and Suite.Client.isForever == true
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

local function AppendClassReminderRows(rows, page, spec, checkpoint)
    local isForever = Suite.Client and Suite.Client.isForever == true
    local classTitle = Tr("Class reminders")
    for _, item in ipairs(Suite.BuffReminderClassReminders or {}) do
        if checkpoint then checkpoint() end
        local plan = isForever and item.forever or (not isForever and item.retail or nil)
        if plan and spec.rules[item.key] then
            local ids, idSeen = {}, {}
            CollectPlanSpellIDs(plan, ids, idSeen)
            local addedNames = {}
            for i = 1, math.min(#ids, 8) do
                local id = ids[i]
                local live = SafeSpellName(id)
                if live and not addedNames[live] then
                    addedNames[live] = true
                    local kw, seen = {}, {}
                    AddUnique(kw, seen, live)
                    AddUnique(kw, seen, tostring(id))
                    AddBoth(kw, seen, item.label)
                    AddBoth(kw, seen, "Buff Reminders")
                    AddBoth(kw, seen, "Class reminders")
                    rows[#rows + 1] = {
                        pageKey = page.key, kind = "button", label = live,
                        section = classTitle, sectionId = "suite_buffReminders_classReminders",
                        suiteModuleId = "buffReminders", suiteRuleKey = item.key,
                        prepareKind = "suiteSpellTarget",
                        prepareValue = "buffReminders:" .. item.key .. ":suite_buffReminders_classReminders",
                        keywords = kw,
                    }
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

local function CDMBarLabel(config, slot)
    local keys = Suite.CDM and Suite.CDM.KEYS and Suite.CDM.KEYS[slot]
    local custom = keys and keys.name and config[keys.name]
    if type(custom) == "string" and custom ~= "" then return custom end
    return Tr(CDM_SLOT_TITLES[slot] or slot)
end

local function ResolveCDMEntryInfo(entryKey)
    local cdm = Suite.CDM
    if not (cdm and cdm.ValidEntryKey and cdm.ValidEntryKey(entryKey)) then return nil, nil end
    local kind, id = cdm.EntryKind(entryKey), cdm.EntryID(entryKey)
    if kind == "a" and cdm.AURA_GROUPS and cdm.AURA_GROUPS[id] then
        local group = cdm.AURA_GROUPS[id]
        return SafeSpellName(group.spell) or Tr(group.name), group.spell
    end
    if kind == "s" or kind == "a" or kind == "d" or kind == "g" then
        return SafeSpellName(id), id
    end
    if kind == "i" then return SafeItemName(id), id end
    return nil, id
end

local function ActiveSpecTag()
    if GetSpecialization and GetSpecializationInfo then
        local index = GetSpecialization()
        if Public(index) and type(index) == "number" and index > 0 then
            local id = GetSpecializationInfo(index)
            if Public(id) and type(id) == "number" and id > 0 then return tostring(id) end
        end
    end
    return nil
end

local function PushCDMEntry(rows, page, config, tracked, slot, key, name, id)
    if not (slot and key and name and name ~= "") then return end
    local dedupe = slot .. "\031" .. key
    if tracked[dedupe] then return end
    tracked[dedupe] = true
    tracked[key] = true
    local barName = CDMBarLabel(config, slot)
    local kw, seen = {}, {}
    AddUnique(kw, seen, name)
    if id then AddUnique(kw, seen, tostring(id)) end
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
        for _, info in ipairs(cdm.SLOTS or {}) do
            if checkpoint then checkpoint() end
            local slot = info.key
            local entries = S.CooldownManagerBarEntries(slot)
            for i = 1, type(entries) == "table" and #entries or 0 do
                local entry = entries[i]
                local name = PlainString(entry and entry.name)
                local _, id = ResolveCDMEntryInfo(entry and entry.key)
                PushCDMEntry(rows, page, config, tracked, slot, entry and entry.key, name, id)
            end
        end
        return
    end
    if not (cdm.Codec and cdm.Codec.DecodeLists) then return end
    local decoded = cdm.Codec.DecodeLists(config.listsData)
    local specTag = ActiveSpecTag()
    local specSlots = specTag and decoded.specs and decoded.specs[specTag] or nil
    if not specSlots and decoded.specs then
        for _, candidate in pairs(decoded.specs) do specSlots = candidate break end
    end
    for _, info in ipairs(cdm.SLOTS or {}) do
        if checkpoint then checkpoint() end
        local slot = info.key
        local list = (decoded.shared and decoded.shared[slot]) or (specSlots and specSlots[slot])
        for i = 1, type(list) == "table" and #list or 0 do
            local key = list[i]
            local name, id = ResolveCDMEntryInfo(key)
            PushCDMEntry(rows, page, config, tracked, slot, key, name, id)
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
                local _, id = ResolveCDMEntryInfo(key)
                local kw, seen = {}, {}
                AddUnique(kw, seen, name)
                if id then AddUnique(kw, seen, tostring(id)) end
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
    local dotRule = (Suite.NameplateKinds and Suite.NameplateKinds.Key("enemy", "auraColorsEnabled")) or "auraColorsEnabled"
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
    if colors and colors.Suggestions then
        for _, item in ipairs(colors.Suggestions()) do
            if checkpoint then checkpoint() end
            if type(item) == "table" then PushAura(item.id, item.name, dotRule, "dot") end
        end
    end
    if colors and colors.Decode then
        local saved = colors.Decode(config.auraColorsData)
        for _, bucket in pairs(type(saved) == "table" and saved or {}) do
            for _, entry in ipairs(type(bucket) == "table" and bucket or {}) do
                if type(entry) == "table" then PushAura(entry.id, entry.name, dotRule, "dot") end
            end
        end
    end
    if display and display.Scopes and display.Containers and display.ListKey and display.IDs then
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
end

local function AppendQoLSpellRows(rows, pagesByKey, checkpoint)
    local byId = {}
    for _, feature in ipairs(P.QualityOfLifeSearchFeatures or {}) do byId[feature.id] = feature end
    for _, item in ipairs(QOL_SPELL_SHORTCUTS) do
        if checkpoint then checkpoint() end
        local feature = byId[item.id]
        local spec = P.catalog[item.id]
        local pageKey = (feature and P.QoLView and P.QoLView.GetFeaturePage(feature))
            or (P.QoLOwners and P.QoLOwners.PageFor(item.id))
            or (spec and spec.page)
        local extension = (pageKey == "gameplay" and P.GameplayPage and P.GameplayPage.registered) or pageKey == "opt_misc"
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
                section = feature and P.QoLView and P.QoLView.FeatureTitle(feature) or Tr(spec.title),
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

local lastSpellStamp
local function BuildSpellStamp()
    local br = P.catalog.buffReminders and S.Config("buffReminders") or nil
    local cdm = P.catalog.cooldownManager and S.Config("cooldownManager") or nil
    local np = P.catalog.nameplates and S.Config("nameplates") or nil
    return table.concat({
        ActiveSpecTag() or "",
        br and (br.spellIDs or "") or "",
        br and (br.items or "") or "",
        cdm and tostring(#(cdm.listsData or "")) or "",
        cdm and tostring(#(cdm.spellsData or "")) or "",
        np and tostring(#(np.auraColorsData or "")) or "",
    }, "\031")
end

function P.SpellSearchContextChanged()
    local stamp = BuildSpellStamp()
    if lastSpellStamp == nil then
        lastSpellStamp = stamp
        return false
    end
    if stamp ~= lastSpellStamp then
        lastSpellStamp = stamp
        return true
    end
    return false
end

local function ResolveSpellTarget(pageKey, target)
    if type(target) ~= "table" or target.prepareKind ~= "suiteSpellTarget" then return end
    if P.Combat and P.Combat() then return false end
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
    if id == "nameplates" then
        if P.LoadEditors then P.LoadEditors() end
        if P.NameplatesSearchHost and P.NameplatesSearchHost.ResolveTarget then
            local nextPage, nextTarget, nextRoute = P.NameplatesSearchHost.ResolveTarget(pageKey, resolved)
            if nextPage then return nextPage, nextTarget, nextRoute end
        end
    end
    return pageKey, resolved
end

if Suite.HostBridge and Suite.HostBridge.RegisterSearchTargetResolver then
    Suite.HostBridge.RegisterSearchTargetResolver(P.M, "MSUF_Suite.SpellTarget", ResolveSpellTarget)
end
