local _, P = ...
local NS, S = P.NS, P.Suite
local R = P.BuffReminders
local Public = S.Public
local function NextSelfBuff(self)
    for _, entry in ipairs(self.list.entries or {}) do
        if entry.kind == "spell" and not entry.dismissed and not entry.ally
            and not entry.slot and not entry.notice and not entry.unit then
            -- A poison slot keeps its first candidate as id and casts the missing one.
            if not entry.group and entry.present == false then return entry.spellName or entry.actionID or entry.id end
            if entry.group and self.config.classBuff
                and R.GroupBuffOn("player", entry.aliases, entry.ranked, true) == false then
                return entry.spellName or entry.id
            end
        end
    end
end

-- "*type1" is the left click with any modifier held: the key may be a chord such as SHIFT-F.
local function ArmBuffClick(button, spell, unit)
    button:SetAttribute("*spell1", spell)
    button:SetAttribute("unit", unit)
    button:SetAttribute("*type1", "spell")
end

local function DisarmBuffClick(button, mouseButton)
    if mouseButton == "LeftButton" and button:GetAttribute("*type1") and not NS.InCombat() then
        button:SetAttribute("*type1", nil)
    end
end

local function GroupCastAllowed(self)
    local instance = self.environment.instanceType
    if not self.config.castGroupBuffs or not instance or R.PvPHidden(self) then return false end
    local dead, vehicle = UnitIsDeadOrGhost("player"), UnitInVehicle("player")
    return Public(dead) and dead == false and Public(vehicle) and vehicle == false
end

function R.PrepareGroupBuffClick(self, button, mouseButton, down)
    local entry = button.entry
    if mouseButton ~= "LeftButton" or not entry or not entry.castBuff or NS.InCombat() then return end
    if (down == true) ~= SecureActionButton_ShouldUseOnKeyDown(button) then return end
    DisarmBuffClick(button, mouseButton)
    if not self.active or S.editMode or not self.view.allowed or not GroupCastAllowed(self) then return end
    local unit = R.MissingGroupCastUnit(entry.castBuff, entry.id, self.config.classBuff)
    -- An advance warning for our own active buff remains a self cast.
    if not unit and self.config.classBuff and entry.present == true and entry.expiresAt
        and R.GroupBuffOn("player", entry.aliases, entry.ranked, true) == true then
        unit = "player"
    end
    if unit then ArmBuffClick(button, entry.spellName or entry.id, unit) end
end

function R.FinishGroupBuffClick(button, mouseButton)
    if button.entry and button.entry.castBuff then DisarmBuffClick(button, mouseButton) end
end

local function FindGroupCast(buff)
    if not buff then return end
    local cast = R.RaidBuffCast(buff)
    if not cast then return end
    local unit = R.MissingGroupCastUnit(buff, cast, false)
    if unit then
        local name = NS.Client.isForever and R.RankName(cast)
        return name or cast, unit
    end
end

local function NextGroupBuff(self)
    local class = R.PlayerClass()
    if not class then return end
    local spell, unit = FindGroupCast(R.ClassBuff(class))
    if spell then return spell, unit end
    for _, extra in ipairs(R.ExtraClassBuffs(class, self.config)) do
        spell, unit = FindGroupCast(extra)
        if spell then return spell, unit end
    end
end

local function PrepareBuffKey(self, button, mouseButton, down)
    if mouseButton ~= "LeftButton" or down or NS.InCombat() then return end
    DisarmBuffClick(button, mouseButton)
    if not self.active or not self.view.buffKeyEnabled or S.editMode then return end
    if SecureCmdOptionParse("[petbattle][vehicleui] blocked") then return end
    local spell, unit
    if GroupCastAllowed(self) then spell, unit = NextGroupBuff(self) end
    if not spell and self.config.selfBuffKey and self.view.allowed then spell, unit = NextSelfBuff(self), "player" end
    if spell then ArmBuffClick(button, spell, unit) end
end

function R.EnsureBuffKey(self)
    local view = self.view
    if not view.buffKeyEnabled or view.selfBuffButton or NS.InCombat() then return end
    -- Blizzard's template performs the bound action only outside lockdown.
    -- Nothing needs to watch combat or refresh a target between key presses.
    local button = S.CreateFrame("Button", "MSUFSuiteSelfBuff", UIParent, "InsecureActionButtonTemplate")
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetScript("PreClick", function(_, mouseButton, down) PrepareBuffKey(self, button, mouseButton, down) end)
    button:SetScript("PostClick", DisarmBuffClick)
    view.selfBuffButton = button
