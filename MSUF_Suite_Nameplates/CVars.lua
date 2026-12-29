local _, private = ...
local NS, S = private.NS, private.Suite
local Mode, Key = private.Mode, private.Key
local KEEP, SHOW, CUSTOMIZE, HIDE = Mode.KEEP, Mode.SHOW, Mode.CUSTOMIZE, Mode.HIDE
local Skinned = NS.NameplateKinds.Skinned
local Style = NS.NameplateStyle
-- The Blizzard nameplate CVars the Suite settings choose. Choice 1 of each
-- setting keeps Blizzard's value: the context hands back what it changed.
local CVars = {}
private.CVars = CVars

local function Restore(key)
    S.RestoreCVar("nameplates", key)
end

-- Blizzard stores array settings as a version byte plus six-bit data bytes,
-- not as decimal masks. Replaces the lowest `width` bits and keeps the
-- version and every other flag. adopt: see Context:CVar (Runtime.lua).
local function LowBits(module, key, mask, width, adopt)
    local current = C_CVar.GetCVar(key)
    local flags = Style.CVarFlags(current)
    if flags == nil then return end
    local span = 2 ^ width
    local nextFlags = flags - flags % span + mask
    local tail = current:sub(3)
    local value = current:sub(1, 1)
    if nextFlags > 0 or #tail > 0 then value = value .. string.char(64 + nextFlags) .. tail end
    module.context:CVar(key, value, adopt)
end

