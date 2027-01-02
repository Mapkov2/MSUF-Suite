local _, P = ...
local NS, S = P.NS, P.Suite
if not NS.Client.isForever then return end
-- Every learned totem set of a Shaman as its own row: the call spell and its
-- four totems, each one click. Blizzard's totem bar shows one set at a time.
local ID = "totemSets"
local POINTS = NS.AnchorPoints
local IN_COMBAT = { inCombat = true }
local Public = S.Public
-- Call of the Elements, of the Ancestors, of the Spirits.
local CALLS = { 66842, 66843, 66844 }
local VISIBILITY = "[vehicleui][overridebar][possessbar] hide; show"
local M = { rows = {} }

local function Tooltip(button)
    if NS.Safety.IsForbidden(GameTooltip) then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    if button.call then
        GameTooltip:SetSpellByID(button.call)
    else
        GameTooltip:SetAction(button.slot)
        if not NS.InCombat() then GameTooltip:AddLine(S.Text("Right-click to choose a totem"), .7, .85, 1) end
    end
    GameTooltip:Show()
end

local function Chosen(data)
    local kind, id = GetActionInfo(data.slot)
    if not Public(kind) or not Public(id) then return false end
    return (kind == "spell" and id or 0) == data.spell
end
local function Choose(data)
    if not NS.InCombat() then SetMultiCastSpell(data.slot, data.spell) end
end
local function ChooseTotem(button, click)
    if click ~= "RightButton" or not button.slot or NS.InCombat() then return end
    S.ContextMenu(button, function(_, menu)
        menu:CreateRadio(NONE, Chosen, Choose, { slot = button.slot, spell = 0 })
        for _, spell in ipairs({ GetMultiCastTotemSpells(button.totem) }) do
            local name = S.PublicText(C_Spell.GetSpellName(spell))
            if name then menu:CreateRadio(name, Chosen, Choose, { slot = button.slot, spell = spell }) end
        end
    end)
end

local function Button(self)
    local button = S.CreateFrame("Button", nil, self.host, "SecureActionButtonTemplate")
    button:SetAttribute("useOnKeyDown", false)
    button:RegisterForClicks("AnyUp")
    button.back = S.CreateTexture(button, nil, "BACKGROUND")
    button.back:SetAllPoints()
    button.back:SetColorTexture(.06, .07, .09, .8)
    button.icon = S.PrepareIconTexture(S.CreateTexture(button, nil, "ARTWORK"), true)
    button.icon:SetAllPoints()
    button.cooldown = S.CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
    button.cooldown:SetAllPoints()
    button.cooldown:SetDrawEdge(false)
    button:SetScript("OnEnter", Tooltip)
    button:SetScript("OnLeave", NS.Safety.HideOwnedTooltip)
    button:SetScript("OnHide", NS.Safety.HideOwnedTooltip)
    button:SetScript("PostClick", ChooseTotem)
    return button
end

local function PaintCooldown(button)
    local duration
    if button.call then
        duration = C_Spell.GetSpellCooldownDuration(button.call)
    elseif button.slot then
        duration = C_ActionBar.GetActionCooldownDuration(button.slot)
    end
    if Public(duration) and duration == nil then
        button.cooldown:Clear()
    else
        button.cooldown:SetCooldownFromDurationObject(duration)
    end
end

local function Each(self, visit)
    for row = 1, self.count or 0 do
        local buttons = self.rows[row]
        for i = 1, self.columns do visit(buttons[i]) end
    end
end

local function Cooldowns(self) Each(self, PaintCooldown) end

local function PaintIcon(button)
    button.icon:SetTexture(button.call and C_Spell.GetSpellTexture(button.call) or C_ActionBar.GetActionTexture(button.slot))
    PaintCooldown(button)
end