end

function R.RefreshSpecialControls(self)
    R.StyleNotices(self)
    self.view.afterUpdate = R.SyncCursor
    self.view.buffKeyEnabled = self.config.selfBuffKey or self.config.castGroupBuffs
    R.EnsureBuffKey(self)
end

function R.ReleaseSpecialControls(self)
    R.HideSpecialText(self)
    R.CloseReadyRaidBuffNames(self)
    self.view.buffKeyEnabled = false
end

local PET_BAR_EVENTS = { "PET_BAR_UPDATE", "PET_UI_UPDATE" }
-- A demon's other looks report their own creature family. The family a look
-- has is learned when a new pet appears within SUMMON_SECONDS after the
-- player started a summon spell of a known demon, and it is kept in the
-- account-wide MSUFSuiteDemonLooks (family -> demon key): the game's
-- families are the same for every character.
local SUMMON_SECONDS = 10
local summons, summonsFrom = {}, nil

-- summon spell -> demon, built once from the catalog's demon list.
local function Summons()
    local demons = NS.BuffReminderDemons
    if summonsFrom ~= demons then
        R.Clear(summons)
        for _, demon in ipairs(demons) do
            for _, spell in ipairs(demon.spells) do summons[spell] = demon end
        end
        summonsFrom = demons
    end
    return summons
end

local function Looks()
    local looks = _G.MSUFSuiteDemonLooks
    if type(looks) ~= "table" then
        looks = {}
        _G.MSUFSuiteDemonLooks = looks
    end
    return looks
end

local function PetGUID()
    local guid = UnitGUID("pet")
    return Public(guid) and guid or nil
end

-- callback(module, event, unit, target, castGUID, spellID): the player
-- started a cast; a summon of a known demon is remembered for its pet.
local function SummonSent(self, _, _, _, _, spellID)
    if not Public(spellID) then return end
    local demon = Summons()[spellID]
    if not demon then return end
    local notices = self.notices
    notices.summonDemon, notices.summonAt, notices.summonPet = demon, GetTime(), PetGUID()
end

local function LivingPet()
    local exists = UnitExists("pet")
    if not Public(exists) or exists ~= true then return false end
    local dead = UnitIsDeadOrGhost("pet")
    return Public(dead) and dead == false
end

-- Forever's PetHappinessIndicatorMixin treats 1/2 as Mad/Neutral and 3
-- as Happy. Its HasPetUI check excludes anything but the Hunter's real pet.
local function PetIsUnhappy()
    local _, hunterPet = HasPetUI()
    if not Public(hunterPet) or hunterPet ~= true then return end
    if not C_PetInfo.GetPetHappiness then return end -- Forever only; older Retail clients lack this method.
    local happiness = C_PetInfo.GetPetHappiness()
    if Public(happiness) and (happiness == 1 or happiness == 2) then return true end
end

local function PetHappinessChanged(self, _, unit)
    if not self.active or not self.listen.petHappiness or NS.IsCombatLocked()
        or not Public(unit) or (unit ~= "pet" and unit ~= "player") then return end
    local alive = LivingPet()
    self.listen.petAlive = alive
    local unhappy = alive and PetIsUnhappy() or nil
    if unhappy == self.notices.petUnhappy then return end
    self.notices.petUnhappy = unhappy
    self:Update("visual")
end

-- A death need not change happiness or the pet token. UNIT_HEALTH belongs
-- only to this feature, and an ordinary health change never reads happiness.
local function PetHealthChanged(self, _, unit)
    if not self.active or not self.listen.petHappiness or NS.IsCombatLocked()
        or not Public(unit) or unit ~= "pet" then return end
    local dead = UnitIsDeadOrGhost(unit) -- UnitHealth is always secret
    if not Public(dead) or type(dead) ~= "boolean" then return end
    local alive = not dead
    if alive == self.listen.petAlive then return end
    if alive then return PetHappinessChanged(self, nil, unit) end
    self.listen.petAlive = false
    if not self.notices.petUnhappy then return end
    self.notices.petUnhappy = nil
    self:Update("visual")
end

local RECUPERATE = 1231411

