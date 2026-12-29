local _, P = ...
local ID = "nameplates"
local Style = P.Suite.NameplateStyle
local RuleRow = P.RuleRow
local GateControls = P.GateControls

-- Both the section switch and NPC display selector are deliberate visibility
-- actions. Keep their native write in the same history point as the settings.
function P.SetFriendlyNameplateVisibility(scope, on, values)
    local key = P.Suite.NameplateExtensions.SkinKeys[scope]
    local ok, reason
    P.WithHistory(P.catalog[ID].rules[key].label, "suite:nameplates." .. key, function()
        ok, reason = P.Suite.SetFriendlyNameplates(scope, on, values)
        return ok
    end)
    if ok == nil then ok, reason = false, "Finish combat before editing the suite" end
    P.feedback[ID] = not ok and reason or nil
    P.Refresh()
    return ok, reason
end

local function SyncSwitch(entry, read, keyFn, editWhileOff)
    local widget = entry.widget
    local function Sync()
        local checked = not not read()
        if (not not widget:GetChecked()) ~= checked then widget:SetChecked(checked) end
        P.W.SetControlEnabled(widget, P.RuleEnabled(ID, entry.rule, keyFn, false, editWhileOff))
    end
    Sync()
    widget:HookScript("OnShow", Sync)
end

function P.GateControls(ctx, id, entries, keyFn, editWhileOff)
    GateControls(ctx, id, entries, keyFn, editWhileOff)
    if id ~= ID then return end
    -- Nameplate controls can be built or shown between Menu2 refreshes.
    for _, entry in ipairs(entries) do
        local row = entry.row
        local read = entry.checked or row and row.kind == "toggle" and row.get
        if entry.widget and read then SyncSwitch(entry, read, keyFn, editWhileOff) end
    end
end

-- Stored choice 1 is the legacy inherited value. Display the live choice for
-- those profiles and write an explicit value only after the user edits it.
local switches = {
    plateShowAll = "nameplateShowAll", plateOffscreen = "nameplateShowOffscreen",
    plateEnemyMinions = "nameplateShowEnemyMinions", plateEnemyMinus = "nameplateShowEnemyMinus",
    plateEnemyGuardians = "nameplateShowEnemyGuardians",
    plateEnemyTotems = "nameplateShowEnemyTotems", plateFriendlyMinions = "nameplateShowFriendlyPlayerMinions",
    plateFriendlyGuardians = "nameplateShowFriendlyPlayerGuardians",
    plateFriendlyTotems = "nameplateShowFriendlyPlayerTotems", plateClampTarget = "clampTargetNameplateToScreen",
    enemyCastEnabled = "nameplateShowCastBars",
    friendlyNpcDebuffs = "nameplateShowDebuffsOnFriendly", friendlyNameClassColor = "nameplateUseClassColorForFriendlyPlayerUnitNames",
    friendlyRealm = "nameplateShowFriendlyRealmName", playerGuildNames = "UnitNamePlayerGuild", playerTitles = "UnitNamePlayerPVPTitle",
    classColors = "nameplateShowClassColor", softTargetEnemy = "SoftTargetIconEnemy",
    softTargetFriend = "SoftTargetIconFriend", softTargetInteract = "SoftTargetIconInteract", softTargetIconGate = "SoftTargetNameplateSize",
}
local dependent
local function PrepareDependent()
    if dependent then return end
    dependent = {
        threatFlash = { "threatSignalMode", "nameplateThreatDisplay", 2 },
        threatHighlight = { "threatSignalMode", "nameplateThreatDisplay", 1 },
    }
    for index, key in ipairs({ "enemyCastSpellName", "enemyCastSpellIcon", "enemyCastSpellTarget", "enemyCastImportant",
        "enemyCastTargetHighlight" }) do dependent[key] = { "enemyCastDisplay", "nameplateCastBarDisplay", index } end
    for _, group in ipairs(Style.AuraGroups) do
        for key, bit in pairs(Style.AuraBits) do
            dependent[group.key .. key] = { group.key .. "AuraMode", group.cvar, bit, key }
        end
    end
end

local modes = { enemyCastDisplay = true, threatSignalMode = true, auraScaleMode = true,
    plateMaxDistanceMode = true, plateOccludedMode = true, plateSpacingMode = true, plateInsetMode = true }
for _, group in ipairs(Style.AuraGroups) do modes[group.key .. "AuraMode"] = true end

local labels = { enemyCastDisplay = "Customize castbar details", threatSignalMode = "Customize aggro indicators",
    auraScaleMode = "Set aura icon size", plateMaxDistanceMode = "Set maximum distance", plateOccludedMode = "Dim plates behind walls",
    plateSpacingMode = "Set stacked plate spacing", plateInsetMode = "Set screen edge margins" }

local function NativeFlag(cvar, bit, fallback)
    if bit then return Style.NativeBit(cvar, bit, fallback) end
    return Style.NativeToggle(cvar, fallback)