-- Several settings that each choose one flag of the same array CVar, flag i
-- from settings[i]: Keep takes Blizzard's own flag (the one under the Suite's
-- last write, or the live one after an edit in Blizzard's options), Show sets
-- it, Hide clears it. A name-only category always gets a full plate: a
-- simplified one hides every name but the target's, and a Name only plate
-- shows nothing else.
local function Flags(module, key, settings, c, full)
    local custom = false
    for i = 1, #settings do
        if (c[settings[i]] or KEEP) ~= KEEP or full and full[i] then custom = true end
    end
    if not custom then return Restore(key) end
    local current = C_CVar.GetCVar(key)
    local flags = Style.CVarFlags(current)
    if flags == nil then return end
    local baseline = S.CVarBaseline("nameplates", key, current)
    local native, mask = Style.CVarFlags(baseline) or flags, 0
    for i = 1, #settings do
        local mode, bit = c[settings[i]] or KEEP, 2 ^ (i - 1)
        local forced = full and full[i]
        local on = mode == SHOW and not forced
        if mode == KEEP and not forced then
            on = math.floor(native / bit) % 2 == 1
        end
        if on then mask = mask + bit end
    end
    -- After such an edit the live value is also the one to hand back later.
    LowBits(module, key, mask, #settings, baseline == current)
end

-- Blizzard's NamePlateStackType and NamePlateSimplifiedType flags, in order.
local STACKING = { "plateStackEnemy", "plateStackFriendly" }
local SIMPLIFIED = { "plateSimpleMinion", "plateSimpleMinus", "plateSimpleFriendlyPlayer", "plateSimpleFriendlyNpc" }
local function Visibility(module, c, enemyText)
    Flags(module, "nameplateStackingTypes", STACKING, c)
    local playerNames = c.friendlySkinEnabled ~= false
        and (c.friendlyNamesOnly == Mode.ALL_NAMES_ONLY or c.friendlyNamesOnly == Mode.GROUP_NAMES_ONLY)
    -- Blizzard can use either friendly simplification bit for NPCs, including
    -- reaction-neutral NPCs and UnitTreatAsPlayerForDisplay. Minion and minus
    -- are independent of friendship. Simplified plates hide unselected names.
    local friendlyNPCNames = c.friendlyNpcSkinEnabled ~= false and NS.NameplateExtensions
        and c.friendlyNPCs == NS.NameplateExtensions.NPC_PLATE_NAME_ONLY
    local friendlyTemplates = friendlyNPCNames or c.neutralSkinEnabled ~= false and c.neutralPlateNameOnly
    local minor = friendlyTemplates or c.enemySkinEnabled ~= false and c.enemyPlateNameOnly
        or enemyText and (c.enemySkinEnabled ~= false or c.neutralSkinEnabled ~= false)
    local full = { minor, minor, playerNames or friendlyTemplates, friendlyTemplates }
    Flags(module, "nameplateSimplifiedTypes", SIMPLIFIED, c, full)
    if minor or playerNames then
        module.context:CVar("nameplateForceShowUnitName", "1")
    else
        Restore("nameplateForceShowUnitName")
    end
end

-- A three-way choice: keep Blizzard's value, write on (SHOW) or off.
local function Toggle(module, mode, key)
    if mode == KEEP then
        Restore(key)
    else
        module.context:CVar(key, mode == SHOW and "1" or "0")
    end
end

local function Size(module, c)
    if c.targetScaleEnabled then
        module.context:CVar("nameplateSelectedScale", tostring(Style.Decor.TargetScale(c)))
    else
        Restore("nameplateSelectedScale")
    end
    if c.nativeStyle == KEEP then
        Restore("nameplateStyle")
    elseif c.nativeStyle then
        module.context:CVar("nameplateStyle", tostring(c.nativeStyle - 2))
    end
    if c.nativeSize == KEEP then
        Restore("nameplateSize")
    elseif c.nativeSize then
        module.context:CVar("nameplateSize", tostring(c.nativeSize - 1))
    end
end

-- Blizzard's rarity icon is bit 3 of the same CVar as the two health text
-- flags. Compose one write so either control preserves the other.
local function InfoDisplay(module, c)
    local textMode = c.enemy and Skinned.hostile and c.enemyTextMode or KEEP
    local rarityMode = c.enemy and Skinned.hostile and c.enemyRarityIcon or KEEP
    if textMode == KEEP and (rarityMode == KEEP or module.infoTextApplied) then Restore("nameplateInfoDisplay") end
    if textMode ~= KEEP or rarityMode ~= KEEP then
        local current = C_CVar.GetCVar("nameplateInfoDisplay")
        -- After a reload the CVar still holds the Suite's own flags: Keep reads the ones under them.
        local baseline = S.CVarBaseline("nameplates", "nameplateInfoDisplay", current)
        local flags = Style.CVarFlags(baseline) or Style.CVarFlags(current)
        if flags ~= nil then
            local textBits = textMode == KEEP and flags % 4 or (textMode - 1) % 4
            local currentRarity = flags % 8 - flags % 4
            if rarityMode ~= KEEP and module.rarityBefore == nil then module.rarityBefore = currentRarity end
            local rarityBit = rarityMode == KEEP and (module.rarityBefore or currentRarity)
                or (rarityMode == SHOW and 4 or 0)
            LowBits(module, "nameplateInfoDisplay", textBits + rarityBit, 3, baseline == current) -- as in Flags
            if rarityMode == KEEP then module.rarityBefore = nil end
        end
    else
        module.rarityBefore = nil
    end
    module.infoTextApplied = textMode ~= KEEP
end

local function Casts(module, c)
    local castEnabled = not Skinned.any and KEEP or c.enemyCastEnabled
    if castEnabled == KEEP then
        Restore("nameplateShowCastBars")
    else
        module.context:CVar("nameplateShowCastBars", castEnabled == HIDE and "0" or "1")
    end
    if c.enemyCastDisplay == KEEP or not Skinned.any then
        Restore("nameplateCastBarDisplay")
    else
        local mask = (c.enemyCastSpellName and 1 or 0)
            + (c.enemyCastSpellIcon and 2 or 0)
            + (c.enemyCastSpellTarget and 4 or 0)
            + (c.enemyCastImportant and 8 or 0)
            + (c.enemyCastTargetHighlight and 16 or 0)
        LowBits(module, "nameplateCastBarDisplay", mask, 5)
    end
end

local function Auras(module, c)
    for _, group in ipairs(Style.AuraGroups) do
        local keys, key = Key[group.key], group.cvar
        local styled = group.key == "enemyNpc" and Skinned.hostile or Skinned[NS.NameplateKinds.OfUnit[group.key]]
        if not styled or c[keys.AuraMode] ~= CUSTOMIZE then
            Restore(key)
        else
            local mask = (c[keys.Buffs] and 1 or 0) + (c[keys.Debuffs] and 2 or 0) + (c[keys.Control] and 4 or 0)
            LowBits(module, key, mask, 3)
        end
    end
    Toggle(module, not Skinned.friendlyNpc and KEEP or c.friendlyNpcDebuffs, "nameplateShowDebuffsOnFriendly")
    if not Skinned.any or c.auraScaleMode ~= CUSTOMIZE then
        Restore("nameplateAuraScale")
    else
        module.context:CVar("nameplateAuraScale", string.format("%.1f", c.auraScalePercent / 100))
    end
    if Skinned.any and (c.auraDebuffPadding or -1) >= 0 then
        module.context:CVar("nameplateDebuffPadding", tostring(c.auraDebuffPadding))
    else
        Restore("nameplateDebuffPadding")
    end
end

-- Keep Blizzard's health-color bit and any future flags. The Suite
-- role-color overlay is independent of both native warning modes.
local function Signals(module, c)
    if not Skinned.hostile or c.threatSignalMode ~= CUSTOMIZE then
        Restore("nameplateThreatDisplay")
    elseif Style.CVarFlags(C_CVar.GetCVar("nameplateThreatDisplay")) then
        LowBits(module, "nameplateThreatDisplay", (c.threatHighlight and 1 or 0) + (c.threatFlash and 2 or 0), 2)
    end
    local blizzard = not Skinned.any
    Toggle(module, blizzard and KEEP or c.softTargetEnemy, "SoftTargetIconEnemy")
    Toggle(module, blizzard and KEEP or c.softTargetFriend, "SoftTargetIconFriend")
    Toggle(module, blizzard and KEEP or c.softTargetInteract, "SoftTargetIconInteract")
    Toggle(module, blizzard and KEEP or c.softTargetIconGate, "SoftTargetNameplateSize")
end

-- Settings without a Blizzard look exception: { setting, CVar }.
local CHOICES = {
    { "classColors", "ShowClassColorInNameplate" },
    { "classColors", "nameplateShowClassColor" },
    { "classColors", "nameplateShowFriendlyClassColor" },
    { "friendlyNameClassColor", "nameplateUseClassColorForFriendlyPlayerUnitNames" },
    { "friendlyRealm", "nameplateShowFriendlyRealmName" },
    { "personalAuras", "nameplateShowAllPersonalAuras" },
    { "playerGuildNames", "UnitNamePlayerGuild" },
    { "playerTitles", "UnitNamePlayerPVPTitle" },
    { "plateShowAll", "nameplateShowAll" },
    { "plateEnemyMinions", "nameplateShowEnemyMinions" },
    { "plateEnemyMinus", "nameplateShowEnemyMinus" },
    { "plateFriendlyMinions", "nameplateShowFriendlyPlayerMinions" },
    { "plateOffscreen", "nameplateShowOffscreen" },
    -- The combined minion choices above keep applying; these set each kind alone.
    { "plateEnemyGuardians", "nameplateShowEnemyGuardians" },
    { "plateEnemyTotems", "nameplateShowEnemyTotems" },
    { "plateFriendlyGuardians", "nameplateShowFriendlyPlayerGuardians" },
    { "plateFriendlyTotems", "nameplateShowFriendlyPlayerTotems" },
    { "plateClampTarget", "clampTargetNameplateToScreen" },
}

local PET_WORLD_NAMES_ONLY = 4
local function PetDisplay(module, mode, plateCVar, nameCVar)
    mode = mode or KEEP
    if mode == PET_WORLD_NAMES_ONLY then
        Toggle(module, HIDE, plateCVar)
        Toggle(module, SHOW, nameCVar)
    else
        Toggle(module, mode, plateCVar)
        Toggle(module, mode == HIDE and HIDE or KEEP, nameCVar)
    end
end

-- Friendly plates inside an instance are forbidden to addons, and no Blizzard
-- CVar shows an NPC by its name alone. There Name only shows the world names
-- of NPC Names only while friendly NPCs are on (Roles.RefreshContext). The
-- lock is "names" then, "off" after the Suite switch turned them off, "plates"
-- while their native plates were off on entry, and nil outside an instance.
local NPC_PLATES = "nameplateShowFriendlyNpcs"
local function NpcLock(module, nameOnly, npcs, was)
    if not nameOnly or private.Roles.inInstance ~= true then return nil end
    if not npcs then return "off" end
    if was == "names" or was == "off" or module.friendlyNpcNamesOnly then return "names" end
    -- Entry: the native value under any override of the Suite's own.
    local current = C_CVar.GetCVar(NPC_PLATES)
    if not NS.Public(current) or type(current) ~= "string" then return "plates" end
    local before = S.CVarBaseline("nameplates", NPC_PLATES, current) or current
    return (tonumber(before) or 0) > 0 and "names" or "plates"
end

local function Names(module, c)
    -- Names only for party / raid (group members keep their bar) uses the same CVar.
    local namesOnly = c.friendlyNamesOnly or KEEP
    local playerNames = namesOnly == Mode.ALL_NAMES_ONLY or namesOnly == Mode.GROUP_NAMES_ONLY
    if namesOnly == KEEP then
        Restore("nameplateShowOnlyNameForFriendlyPlayerUnits")
    else
        module.context:CVar("nameplateShowOnlyNameForFriendlyPlayerUnits", playerNames and "1" or "0")
    end
    for i = 1, #CHOICES do
        local choice = CHOICES[i]
        local mode = c[choice[1]] or KEEP
        -- Names only shows the bare name: its realm too only on an explicit Show.
        if playerNames and mode == KEEP and choice[1] == "friendlyRealm" then mode = HIDE end
        Toggle(module, mode, choice[2])
    end
    PetDisplay(module, c.plateEnemyPets, "nameplateShowEnemyPets", "UnitNameEnemyPetName")
    PetDisplay(module, c.plateFriendlyPets, "nameplateShowFriendlyPlayerPets", "UnitNameFriendlyPetName")
    local X, npcs = NS.NameplateExtensions, c.friendlyNpcSkinEnabled ~= false
    local nameOnly = X ~= nil and c.friendlyNPCs == X.NPC_PLATE_NAME_ONLY
    local was = module.friendlyNpcNamesOnly ~= nil and module.npcLock or nil
    local lock = NpcLock(module, nameOnly, npcs, was)
    local worldNames = npcs and (c.friendlyNPCs == Mode.NPC_NAMES_ONLY or lock == "names")
    -- Only a deliberate change from Off to On enables the shared native lane.
    -- Preserve the player's V key on refresh, login and instance changes.
    local enemy, neutral = c.enemySkinEnabled ~= false, c.neutralSkinEnabled ~= false
    if not enemy and not neutral then
        Toggle(module, HIDE, "nameplateShowEnemies")
    elseif enemy and module.enemyOn == false or neutral and module.neutralOn == false then
        S.CommitCVar("nameplates", "nameplateShowEnemies", "1")
    else
        Restore("nameplateShowEnemies")
    end
    module.enemyOn, module.neutralOn = enemy, neutral
    if c.friendlySkinEnabled == false then
        Toggle(module, HIDE, "nameplateShowFriendlyPlayers")
    else
        S.ForgetCVar("nameplates", "nameplateShowFriendlyPlayers")
    end
    if not npcs or worldNames then
        Toggle(module, HIDE, NPC_PLATES)
    elseif nameOnly and was == "names" and not lock then
        -- Out of the instance Name only shows its plates again.
        S.CommitCVar("nameplates", NPC_PLATES, "1")
    else
        -- The first pass hands back an override a crash or reload left behind.
        if module.friendlyNpcNamesOnly ~= false then Restore(NPC_PLATES) end
        S.ForgetCVar("nameplates", NPC_PLATES)
    end
    module.friendlyNpcNamesOnly, module.npcLock = worldNames, lock
    -- Blizzard's NPC Names = All (SettingsDefinitions_Frame/Nameplates.lua).
    Toggle(module, worldNames and SHOW or KEEP, "UnitNameNPC")
end

-- The "Customize" pairs of Distance and stacking: { mode setting, number
-- setting, CVar, divisor from the shown unit (yards, percent) to the CVar's }.
local PERCENT = 100
local CUSTOM_VALUES = {
    { "plateMaxDistanceMode", "plateMaxDistance", "nameplateMaxDistance", 1 },
    { "plateOccludedMode", "plateOccludedPercent", "nameplateOccludedAlphaMult", PERCENT },
    { "plateSpacingMode", "plateOverlapV", "nameplateOverlapV", PERCENT },
    { "plateSpacingMode", "plateOverlapH", "nameplateOverlapH", PERCENT },
    { "plateInsetMode", "plateTopInset", "nameplateOtherTopInset", PERCENT },
    { "plateInsetMode", "plateBottomInset", "nameplateOtherBottomInset", PERCENT },
}
-- Its presets, { setting, CVar, value per choice }; choice 1 keeps Blizzard's.
-- Fade and shrink set the far end of Blizzard's range (nameplateMinAlpha 0.6,
-- nameplateMinScale 0.8): None, Subtle, Strong. Motion speed (0.025): Slow,
-- Fast, Instant. Neither touches the current target's scale or the dimming
-- of other plates (Size, Selection.lua): those are separate values.
local PRESETS = {
    { "plateFadeDistance", "nameplateMinAlpha", { [2] = 1, [3] = 0.8, [4] = 0.3, [5] = 0.6 } },
    { "plateShrinkDistance", "nameplateMinScale", { [2] = 1, [3] = 0.9, [4] = 0.6, [5] = 0.8 } },
    { "plateMotionSpeed", "nameplateMotionSpeed", { [2] = 0.01, [3] = 0.1, [4] = 1, [5] = 0.025 } },
}

local function Space(module, c)
    for i = 1, #CUSTOM_VALUES do
        local row = CUSTOM_VALUES[i]
        if c[row[1]] == CUSTOMIZE then
            module.context:CVar(row[3], tostring(c[row[2]] / row[4]))
        else
            Restore(row[3])
        end
    end
    for i = 1, #PRESETS do
        local row = PRESETS[i]
        local value = row[3][c[row[1]]]
        if value then module.context:CVar(row[2], tostring(value)) else Restore(row[2]) end
    end
end

-- Blizzard may lock CVars during combat: a write then waits for its end
-- (Skin.lua OnCombatEnded) instead of failing half applied.
function CVars.Apply(module)
    CVars.module = module
    if NS.InCombat() then
        module.cvarsPending = true
        return
    end
    -- The controller's queued refresh may run before the module's regen
    -- event. Reconcile the native action before either path reapplies Off.
    if module.friendlyVisibilityPending then NS.SyncFriendlyNameplates(module) end
    module.cvarsPending = nil
    local c = module.config
    Size(module, c)
    InfoDisplay(module, c)
    Visibility(module, c, module.infoTextApplied)
    Casts(module, c)
    Auras(module, c)
    Signals(module, c)
    local visibilityWriting = module.friendlyVisibilityWriting
    module.friendlyVisibilityWriting = true
    Names(module, c)
    NS.CaptureFriendlyNameplates(module)
    module.friendlyVisibilityWriting = visibilityWriting
    Space(module, c)
end

-- Blizzard's size and plate style as one number: a plate type with its own size compiles its text sizes and aura
-- rows relative to them (Layout.nativeBase: the pair the plans hold, nil while no type has its own size).
function CVars.NativeBase(config)
    local size = Style.NativeSizeChoice(config)
    return Style.ClassicNativePlate(config.nativeStyle) and -size or size
end

local function FollowNativeBase()
    local module, Layout = CVars.module, private.Layout
    if not module.active or not Layout.nativeBase or CVars.NativeBase(module.config) == Layout.nativeBase then return end
    Layout.Configure()
    module:RefreshTextColors(true)
end

-- A refresh compiles after its own writes (Skin.lua). Blizzard's options and a value handed back after combat change
-- the pair without one: compile once the native callbacks for that change have run.
function CVars.OnUpdate(owner, event, key)
    local name = key:lower()
    if name ~= "nameplatesize" and name ~= "nameplatestyle" then return NS.SyncFriendlyNameplates(owner, event, key) end
    if owner.active and private.Layout.nativeBase then owner.context:Coalesce(0, FollowNativeBase):Request() end
end

-- Entering or leaving an instance (Roles.RefreshContext) moves friendly NPC
-- Name only between its plates and world names (Names).
function CVars.InstanceChanged()
    local module, X = CVars.module, NS.NameplateExtensions
    if module and module.active and X and module.config.friendlyNPCs == X.NPC_PLATE_NAME_ONLY then
        CVars.Apply(module)
    end
end