-- The curve goes directly into a native alpha setter. Never inspect a health value.
local function UpdateHealth(self)
    local state = self.notices.recuperate
    if not self.active or self.listen.suspended or not state or not state.visible or NS.IsCombatLocked() then return end
    state.label:SetAlpha(UnitHealthPercent("player", false, state.curve))
end

local function UpdateRecovery(self)
    local state = self.notices.recuperate
    if not state or not self.active or self.listen.suspended or NS.IsCombatLocked() then return end
    local ready, due = false, nil
    if state.allowed and state.known then
        local cooldown = C_Spell.GetSpellCooldown(RECUPERATE)
        local length = S.PublicField(cooldown, "duration")
        if S.Finite(length) then
            if length == 0 then
                local usable = C_Spell.IsSpellUsable(RECUPERATE)
                ready = Public(usable) and usable == true
            elseif length > 0 then
                local start = S.PublicField(cooldown, "startTime")
                if S.Finite(start) and start + length > GetTime() then due = start + length end
            end
        end
    end
    -- A cooldown (including the GCD) can end without another spell event.
    if due ~= state.due then
        if state.due then self.context:Cancel(UpdateRecovery) end
        state.due = due
        if due then self.context:After(math.max(.05, due - GetTime() + .05), UpdateRecovery) end
    end
    if ready == state.visible then return end
    state.visible = ready
    if ready then UpdateHealth(self) end
    state.label:SetShown(ready)
end

local function StopRecovery(self)
    local state = self.notices.recuperate
    if not state or not state.listening then return end
    if state.due then
        self.context:Cancel(UpdateRecovery)
        state.due = nil
    end
    state.allowed, state.visible, state.listening = false, false, false
    state.label:Hide()
    self.context:RemoveEvent("SPELL_UPDATE_USABLE")
    self.context:RemoveEvent("SPELL_UPDATE_COOLDOWN")
    self.context:RemoveEvent("UNIT_MAXHEALTH")
end

local function WatchRecovery(self)
    local state = self.notices.recuperate
    if not state then
        local label = S.CreateFontString(self.view.host, nil, "OVERLAY", "GameFontNormal")
        label:Hide()
        state = { label = label }
        self.notices.recuperate = state
    end
    local limit = self.config.recuperatePercent or 70
    if state.limit ~= limit then
        local curve = C_CurveUtil.CreateCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0, 1)
        curve:AddPoint(limit / 100, 0)
        state.limit, state.curve = limit, curve
    end
    state.label:SetText(S.PublicText(C_Spell.GetSpellName(RECUPERATE)) or S.Text("Recuperate"))
    S.BuffRemindersStyleNote(state.label, GameFontNormal, self.config, "notice")
    state.listening, state.known, state.visible, state.anchor = true, R.Known(RECUPERATE), nil, nil
    R.Listen(self, "UNIT_HEALTH", UpdateHealth, "player")
    R.Listen(self, "UNIT_MAXHEALTH", UpdateHealth, "player")
    R.Listen(self, "SPELL_UPDATE_USABLE", UpdateRecovery)
    R.Listen(self, "SPELL_UPDATE_COOLDOWN", UpdateRecovery)
end

local function Recovery(self, state, allowed)
    if not state.listening then return end
    local anchor = self.notices.mask ~= 0 and self.notices.label or self.view.host
    if state.anchor ~= anchor then
        state.anchor = anchor
        R.PlaceNote(state.label, anchor, self.config, true, 6)
    end
    if state.allowed ~= allowed or state.visible == nil then
        state.allowed = allowed
        UpdateRecovery(self)
    end
end