end

local function Number(cvar)
    local value = C_CVar.GetCVar(cvar)
    if P.Suite.Public(value) and (type(value) == "string" or type(value) == "number") then return tonumber(value) end
end

local function ModeChoice(key)
    if key == "friendlyNamesOnly" then return Style.NativeToggle("nameplateShowOnlyNameForFriendlyPlayerUnits", false) and 2 or 4 end
    if key == "enemyTextMode" then
        local flags = Style.CVarFlags(C_CVar.GetCVar("nameplateInfoDisplay"))
        local mode = flags and flags % 4 or 0
        return mode == 0 and 5 or mode + 1
    end
    if key == "nativeStyle" then return math.max(2, math.min(8, (Number("nameplateStyle") or 0) + 2)) end
    if key == "nativeSize" or key:match("PlateSize$") then
        local base = key ~= "nativeSize" and P.Get(ID, "nativeSize") or 1
        if base and base > 1 then return base end
        return math.max(2, math.min(6, (Number("nameplateSize") or 2) + 1))
    end
    if key:match("SelectionBorder$") or key:match("SelectionDim$") then return 4 end
    if key == "plateFadeDistance" then
        local opacity = Number("nameplateMinAlpha") or 0.6
        return opacity >= 1 and 2 or opacity < 0.6 and 4 or opacity > 0.6 and 3 or 5
    end
    if key == "plateShrinkDistance" then
        local scale = Number("nameplateMinScale") or 0.8
        return scale >= 1 and 2 or scale < 0.8 and 4 or scale > 0.8 and 3 or 5
    end
    if key == "plateMotionSpeed" then
        local speed = Number("nameplateMotionSpeed") or 0.025
        return speed >= 1 and 4 or speed >= 0.1 and 3 or speed <= 0.01 and 2 or 5
    end
    if key == "personalAuras" then return Style.NativeToggle("nameplateShowAllPersonalAuras", false) and 2 or 3 end
    local bit = ({ plateStackEnemy = 1, plateStackFriendly = 2 })[key]
    if bit then return NativeFlag("nameplateStackingTypes", bit, false) and 2 or 3 end
    bit = ({ plateSimpleMinion = 1, plateSimpleMinus = 2, plateSimpleFriendlyPlayer = 3, plateSimpleFriendlyNpc = 4 })[key]
    if bit then return NativeFlag("nameplateSimplifiedTypes", bit, false) and 2 or 3 end
    return 2
end

local function ToggleRow(row, key, get, set)
    row.kind, row.values = "toggle", nil
    row.get, row.set = get, set
    row.label = P.Tr(labels[key] or row.label)
end

local function NativeFlags(mode)
    local values = {}
    for key, source in pairs(dependent) do
        if source[1] == mode then values[key] = NativeFlag(source[2], source[3], P.Get(ID, key)) end
    end
    return values
end

local function EditFlag(key, group, on)
    if group[4] then
        local switches = P.Suite.ProfileWorkbenchBridge.partSwitches[P.Suite.DB]
        if group[4] == "Debuffs" or switches and switches[group[1]] then
            return P.SetNameplateAuraFlags({ key }, on)
        end
    end
    if P.Get(ID, group[1]) == 2 then return P.Set(ID, key, on) end
    local values = NativeFlags(group[1])
    values[group[1]], values[key] = 2, on
    return P.SetMany(ID, values)
end