-- The learned sets and the totem kinds the character has, in Blizzard's order.
local calls, kinds = {}, {}
local function ReadSets()
    local sets, totems = 0, 0
    for index = 1, #CALLS do
        local known = C_SpellBook.IsSpellKnown(CALLS[index])
        if Public(known) and known then
            sets = sets + 1
            calls[sets] = index
        end
    end
    for i = 1, #SHAMAN_TOTEM_PRIORITIES do
        local totem = SHAMAN_TOTEM_PRIORITIES[i]
        if GetMultiCastTotemSpells(totem) then
            totems = totems + 1
            kinds[totems] = totem
        end
    end
    return sets, totems
end

local function Arrange(button, row, column, size, step)
    button:SetSize(size, size)
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", (column - 1) * step, -(row - 1) * step)
    button:Show()
end

-- Secure buttons change only outside combat (S.Queue runs Refresh again).
local function Build(self)
    if NS.IsCombatLocked() then
        S.Queue(ID)
        return
    end
    local sets, totems = ReadSets()
    local page = C_ActionBar.GetMultiCastBarIndex()
    if not S.Finite(page) or totems == 0 then sets = 0 end
    local size = self.config.buttonSize
    local step = size + self.config.spacing
    self.count, self.columns = sets, totems + 1
    for row = 1, sets do
        local buttons = self.rows[row]
        if not buttons then
            buttons = {}
            for i = 1, 5 do buttons[i] = Button(self) end
            self.rows[row] = buttons
        end
        local call = buttons[1]
        call.call = CALLS[calls[row]]
        call:SetAttribute("type1", "spell")
        call:SetAttribute("spell", call.call)
        Arrange(call, row, 1, size, step)
        for i = 1, totems do
            local button = buttons[i + 1]
            button.totem = kinds[i]
            button.slot = (page - 1) * 12 + (calls[row] - 1) * 4 + kinds[i]
            button:SetAttribute("type1", "action")
            button:SetAttribute("action", button.slot)
            Arrange(button, row, i + 1, size, step)
        end
        for i = totems + 2, 5 do buttons[i]:Hide() end
    end
    for row = sets + 1, #self.rows do
        for i = 1, 5 do self.rows[row][i]:Hide() end
    end
    self.host:SetSize(math.max(1, self.columns * step - self.config.spacing),
        math.max(1, sets * step - self.config.spacing))
    Each(self, PaintIcon)
end

local function SlotChanged(self, _, slot)
    if not Public(slot) or not self.count or self.count == 0 then return end
    -- Slot 0: every slot changed.
    Each(self, function(button) if slot == 0 or button.slot == slot then PaintIcon(button) end end)
end

function M:Refresh()
    if NS.IsCombatLocked() then
        S.Queue(ID)
        return
    end
    S.PlaceHost(self.host, self.config)
    Build(self)
end

function M:Enable()
    if not self.host then
        self.host = S.CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        self.host:SetFrameStrata("MEDIUM")
    end
    self:Refresh()
    RegisterStateDriver(self.host, "visibility", VISIBILITY)
    self.context:Event("SPELL_UPDATE_COOLDOWN", self.context:Coalesce(.1, Cooldowns), IN_COMBAT)
    self.context:Event("ACTIONBAR_SLOT_CHANGED", SlotChanged, IN_COMBAT)
    local build = self.context:Coalesce(.2, Build)
    self.context:Event("UPDATE_MULTI_CAST_ACTIONBAR", build, IN_COMBAT)
    self.context:Event("SPELLS_CHANGED", build, IN_COMBAT)
    self.context:Event("PLAYER_ENTERING_WORLD", build, IN_COMBAT)
end

-- The controller stops a module only outside combat lockdown (S.Apply).
function M:Disable()
    if not self.host then return end
    UnregisterStateDriver(self.host, "visibility")
    self.host:Hide()
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "sets", {
        label = "Totem sets", order = 653,
        getFrame = function() return self.host end,
        xKey = "x", yKey = "y", pointKey = "point",
        point = function() return POINTS[self.config.point] or "CENTER" end,
        quickPosition = true, historyKeys = { "scale", "buttonSize" }, sizeKeys = { "scale" },
    })
end

S.Install(ID, M)
