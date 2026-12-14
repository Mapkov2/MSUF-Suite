local _, P = ...
local NS, S = P.NS, P.Suite
local R = P.BuffReminders
local IN_COMBAT = { inCombat = true }
-- The secure row hides in combat and releases all but its resume and compile listeners.
local M = R.NewState({})
local Public = S.Public
-- Keep resume and compile inputs subscribed across combat. Only the display
-- listeners need to be removed and re-registered on each combat transition.
local RETAINED_EVENTS = {
    "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED", "PLAYER_SPECIALIZATION_CHANGED",
    "ZONE_CHANGED_NEW_AREA", "BAG_UPDATE_DELAYED", "PLAYER_EQUIPMENT_CHANGED",
}
local DISPLAY_EVENTS = {
    "PLAYER_REGEN_DISABLED", "PLAYER_ALIVE", "PLAYER_DEAD", "PLAYER_UNGHOST",
    "PLAYER_MOUNT_DISPLAY_CHANGED", "PLAYER_CONTROL_LOST", "PLAYER_CONTROL_GAINED", "VEHICLE_UPDATE",
}
local COMPILE_EVENTS = {
    SPELLS_CHANGED = true, PLAYER_REGEN_ENABLED = true, PLAYER_SPECIALIZATION_CHANGED = true,
    PLAYER_EQUIPMENT_CHANGED = true, WEAPON_SLOT_CHANGED = true,
    PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true, PLAYER_LEVEL_UP = true,
}
-- Heard while suspended (combat): the compile inputs combat can change.
-- Their handler only notes in listen.owed what the combat end owes
-- (CompileAfterCombat): "compile", "bags" (a consumable pick may have
-- changed) or "roster" (the other classes may have changed). Every weapon
-- swap also sends PLAYER_EQUIPMENT_CHANGED, and the weapon slots' items are
-- the only equipment a compile reads. GROUP_ROSTER_UPDATE is registered only
-- while a group option wants it (RegisterEvents).
local OWED = {
    SPELLS_CHANGED = "compile", PLAYER_SPECIALIZATION_CHANGED = "compile", PLAYER_EQUIPMENT_CHANGED = "compile",
    PLAYER_ENTERING_WORLD = "compile", ZONE_CHANGED_NEW_AREA = "compile", PLAYER_LEVEL_UP = "compile",
    BAG_UPDATE_DELAYED = "bags", GROUP_ROSTER_UPDATE = "roster",
}
-- A bag update ends the bag reads a compile may keep (R.BagsChanged, Entries.lua).
-- It is heard in combat too, where it only takes note; a world entry covers bag
-- changes no event reported on the way in.
local BAG_EVENTS = { BAG_UPDATE_DELAYED = true, PLAYER_ENTERING_WORLD = true }
-- Subzone steps matter only to the map potion: listened to while it has maps,
-- and they compile only when the player crossed onto or off such a map.
local SUBZONE_EVENTS = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }
local SUBZONE_EVENT = { ZONE_CHANGED = true, ZONE_CHANGED_INDOORS = true }
local INSTANCE_EVENTS = { PLAYER_ENTERING_WORLD = true, ZONE_CHANGED_NEW_AREA = true, PLAYER_REGEN_ENABLED = true }
-- The environment is read again and the display only repainted (Preparation).
local ENVIRONMENT_EVENT = { CHALLENGE_MODE_START = true, CHALLENGE_MODE_RESET = true,
    CHALLENGE_MODE_COMPLETED = true, PLAYER_UPDATE_RESTING = true, PLAYER_MOUNT_DISPLAY_CHANGED = true,
    PLAYER_CONTROL_LOST = true, PLAYER_CONTROL_GAINED = true, VEHICLE_UPDATE = true }