-- A part switch owns just its flag. Remember each group's mode and value, including mixed enemy groups.
function P.SetNameplateAuraFlags(keys, on)
    if P.Combat() then return false end
    PrepareDependent()
    local switches, db = P.Suite.ProfileWorkbenchBridge.partSwitches, P.Suite.DB
    local saved, values = P.Suite.CopyValue(switches[db] or {}), {}
    for _, key in ipairs(keys) do
        local mode = dependent[key][1]
        local state, currentMode = saved[mode], values[mode] or P.Get(ID, mode)
        if not state or currentMode ~= 2 then
            state = { mode = currentMode, before = {}, applied = {} }
            if state.mode ~= 2 then
                -- Custom mode owns the entire mask, even after the session's switches are gone.
                state.stored = {}
                for flag, native in pairs(NativeFlags(mode)) do
                    state.stored[flag], values[flag] = P.Get(ID, flag), native
                end
            end
            saved[mode] = state
        end
        local current = values[key]
        if current == nil then current = P.Get(ID, key) end
        if state.applied[key] ~= nil and state.applied[key] ~= on and current == state.applied[key]
            and (#keys > 1 or state.before[key] == on) then
            values[key] = state.before[key]
            state.applied[key], state.before[key] = nil, nil
        elseif state.applied[key] ~= on or current ~= on then
            state.before[key], state.applied[key], values[key] = current, on, on
        end
        values[mode] = 2
        if not next(state.applied) then
            if state.stored then
                for flag, stored in pairs(state.stored) do values[flag] = stored end
            end
            values[mode], saved[mode] = state.mode, nil
        end
    end
    local label = #keys == 1 and P.catalog[ID].rules[keys[1]].label or P.catalog[ID].title
    return P.WithHistory(P.Tr(label), "suite:nameplates.multiple", function()
        local before = switches[db]
        switches[db] = next(saved) and saved or nil
        local ok, reason = P.S.SetMany(ID, values)
        if not ok then switches[db] = before end
        P.Refresh()
        return ok, reason
    end, "provider:MSUF_Suite")
end

local function NeutralDisplay(row)
    row.get = function()
        if not P.Get(ID, "neutralPlateNameOnly") then return 1 end
        return (P.Get(ID, "neutralNameOnlyMode") or 1) + 1
    end
    P.MapDropdown(row, ID, "neutralPlateNameOnly", function(value)
        local choice = tonumber(value) or 1
        return { neutralPlateNameOnly = choice > 1, neutralNameOnlyMode = math.max(1, choice - 1) }
    end)
    return row
end

local function FriendlyDisplay(row, rule)
    local get = row.get
    local nameOnly = P.Suite.NameplateExtensions.NPC_PLATE_NAME_ONLY
    row.label = P.Tr("Display")
    row.values = function()
        return { { value = 2, text = P.Tr("Health bars") }, { value = nameOnly, text = P.Tr(rule.choices[nameOnly]) },
            { value = 4, text = P.Tr(rule.choices[4]) } }
    end
    row.get = function()
        local value = get()
        return (value == 4 or value == nameOnly) and value or 2
    end
    row.set = function(value)
        if P.Get(ID, "enabled") then
            return P.SetFriendlyNameplateVisibility("friendlyNpc", P.Suite.FriendlyNameplateShown("friendlyNpc"),
                { friendlyNPCs = value })
        end
        return P.SetMany(ID, { friendlyNPCs = value, friendlyNpcSkinEnabled = false })
    end
    return row
end

function P.RuleRow(page, id, rule, keyFn, ...)
    if page == "suite_nameplates" and P.NameplatesStatus.IsOffset(rule.key) then return end
    local row = RuleRow(page, id, rule, keyFn, ...)
    if id ~= ID or not row then return row end
    PrepareDependent()
    local key = keyFn and keyFn(rule.key) or rule.key
    if key == "enemyPlayerOpacity" or key == "enemyNpcOpacity" then
        local set = row.set
        row.set = function(value)
            P.NameplatesEditorTools.OpacitySample(P.NameplatesNav.ui, key)
            return set(value)
        end
    end
    if key == "neutralPlateNameOnly" then return NeutralDisplay(row) end
    if key == "friendlyNPCs" then return FriendlyDisplay(row, rule) end
    -- A plate type's smooth and chunked resource bar exclude each other.
    local peer = key:match("PowerSmooth$") and key:gsub("PowerSmooth$", "PowerChunked")
        or key:match("PowerChunked$") and key:gsub("PowerChunked$", "PowerSmooth")
    if peer then
        local set = row.set
        if key:match("PowerSmooth$") then
            local get = row.get
            row.get = function() return not P.Get(ID, peer) and get() end
        end
        row.set = function(on)
            if on then return P.SetMany(ID, { [key] = true, [peer] = false }) end
            return set(false)
        end
    end
    local group = dependent[key]
    if group then
        row.get = function()
            local stored = P.Get(ID, key)
            if P.Get(ID, group[1]) == 2 then return stored end
            return NativeFlag(group[2], group[3], stored)
        end
        row.set = function(on)
            local ok, reason = EditFlag(key, group, on == true)
            if ok then P.ShowNameplatesAuraSample(key) end
            return ok, reason
        end
        return row
    end
    local inherited = rule.choices and rule.choices[1]
    if inherited ~= "Keep Blizzard setting" and inherited ~= "Keep Blizzard settings" then return row end
    local get, set = row.get, row.set
    local cvar = switches[key]
    if cvar or key == "enemyRarityIcon" then
        ToggleRow(row, key, function()
            local mode = get()
            return mode == 2 or mode == 1 and NativeFlag(cvar or "nameplateInfoDisplay", not cvar and 3, false)
        end, function(on) return set(on and 2 or 3) end)
    elseif modes[key] then
        ToggleRow(row, key, function() return get() == 2 end, function(on) return set(on and 2 or 1) end)
    else
        local choices = {}
        for i = 2, #rule.choices do choices[#choices + 1] = { value = i, text = P.Tr(rule.choices[i]) } end
        row.values = function() return choices end
        row.get = function()
            local value = get()
            if value ~= 1 then return value end
            if rule.petNameCVar then
                if NativeFlag(rule.cvar, nil, false) then return 2 end
                return NativeFlag(rule.petNameCVar, nil, false) and 4 or 3
            end
            return ModeChoice(key)
        end
    end
    return row
end