function R.SyncSpecialEvents(self, callback)
    local c = self.config
    local suspended = self.listen.suspended
    local wanted = not suspended and (c.petPassiveWarning or c.demonChoiceWarning or R.WantsSacrifice(self))
    if NS.Client.isForever then
        if not suspended and R.WantsForeverTracking(self) then
            R.Listen(self, "MINIMAP_UPDATE_TRACKING", callback)
        else
            self.context:RemoveEvent("MINIMAP_UPDATE_TRACKING")
        end
    end
    local happiness = not suspended and NS.Client.isForever and c.foreverPetHappiness == true
        and R.PlayerClass() == "HUNTER"
    self.listen.petHappiness = happiness or nil
    if happiness then
        R.Listen(self, "UNIT_HAPPINESS", PetHappinessChanged)
        R.Listen(self, "UNIT_HEALTH", PetHealthChanged, "pet")
    else
        self.notices.petUnhappy, self.listen.petAlive = nil, nil
        if NS.Client.isForever then
            self.context:RemoveEvent("UNIT_HAPPINESS")
            self.context:RemoveEvent("UNIT_HEALTH")
        elseif not suspended and c.recuperate then
            WatchRecovery(self)
        elseif self.notices.recuperate and self.notices.recuperate.listening then
            StopRecovery(self)
            self.context:RemoveEvent("UNIT_HEALTH")
        end
    end
    if wanted or happiness then
        R.Listen(self, "UNIT_PET", callback, "player")
    else
        self.context:RemoveEvent("UNIT_PET")
    end
    for _, event in ipairs(PET_BAR_EVENTS) do
        if wanted then
            R.Listen(self, event, callback)
        else
            self.context:RemoveEvent(event)
        end
    end
    if not suspended and c.demonChoiceWarning then
        R.Listen(self, "UNIT_SPELLCAST_SENT", SummonSent, "player")
    else
        self.context:RemoveEvent("UNIT_SPELLCAST_SENT")
    end
end

-- The demon a family belongs to: a base family, a look learned from the
-- summon the player just made, or a look learned before.
local function DemonOf(self, family)
    for _, demon in ipairs(NS.BuffReminderDemons) do
        if demon.family == family then return demon end
    end
    local notices = self.notices
    local pending = notices.summonDemon
    if pending and GetTime() - notices.summonAt <= SUMMON_SECONDS and PetGUID() ~= notices.summonPet then
        notices.summonDemon = nil
        Looks()[family] = pending.key
        return pending
    end
    local key = Looks()[family]
    for _, demon in ipairs(NS.BuffReminderDemons) do
        if demon.key == key then return demon end
    end
end

-- The summoned demon against the demons the player ticked. A family no base
-- demon and no learned look names is never judged. No warning is possible
-- without a known summon spell of a ticked demon.
local function ReadDemon(self)
    local notices = self.notices
    notices.wrongDemon = nil
    if not self.config.demonChoiceWarning then return end
    local _, class = UnitClass("player")
    if not Public(class) or class ~= "WARLOCK" then return end
    local _, family = UnitCreatureFamily("pet")
    if not Public(family) or type(family) ~= "number" then return end
    local current = DemonOf(self, family)
    if not current then return end
    -- One known summon of a ticked demon is enough.
    local chosen = false
    for _, demon in ipairs(NS.BuffReminderDemons) do
        if self.config[demon.key] ~= false then
            for _, spell in ipairs(demon.spells) do
                if R.Known(spell) then
                    chosen = true
                    break
                end
            end
        end
        if chosen then break end
    end
    if chosen then notices.wrongDemon = self.config[current.key] == false end
end

-- Blizzard's pet bar names the stance actions by token (PetActionBar.lua);
-- the passive stance is active when its token reports active.
function R.ReadPet(self, skipHappiness)
    local notices = self.notices
    notices.petPassive, notices.wrongDemon = nil, nil
    local c = self.config
    local happiness = not skipHappiness and self.listen.petHappiness
    if happiness then notices.petUnhappy = nil end
    if not (happiness or c.petPassiveWarning or c.demonChoiceWarning) or NS.IsCombatLocked() then return end
    local alive = LivingPet()
    if happiness then self.listen.petAlive = alive end
    if not alive then return end
    if happiness then notices.petUnhappy = PetIsUnhappy() end
    ReadDemon(self)
    if not c.petPassiveWarning then return end
    for i = 1, NUM_PET_ACTION_SLOTS do
        local name, _, token, active = GetPetActionInfo(i)
        if Public(name) and name == "PET_MODE_PASSIVE" and Public(token) and token == true
            and Public(active) then
            notices.petPassive = active == true
            return
        end
    end
end

function R.PetChanged(self, skipHappiness)
    if self.stock.sacrifice ~= nil and R.SacrificeChanged(self) then
        self:Compile()
    else
        R.ReadPet(self, skipHappiness)
    end
    self:Update("visual")
end