local EVENT_MODES = {
    UNIT_AURA = "aura", MINIMAP_UPDATE_TRACKING = "tracking",
    UNIT_INVENTORY_CHANGED = "weapon", WEAPON_ENCHANT_CHANGED = "weapon",
    WEAPON_SLOT_CHANGED = "weapon", PLAYER_EQUIPMENT_CHANGED = "weapon",
    PLAYER_ENTERING_WORLD = "all", ZONE_CHANGED_NEW_AREA = "all", PLAYER_REGEN_ENABLED = "all",
    SPELLS_CHANGED = "all", PLAYER_SPECIALIZATION_CHANGED = "all",
}
local UNIT_FILTERED = { UNIT_AURA = true, UNIT_INVENTORY_CHANGED = true, PLAYER_SPECIALIZATION_CHANGED = true }
local WEAPON_EVENTS = { "WEAPON_ENCHANT_CHANGED", "WEAPON_SLOT_CHANGED" }
-- With options that read member auras (R.WantsMemberAuras) these follow the
-- player and the roster units only (R.GroupRoster builds the unit list);
-- without them UNIT_AURA follows the player alone.
local MEMBER_EVENTS = { "UNIT_AURA", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_PHASE" }
local MEMBER_EVENT = { UNIT_AURA = true, UNIT_CONNECTION = true, UNIT_FLAGS = true, UNIT_PHASE = true }
local ItemCount, Texture, AuraPresent, AuraChangeAffects = R.ItemCount, R.Texture, R.AuraPresent, R.AuraChangeAffects
local FoodDelta, FoodPresent, EnchantPresent = R.FoodDelta, R.FoodPresent, R.EnchantPresent
local ReadPoisonState, BuildPoisonWarnings = R.ReadPoisonState, R.BuildPoisonWarnings
local BuildEntries, SameEntries, StockChanged = R.BuildEntries, R.SameEntries, R.StockChanged

local ReadInstance = R.ReadEnvironment

-- The compile inputs that changed while suspended (OWED), made on first use.
local function Owed(self)
    local owed = self.listen.owed
    if not owed then
        owed = {}
        self.listen.owed = owed
    end
    return owed
end

-- Nothing is owed any more: a compile read every input again, or combat end
-- read what changed.
local function Settle(self)
    local owed = self.listen.owed
    if owed then owed.compile, owed.bags, owed.roster = nil, nil, nil end
end

local function Allowed(self)
    local dead = UnitIsDeadOrGhost("player")
    if not Public(dead) then return false end
    if dead == true then return false, true end
    local vehicle = UnitInVehicle("player")
    if not Public(vehicle) or vehicle == true then return false end
    if self.config.hideMounted then
        local mounted = IsMounted()
        if not Public(mounted) or mounted == true then return false end
    end
    local environment = self.environment
    if environment.hidden then return false end
    if self.config.instancesOnly and environment.instanceType ~= "party" and environment.instanceType ~= "raid" then
        return false
    end
    if self.config[environment.key] == false then return false end
    return true
end

-- The next advance warning (list.thresholdAt) is one context wait.
local function ThresholdReached(self)
    self.list.thresholdAt = nil
    if not NS.IsCombatLocked() then self:Update("visual") end
end

local function CancelThreshold(self)
    self.context:Cancel(ThresholdReached)
    self.list.thresholdAt = nil
end

local function ScheduleThreshold(self, due, now)
    local list = self.list
    if list.thresholdAt == due then return end
    if not due then
        CancelThreshold(self)
        return
    end
    self.context:After(math.max(0.05, due - now), ThresholdReached)
    list.thresholdAt = due
end

-- A poison reminder shows the spell its button casts right now.
local function Tooltip(button)
    local entry = button.entry
    if not entry then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if entry.kind == "spell" or entry.notice == "food" then
        GameTooltip:SetSpellByID(entry.actionID or entry.id)
    else
        GameTooltip:SetItemByID(entry.id)
    end
    if entry.restock then GameTooltip:AddLine(S.Text("None left in your bags: restock it."), 1, .65, .2, true) end
    if entry.ally then
        GameTooltip:AddLine(S.Text("Target an ally, then click to cast it."), 1, .65, .2, true)
    elseif entry.group then
        GameTooltip:AddLine(S.Text("Group members need your buff."), 1, .65, .2, true)
    end
    if entry.notice == true then GameTooltip:AddLine(S.Text("A class in your group can provide this buff."), 1, .65, .2, true) end
    if entry.notice == "food" and not entry.restock then
        GameTooltip:AddLine(S.Text("No food for this buff in your bags."), 1, .65, .2, true)
    end
    if entry.kind == "food" then GameTooltip:AddLine(S.Text("Shift-right-click: Choose your preferred food"), .7, .7, .7, true) end
    GameTooltip:AddLine(S.Text("Right-click: Hide until you reload the UI"), .7, .7, .7, true)
    GameTooltip:Show()
end

-- OnLeave hides the shared tooltip only while this frame still owns it.
local function HideTooltip(button)
    if GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

-- Blizzard's out-of-combat template owns the action even if the
-- visibility driver has not caught up to combat lockdown yet.
local function MakeButton(self, index)
    local button = CreateFrame("Button", nil, self.view.host, "InsecureActionButtonTemplate")
    -- The left click is the secure cast or use (type1 in BindButton); a right or
    -- middle click has no secure action and only dismisses the reminder.
    button:RegisterForClicks("LeftButtonDown", "LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    R.CreateIcon(button, self.view.borderInset)
    button:SetScript("OnEnter", Tooltip)
    button:SetScript("OnLeave", HideTooltip)
    button:SetScript("PreClick", function(_, mouseButton, down) R.PrepareGroupBuffClick(self, button, mouseButton, down) end)
    button:SetScript("PostClick", function(_, mouseButton)
        R.FinishGroupBuffClick(button, mouseButton)
        R.DismissClick(self, button, mouseButton)
    end)
    button:Hide()
    self.view.buttons[index] = button
    return button
end

local OnEvent

-- Listeners own their combat checks. Suspension keeps the resume event
-- and compile inputs. Unit events can be limited to a unit or roster list.
function R.Listen(self, event, callback, units)
    self.context:Event(event, callback, IN_COMBAT, units)
end

-- The roster event follows the group options, and a compile can change them
-- (an ally class reminder depends on the known spells).
local function SyncRosterEvent(self)
    if R.WantsGroup(self) then
        R.Listen(self, "GROUP_ROSTER_UPDATE", OnEvent)
    else
        self.context:RemoveEvent("GROUP_ROSTER_UPDATE")
    end
end

-- The resting event is followed only with "Hide while resting" on. A fight does
-- not release it: the rare event is ignored while suspended, and the combat end
-- reads the environment again.
local function SyncRestingEvent(self)
    if self.config.hideResting then
        R.Listen(self, "PLAYER_UPDATE_RESTING", OnEvent)
    else
        self.context:RemoveEvent("PLAYER_UPDATE_RESTING")
    end
end

-- Unit and weapon events are registered only while an entry needs them and
-- the player is out of combat. Options that read member auras register the
-- member events for the current unit list again whenever the roster
-- membership changed.
local function SyncUnitEvents(self)
    local context, listen, list, members = self.context, self.listen, self.list, self.group
    local active = not listen.suspended
    local group = active and not listen.dead and R.WantsMemberAuras(self) and members.unitList ~= nil
    local mode = group and "group" or active and (list.hasAura or list.hasFood) and "player" or false
    local wantWeapon = active and list.hasWeapon or false
    if mode ~= listen.aura or group and members.listChanged then
        if members.range then R.SyncRange(self, false) end
        listen.aura = mode
        members.listChanged = false
        for i = 1, #MEMBER_EVENTS do context:RemoveEvent(MEMBER_EVENTS[i]) end
        if group then
            for i = 1, #MEMBER_EVENTS do R.Listen(self, MEMBER_EVENTS[i], OnEvent, members.unitList) end
        elseif mode then
            R.Listen(self, "UNIT_AURA", OnEvent, "player")
        end
        if not group and listen.watchTaxi then R.Listen(self, "UNIT_FLAGS", listen.watchTaxi, "player") end
    end
    if wantWeapon ~= listen.weapon then
        listen.weapon = wantWeapon
        if wantWeapon then
            R.Listen(self, "UNIT_INVENTORY_CHANGED", OnEvent, "player")
            for i = 1, #WEAPON_EVENTS do R.Listen(self, WEAPON_EVENTS[i], OnEvent) end
        else
            context:RemoveEvent("UNIT_INVENTORY_CHANGED")
            for i = 1, #WEAPON_EVENTS do context:RemoveEvent(WEAPON_EVENTS[i]) end
        end
    end
end

local function NewPoisonState(entry)
    return {
        aliases = entry.aliases, candidates = entry.candidates,
        active = {}, instanceIDs = {}, warnings = {}, required = 0,
    }
end

-- Derives masks, poison groups and which event groups the new entry list needs.
local function IndexEntries(self, entries)
    local list = self.list
    local hasAura, hasWeapon, hasFood = false, false, false
    local poisonStates = {}
    list.poisonStates = poisonStates
    for index, entry in ipairs(entries) do
        entry.bit = 2 ^ (index - 1)
        if entry.slot then
            hasWeapon = true
        elseif entry.kind == "food" then
            hasFood = true
        elseif entry.tracking ~= "treasure" then
            hasAura = true
            if entry.poison then
                local state = poisonStates[entry.poison]
                if not state then
                    state = NewPoisonState(entry)
                    poisonStates[entry.poison] = state
                end
                state.required = state.required + 1
            end
        end
    end
    list.hasAura, list.hasFood, list.hasWeapon = hasAura, hasFood, hasWeapon
    SyncUnitEvents(self)
end

-- A notice has no click action; the food notice shows the Well Fed spell.
local function BindButton(button, entry)
    local action = (entry.kind == "spell" or entry.notice == "food") and "spell" or "item"
    local click = not entry.restock and not entry.notice
    button:SetAttribute("type1", click and not entry.castBuff and action or nil)
    button:SetAttribute("spell1", click and action == "spell" and (entry.spellName or entry.id) or nil)
    button:SetAttribute("item1", click and action == "item" and ("item:" .. entry.id) or nil)
    button:SetAttribute("target-slot", entry.slot)
    -- An ally reminder uses the target. Forever raid buffs can retarget
    -- to a missing member after the group pass and Sacrifice uses the pet.
    button:SetAttribute("unit", entry.unit or (entry.ally and "target" or "player"))
    R.PaintEntry(button, entry)
    entry.actionID = entry.id
end

-- What one compile changed: the reminder list (entries), the host anchor,
-- the geometry (size, spacing, columns), the border color and the count
-- text. Reused, so an unchanged compile allocates nothing.
local changed = { entries = false, anchor = false, geometry = false, color = false, text = false, skin = false }

-- Compares the layout settings with the ones applied last.
local function ReadLayoutChanges(layout, c)
    changed.anchor = not layout or layout.point ~= c.point or layout.x ~= c.x or layout.y ~= c.y
        or layout.anchorTarget ~= c.anchorTarget or layout.relativePoint ~= c.relativePoint
    changed.geometry = not layout or layout.size ~= c.size or layout.spacing ~= c.spacing
        or layout.columns ~= c.columns
    changed.color = not layout or layout.borderColor ~= c.borderColor
    changed.text = not layout or layout.countFont ~= c.countFont or layout.countSize ~= c.countSize
        or layout.countPosition ~= c.countPosition or layout.countX ~= c.countX or layout.countY ~= c.countY
    local shape, look = R.IconLook(c)
    changed.skin = not layout or layout.look ~= look or layout.shape ~= shape
    changed.look, changed.shape = look, shape
    return changed.anchor or changed.geometry or changed.color or changed.text or changed.skin
end

local function RememberLayout(layout, c)
    layout.point, layout.x, layout.y = c.point, c.x, c.y
    layout.anchorTarget, layout.relativePoint = c.anchorTarget, c.relativePoint
    layout.size, layout.spacing, layout.columns = c.size, c.spacing, c.columns
    layout.borderColor = c.borderColor
    layout.look, layout.shape = changed.look, changed.shape
    layout.countFont, layout.countSize, layout.countPosition = c.countFont, c.countSize, c.countPosition
    layout.countX, layout.countY = c.countX, c.countY
    return layout
end

local function LayoutButtons(self, entries)
    local c, view = self.config, self.view
    local size = c.size
    local newEntries, geometry = changed.entries, changed.geometry
    if newEntries or geometry then
        if self.raid.rows then view.host:SetSize(R.OverviewGeometry(self, #entries))
        else
            view.host:SetSize(R.IconGeometry(c, #entries))
        end
    end
    if not (newEntries or geometry or changed.color or changed.text or changed.skin) then return end
    local r, g, b = S.RGB(c.borderColor)
    local buttons = view.buttons
    for index = 1, math.max(#entries, #buttons) do
        local button = buttons[index] or MakeButton(self, index)
        local entry = entries[index]
        if newEntries then
            button.entry = entry
            button:Hide()
        end
        if entry then
            if newEntries then BindButton(button, entry) end
            if newEntries or changed.text then R.StyleCount(button, c) end
            if newEntries or changed.color then
                if button.reminderBorderArt then button.border:SetVertexColor(r, g, b)
                else
                    button.border:SetColorTexture(r, g, b, 1)
                end
                button.alertColor = nil
            end
            if newEntries or geometry then button:SetSize(size, size) end
            if newEntries or geometry or changed.skin then R.StyleIcon(button, c, changed.look, changed.shape) end
        end
    end
end

function M:Compile()
    -- A compile refused in combat (a settings change) runs at combat end.
    if NS.IsCombatLocked() then
        Owed(self).compile = true
        return
    end
    Settle(self)
    local c = self.config
    local entries = BuildEntries(self)
    local overviewChanged
    if c.raidBuffOverview or self.raid.rows then
        overviewChanged = R.BuildRaidOverview(self, S.editMode == true)
        R.BindRaidOverview(self)
    end
    R.ReadPet(self)
    R.ReadHealthstone(self)
    SyncRosterEvent(self)
    SyncUnitEvents(self)
    local list, view = self.list, self.view
    changed.entries = not SameEntries(list.entries, entries)
    if changed.entries then
        list.entries, view.mask = entries, nil
        list.needsFullRefresh, list.countsDirty = true, true
        R.RestoreDismissed(self, entries)
    else
        entries = list.entries
    end
    local layoutChanged = ReadLayoutChanges(view.layout, c)
    if overviewChanged then changed.geometry, layoutChanged = true, true end
    if not changed.entries and not layoutChanged then return false end
    if layoutChanged then
        view.layout = RememberLayout(view.layout or {}, c)
        if changed.geometry then view.mask = nil end
    end
    if changed.entries then IndexEntries(self, entries) end
    if changed.anchor then R.PlaceAnchor(self) end
    LayoutButtons(self, entries)
    if self.raid.rows then R.LayoutRaidOverview(self) end
    return changed.entries
end

local function RefreshPoisonEntry(self, index, entry)
    local state = self.list.poisonStates[entry.poison]
    local spellID = state.warnings[entry.poisonRank]
    entry.present, entry.expiresAt = spellID == nil, nil
    if state.unknown then entry.present = nil end
    local actionID = spellID or entry.id
    if entry.actionID ~= actionID then
        entry.actionID = actionID
        local button = self.view.buttons[index]
        button:SetAttribute("spell1", actionID)
        button.icon:SetTexture(Texture("spell", actionID))
    end
end

local function RefreshAuraEntry(self, index, entry, fullRefresh, updateInfo, foodDirty)
    if entry.kind == "food" then
        if fullRefresh or foodDirty then
            entry.present, entry.expiresAt, entry.totalDuration = FoodPresent(self)
        end
    elseif fullRefresh or AuraChangeAffects(entry, updateInfo) then
        local activeAura
        entry.present, entry.auraInstanceID, entry.expiresAt,
            entry.instanceIDs, entry.totalDuration, activeAura = AuraPresent(entry)
        if entry.missingOnly then entry.expiresAt = nil end
        if entry.remember then
            if activeAura and R.RememberClassAura(entry, activeAura) then BindButton(self.view.buttons[index], entry) end
        end
    end
end

-- Returns the reminder bit mask and the next advance-warning deadline.
local function Evaluate(self, mode, updateInfo, foodDirty, now, threshold)
    local list = self.list
    local mask, nextDue = 0, nil
    local fullRefresh = list.needsFullRefresh or mode == "all"
    local auraDirty = fullRefresh or mode == "aura"
    if fullRefresh then R.RefreshGroup(self) end
    local weaponDirty = fullRefresh or mode == "weapon"
    for _, state in pairs(list.poisonStates) do
        if auraDirty and (fullRefresh or AuraChangeAffects(state, updateInfo)) then ReadPoisonState(state) end
        local due = BuildPoisonWarnings(state, now, threshold)
        if due and (not nextDue or due < nextDue) then nextDue = due end
    end
    local config, environment = self.config, self.environment
    local personal = config.personalBuffWarningSeconds
    if personal and environment.preKey then personal = nil end
    local suffix = "_" .. environment.key
    for index, entry in ipairs(list.entries) do
        if entry.group then
            local before = entry.missingCount
            local target
            entry.present, target = R.GroupPresent(self, entry)
            if entry.groupTarget then R.BindGroupTarget(self.view.buttons[index], entry, target) end
            if before ~= entry.missingCount then
                self.view.buttons[index].count:SetText(entry.missingCount > 0 and tostring(entry.missingCount) or "")
            end
            if auraDirty then R.OwnGroupBuffTiming(self, entry, fullRefresh, updateInfo) end
        elseif entry.poison then
            RefreshPoisonEntry(self, index, entry)
        elseif entry.slot then
            if weaponDirty then entry.present, entry.expiresAt = EnchantPresent(entry.slot, entry.enchantLayer) end
        elseif (auraDirty and (fullRefresh or entry.tracking ~= "treasure")) or (mode == "tracking" and entry.tracking) then
            RefreshAuraEntry(self, index, entry, fullRefresh, updateInfo, foodDirty)
        end
        -- A category follows its own content choices within the module-wide
        -- visibility filter.
        local category = entry.category
        if config[category .. suffix] ~= false then
            if entry.restock or entry.present == false then
                mask = mask + entry.bit
            elseif entry.present == true and now and entry.expiresAt then
                local custom = personal and personal > 0 and category == "class" and not entry.notice
                local minimum = custom and personal or (config.remindBeforeMinutes or R.Default("remindBeforeMinutes")) * 60
                local warning = custom and personal or threshold
                if warning > 0 and (not entry.totalDuration or entry.totalDuration > minimum) then
                    local due = entry.expiresAt - warning
                    if due <= now then
                        mask = mask + entry.bit
                    elseif not nextDue or due < nextDue then
                        nextDue = due
                    end
                end
            end
        end
    end
    list.needsFullRefresh = false
    return mask, nextDue
end

local function ShowMask(self, mask)
    local view, entries = self.view, self.list.entries
    local shown = 0
    for index, button in ipairs(view.buttons) do
        local entry = entries[index]
        local bit = entry and entry.bit or 2 ^ (index - 1)
        -- A dismissed reminder keeps its bit and stays hidden (R.DismissClick).
        local visible = mask % (bit * 2) >= bit and not (entry and entry.dismissed)
        R.AlertTransition(self, button, entry, visible)
        if visible then
            R.PositionIcon(button, view.host, shown, self.config, self.raid.offset)
            button:Show()
            shown = shown + 1
        else
            button:Hide()
        end
    end
    if view.previewing then view.newAlert = nil else R.PlayReminderAlert(self) end
end

local function UpdateCounts(self, force)
    local list, buttons = self.list, self.view.buttons
    for index, entry in ipairs(list.entries) do
        if entry.group then
            buttons[index].count:SetText(entry.missingCount and entry.missingCount > 0 and tostring(entry.missingCount) or "")
        elseif entry.kind ~= "spell" and not entry.notice then
            local count = ItemCount(entry.id)
            if force or count ~= entry.count then
                entry.count = count
                buttons[index].count:SetText(count and tostring(count) or "")
            end
        end
    end
    list.countsDirty = false
end

-- Preview configured entries even when all buffs are currently present.
-- Only display state changes; live presence/count caches remain untouched.
local function Preview(self)
    local list, view = self.list, self.view
    CancelThreshold(self)
    R.HideSpecialText(self)
    local mask = 0
    for _, entry in ipairs(list.entries) do mask = mask + entry.bit end
    if view.mask ~= mask or not view.previewing then
        view.previewing, view.mask = true, mask
        ShowMask(self, mask)
        for i, entry in ipairs(list.entries) do
            view.buttons[i].count:SetText(R.PreviewCount(entry))
        end
    end
    list.needsFullRefresh, list.countsDirty = true, true
    view.preview:SetShown(mask == 0)
    view.previewShown = mask == 0
    view.afterUpdate(self)
end

function M:Update(mode, updateCounts, updateInfo, foodDirty)
    if NS.IsCombatLocked() then return end
    if S.editMode then
        if self.group.range then
            R.SyncRange(self, false)
            self.list.needsFullRefresh = true
        end
        Preview(self)
        return
    end
    local list, view, listen = self.list, self.view, self.listen
    local wasPreview = view.previewing
    if wasPreview then view.mask = nil end
    -- The catalog keeps the advance warning between 0 and 60 minutes.
    local now, threshold = GetTime(), R.Threshold(self)
    local mask, nextDue, allowed, dead = 0, nil, Allowed(self)
    view.allowed = allowed
    if listen.dead ~= dead then
        listen.dead = dead
        SyncUnitEvents(self)
    end
    if allowed then
        mask, nextDue = Evaluate(self, mode, updateInfo, foodDirty, now, threshold)
    else
        if self.group.range then R.SyncRange(self, false) end
        list.needsFullRefresh = true
    end
    R.SpecialText(self, allowed and self.config["class_" .. self.environment.key] ~= false)
    ScheduleThreshold(self, nextDue, now)
    if view.mask ~= mask then
        view.mask = mask
        ShowMask(self, mask)
    end
    if list.countsDirty or updateCounts then UpdateCounts(self, wasPreview) end
    view.previewing = nil
    local previewShown = S.editMode == true and mask == 0
    if view.previewShown ~= previewShown then
        view.preview:SetShown(previewShown)
        view.previewShown = previewShown
    end
    view.afterUpdate(self)
end

local function SyncSubzoneEvents(self)
    local c = self.config
    local wanted = not self.listen.suspended and c.mapPotion and c.mapPotionMaps:find("%d") ~= nil
    for i = 1, #SUBZONE_EVENTS do
        if wanted then
            R.Listen(self, SUBZONE_EVENTS[i], OnEvent)
        else
            self.context:RemoveEvent(SUBZONE_EVENTS[i])
        end
    end
end

local function RegisterEvents(self)
    local suspended = self.listen.suspended
    if not suspended then
        for i = 1, #DISPLAY_EVENTS do R.Listen(self, DISPLAY_EVENTS[i], OnEvent) end
    end
    if NS.Client.isForever then R.SyncForeverItemEvents(self, OnEvent) end
    SyncRosterEvent(self)
    if suspended then return end
    SyncSubzoneEvents(self)
    R.SyncPreparationEvents(self, OnEvent)
    R.SyncSpecialEvents(self, OnEvent)
end

-- Entering combat: every handler would return early, so stop listening;
-- the compile inputs (OWED) only take note.
local function Suspend(self)
    self.listen.suspended = true
    R.WatchTaxi(self, nil)
    R.StopCursor(self)
    CancelThreshold(self)
    R.StopReminderAlerts(self)
    self.view.mask = nil
    for i = 1, #DISPLAY_EVENTS do self.context:RemoveEvent(DISPLAY_EVENTS[i]) end
    if NS.Client.isForever then self.context:RemoveEvent("ITEM_DATA_LOAD_RESULT") end
    SyncSubzoneEvents(self)
    SyncUnitEvents(self)
    R.SyncPreparationEvents(self, OnEvent)
    R.HideReadyCheck(self)
    R.SyncSpecialEvents(self, OnEvent)
    -- A roster pass still waiting would have compiled.
    if self.group.rosterDirty then Owed(self).roster = true end
    R.CancelGroupWork(self)
end

-- Leaving combat: bag events only took note, so the item counts are read
-- once more (consumables used in combat).
local function Resume(self)
    self.listen.suspended, self.listen.dead = false, nil
    self.list.countsDirty = true
    RegisterEvents(self)
    SyncUnitEvents(self)
    if self.view.buffKeyEnabled and not self.view.selfBuffButton then R.EnsureBuffKey(self) end
end

-- Only recompile at combat end when an input changed or item data was pending.
local function CompileAfterCombat(self)
    local owed, stock = Owed(self), self.stock
    if owed.compile or stock.pending or R.OnPotionMap(self) ~= stock.onPotionMap
        or owed.roster and R.RosterChanged(self) or owed.bags and StockChanged(self)
        or stock.sacrifice ~= nil and R.SacrificeChanged(self) then
        self:Compile()
        return
    end
    Settle(self)
    R.ReadPet(self)
    R.ReadHealthstone(self)
    SyncUnitEvents(self)
end

OnEvent = function(self, event, unit, updateInfo)
    if not self.active then return end
    local listen = self.listen
    if listen.watchTaxi and event == "UNIT_FLAGS" and Public(unit) and unit == "player" then ReadInstance(self, event) end
    if MEMBER_EVENT[event] and listen.aura == "group" then
        if self.config.raidBuffOverview then R.MarkRaidOverview(self, unit, event, updateInfo) end
        -- Member work waits for one coalesced pass. The player's own aura
        -- delta refreshes the player's group state at once and goes on to
        -- the personal update below, so no second pass follows.
        if event == "UNIT_AURA" and unit == "player" then
            if not listen.suspended then R.RefreshGroup(self, "player") end
        else
            if not listen.suspended then R.QueueMemberWork(self, unit, event ~= "UNIT_AURA") end
            return
        end
    end
    if UNIT_FILTERED[event] and unit ~= "player" then return end
    if BAG_EVENTS[event] then R.BagsChanged() end
    if event == "PLAYER_REGEN_DISABLED" then
        Suspend(self)
        return
    end
    local resumed = event == "PLAYER_REGEN_ENABLED" and listen.suspended
    if resumed then
        Resume(self)
    elseif listen.suspended then
        if OWED[event] then Owed(self)[OWED[event]] = true end
        return
    end
    if NS.IsCombatLocked() then return end
    if event == "ITEM_DATA_LOAD_RESULT" then return R.FoodItemLoaded(self, unit, updateInfo) end
    if event == "PET_BAR_UPDATE" or event == "PET_UI_UPDATE" or event == "UNIT_PET" then
        if event ~= "UNIT_PET" or unit == "player" then return R.PetChanged(self) end
        return
    end
    if event == "GROUP_ROSTER_UPDATE" then
        R.QueueRosterWork(self)
        return
    end
    if SUBZONE_EVENT[event] then
        if R.OnPotionMap(self) ~= self.stock.onPotionMap then
            self:Compile()
            self:Update("visual")
        end
        return
    end
    if event == "READY_CHECK" then
        R.ReadyCheckActions(self, Allowed(self))
        return
    end
    if ENVIRONMENT_EVENT[event] then
        ReadInstance(self, event, OnEvent)
        self:Update("visual")
        return
    end
    local foodDirty = event == "UNIT_AURA" and FoodDelta(self, updateInfo)
    if INSTANCE_EVENTS[event] then
        ReadInstance(self, event)
        -- Recheck known food auras after the listener was off in combat.
        self.food.known = nil
    end
    local bagUpdate = event == "BAG_UPDATE_DELAYED"
    if bagUpdate then R.ReadHealthstone(self) end
    if resumed then
        CompileAfterCombat(self)
    elseif COMPILE_EVENTS[event] or (bagUpdate and StockChanged(self)) then
        self:Compile()
        if event == "SPELLS_CHANGED" and NS.Client.isForever then R.SyncSpecialEvents(self, OnEvent) end
    end
    self:Update(EVENT_MODES[event] or "visual", bagUpdate, updateInfo, foodDirty)
end

function M:Enable()
    local view = self.view
    if not view.host then
        local host = CreateFrame("Frame", nil, UIParent, "SecureFrameTemplate")
        host:SetScript("OnHide", function() R.StopCursor(self) end)
        view.host, view.buttons, self.food.ids = host, {}, {}
        view.preview = S.CreateFontString(host, nil, "OVERLAY", "GameFontHighlightSmall")
        view.preview:SetPoint("CENTER", host, "CENTER")
        view.preview:SetText(S.Text("Buff Reminders"))
    end
    R.WatchBorderScale(self, true)
    view.host:Show()
    self.food.known = nil
    self.listen.suspended, self.listen.dead = false, nil
    RegisterStateDriver(view.host, "visibility", "[combat] hide; show")
    for i = 1, #RETAINED_EVENTS do R.Listen(self, RETAINED_EVENTS[i], OnEvent) end
    self:Refresh()
end

function M:Refresh()
    R.RefreshBorderScale(self)
    R.WatchAnchor(self, true)
    NS.HostBridge.WatchIconSkins("buffReminders", self.config.iconSkin ~= "CUSTOM")
    ReadInstance(self)
    R.PrepareReadyCheck(self)
    R.SyncPreparationEvents(self, OnEvent)
    SyncRestingEvent(self)
    RegisterEvents(self)
    if not self.readyCheck.enabled then R.HideReadyCheck(self) end
    R.RefreshSpecialControls(self)
    self:Compile()
    self.view.mask = nil
    self:Update("visual")
end

function M:Disable()
    R.WatchBorderScale(self, false)
    R.WatchAnchor(self, false)
    NS.HostBridge.WatchIconSkins("buffReminders", false)
    R.StopCursor(self)
    CancelThreshold(self)
    R.StopReminderAlerts(self)
    local listen, view = self.listen, self.view
    listen.suspended = true
    R.WatchTaxi(self, nil)
    SyncUnitEvents(self)
    R.SyncPreparationEvents(self, OnEvent)
    R.HideReadyCheck(self)
    R.SyncSpecialEvents(self, OnEvent)
    R.ReleaseSpecialControls(self)
    R.CancelGroupWork(self)
    self.context:RemoveEvent("GROUP_ROSTER_UPDATE")
    for i = 1, #RETAINED_EVENTS do self.context:RemoveEvent(RETAINED_EVENTS[i]) end
    for i = 1, #DISPLAY_EVENTS do self.context:RemoveEvent(DISPLAY_EVENTS[i]) end
    self.context:RemoveEvent("PLAYER_LEVEL_UP")
    self.context:RemoveEvent("ITEM_DATA_LOAD_RESULT")
    self.context:RemoveEvent("PLAYER_UPDATE_RESTING")
    SyncSubzoneEvents(self)
    listen.suspended, listen.dead = false, nil
    UnregisterStateDriver(view.host, "visibility")
    view.host:Hide()
    self.list.entries, view.mask = nil, nil
    self.food.known = nil
    view.previewShown, view.previewing, view.dismissed = nil, nil, nil
end

function M:RegisterMovers()
    S.RegisterOwnedMover("buffReminders", "buffs", {
        label = "Buff Reminders", order = 620, getFrame = function() return self.view.host end,
        xKey = "x", yKey = "y", pointKey = "point", screenPosition = false,
        point = function() return R.ScreenPoint(self.config) end,
        place = function(x, y) return R.PlaceAnchor(self, x, y) end,
        historyKeys = { "size", "spacing", "columns", "anchorTarget", "relativePoint" },
        resetKeys = { "anchorTarget", "relativePoint" },
        extraControls = R.AnchorControls(),
    })
end

S.Install("buffReminders", M)