-- Conjure spell and item, strongest first. Any stone is usable for the reminder.
local gems = { { 10054, 8008 }, { 10053, 8007 }, { 3552, 5513 }, { 759, 5514 } }
function R.CompileManaGem(self)
    local notices = self.notices
    notices.checkGem = nil
    if NS.Client.isForever and self.config.foreverManaGem and R.PlayerClass() == "MAGE" then
        for _, gem in ipairs(gems) do
            if R.Known(gem[1]) then notices.checkGem = true break end
        end
    end
end

local function MissingGem()
    for _, gem in ipairs(gems) do
        local count = R.ItemCount(gem[2])
        if not count or count > 0 then return false end
    end
    return true
end

function R.ReadBagNotices(self)
    local notices, classes = self.notices, self.group.classes
    notices.missingGem = notices.checkGem and MissingGem()
    notices.healthstoneMissing = nil
    if not self.config.healthstoneFromWarlock or not classes or not classes.WARLOCK
        or not self.group.unitList or #self.group.unitList < 2 then return end
    local stones = NS.Client.isForever and R.FOREVER_HEALTHSTONES or R.HEALTHSTONES
    local unknown = false
    for _, id in ipairs(stones) do
        local count = R.ItemCount(id)
        if count and count > 0 then
            notices.healthstoneMissing = false
            return
        end
        if count == nil then unknown = true end
    end
    if not unknown then notices.healthstoneMissing = true end
end

-- Stable flags encode the notices without searching a table on each aura
-- update; the ordered text is rebuilt only when a flag changes.
local PASSIVE, UNHAPPY, STONE, SOULSTONE, BEACON, DEMON = 1, 2, 4, 8, 16, 32
local THORNS, GEM = 64, 128
local NOTICES = {
    { bit = THORNS, text = "A tank needs Thorns." },
    { bit = GEM, text = "Conjure a mana gem." },
    { bit = PASSIVE, text = "Pet is set to passive." },
    { bit = UNHAPPY, text = "Your pet is not happy. Feed it." },
    { bit = STONE, text = "No Healthstone in your bags, and a Warlock is here." },
    { bit = SOULSTONE, text = "Your Soulstone is on nobody in the group." },
    { bit = BEACON, text = "One of your Beacons is on nobody in the group." },
    { bit = DEMON, text = "This demon is not one you chose; summon another." },
}

local NOTICE_GAP = 6

-- The notice lines follow the "Notice text size" setting and hang below the
-- row, or above it with a bottom anchor (R.PlaceNote); a settings change calls
-- this (Refresh) and the label's creation does.
function R.StyleNotices(self)
    local label = self.notices.label
    if not label then return end
    R.PlaceNote(label, self.view.host, self.config, true, NOTICE_GAP)
    S.BuffRemindersStyleNote(label, GameFontNormal, self.config, "notice")
end

-- Runs on every evaluation; the text is rebuilt only when the set of active
-- notices changed.
function R.SpecialText(self, allowed)
    local notices = self.notices
    local mask = 0
    if allowed then
        if notices.tankThorns then mask = mask + THORNS end
        if notices.missingGem then mask = mask + GEM end
        if notices.petPassive then mask = mask + PASSIVE end
        if notices.petUnhappy then mask = mask + UNHAPPY end
        if notices.healthstoneMissing then mask = mask + STONE end
        if notices.wrongDemon then mask = mask + DEMON end
        if (notices.soulstoneMissing or notices.beaconMissing) and R.CanRemindAlly(self) then
            if notices.soulstoneMissing then mask = mask + SOULSTONE end
            if notices.beaconMissing then mask = mask + BEACON end
        end
    end
    if notices.mask == mask then
        if notices.recuperate and notices.recuperate.listening then Recovery(self, notices.recuperate, allowed) end
        return
    end
    notices.mask = mask
    local text = ""
    for _, notice in ipairs(NOTICES) do
        local bit = notice.bit
        if mask % (2 * bit) >= bit then
            text = text == "" and S.Text(notice.text) or text .. "\n" .. S.Text(notice.text)
        end
    end
    notices.text = text
    local label = notices.label
    if not label and text ~= "" then
        label = S.CreateFontString(self.view.host, nil, "OVERLAY", "GameFontNormal")
        notices.label = label
        R.StyleNotices(self)
    end
    if label then
        label:SetText(text)
        label:SetShown(text ~= "")
    end
    if notices.recuperate then Recovery(self, notices.recuperate, allowed) end
end

-- No notice line (Edit Mode preview, disable).
function R.HideSpecialText(self)
    R.SpecialText(self, false)
end
