local _, P = ...
local NS, S = P.NS, P.Suite

-- IDs join the native build, or are appended when the configured key is
-- pressed over an open tooltip. Appended lines stay until the next build.
local M = {}
local Line = S.TooltipLines.Line
local handlers = {}
local ALWAYS = 4
local READ_KEY = { IsAltKeyDown, IsShiftKeyDown, IsControlKeyDown }
local KEY_MODE = { LALT = 1, RALT = 1, LSHIFT = 2, RSHIFT = 2, LCTRL = 3, RCTRL = 3 }
-- The tooltip data that already carries the IDs, and the account lines.
local idsFor, accountFor
-- An account currency request is on its way (until the data arrives).
local requested

local function AddID(tooltip, label, id)
    if not S.Finite(id) or id < 1 then return end
    Line(tooltip, label, tostring(math.floor(id)))
end

local function KeyHeld(mode)
    if mode == ALWAYS then return true end
    local held = (READ_KEY[mode] or IsAltKeyDown)()
    return S.Public(held) and held == true
end

local function KeyPressed(mode, key, down)
    return down == 1 and KEY_MODE[key] == (mode or 1)
end

local function IDsWanted()
    return KeyHeld(M.config.idModifier)
end

-- Blizzard's temporary weapon enchant buttons carry auraType "TempEnchant"
-- and their equipment slot as the button ID.
local function TempEnchant(tooltip)
    if NS.Safety.IsForbidden(tooltip) then return end
    local owner = tooltip:GetOwner()
    if S.PublicText(NS.Safety.Field(owner, "auraType")) ~= "TempEnchant" then return end
    local slot = owner:GetID()
    if not S.Finite(slot) then return end
    local info = C_PaperDollInfo.GetTemporaryEnchantmentInfo(slot)
    if S.Public(info) and type(info) == "table" and canaccesstable(info) then AddID(tooltip, "Enchant ID", info.enchantID) end
end

local function Item(tooltip, data)
    if not IDsWanted() then return end
    idsFor = data
    AddID(tooltip, "Item ID", data.id)
    if M.config.showTempEnchant then TempEnchant(tooltip) end
end

local function Spell(tooltip, data)
    if not IDsWanted() then return end
    idsFor = data
    AddID(tooltip, "Spell ID", data.id)
    if M.config.showSpellIcon then S.TooltipLines.SpellIcon(tooltip, data) end
end

-- The client prints an aura's spell ID itself while this CVar is on.
local function Aura(tooltip, data)
    if not IDsWanted() then return end
    idsFor = data
    if not GetCVarBool("tooltipShowAuraSpellIDs") then AddID(tooltip, "Spell ID", data.id) end
    if M.config.showSpellIcon then S.TooltipLines.SpellIcon(tooltip, data) end
end

local function Quest(tooltip, data)
    if not IDsWanted() then return end
    idsFor = data
    if M.config.showQuestCurrency then AddID(tooltip, "Quest ID", data.id) end
end

local function SortByAmount(a, b)
    return a.amount == b.amount and a.name < b.name or a.amount > b.amount
end

-- Blizzard's account character currency data, when the client has it ready.
-- The client loads it only on request, as Blizzard's currency transfer
-- button asks when it shows (Blizzard_CurrencyTransfer.lua): the first
-- currency tooltip that needs IDs and finds it missing asks once, and
-- ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED adds the lines (AccountArrived).
local function AccountCurrency(tooltip, id)
    local ready = C_CurrencyInfo.IsAccountCharacterCurrencyDataReady()
    if not S.Public(ready) or ready ~= true then
        if not requested then
            requested = true
            C_CurrencyInfo.RequestCurrencyDataForAccountCharacters()
        end
        return
    end
    local entries = C_CurrencyInfo.FetchCurrencyDataFromAccountCharacters(id)
    if not S.Public(entries) or type(entries) ~= "table" or not canaccesstable(entries) then return end
    local rows, total = {}, 0
    for i = 1, #entries do
        local entry = entries[i]
        if S.Public(entry) and type(entry) == "table" and canaccesstable(entry) then
            local name = S.PublicText(entry.fullCharacterName) or S.PublicText(entry.characterName)
            local amount = entry.quantity
            if name and S.Finite(amount) and amount > 0 then
                rows[#rows + 1] = { name = name, amount = amount }
                total = total + amount
            end
        end
    end
    if #rows == 0 or not S.Finite(total) then return false end
    table.sort(rows, SortByAmount)
    Line(tooltip, "Known across characters", tostring(math.floor(total)))
    for i = 1, math.min(#rows, 8) do
        tooltip:AddDoubleLine(rows[i].name, tostring(math.floor(rows[i].amount)), .7, .75, .8, 1, 1, 1)
    end
    return true
end

local function AccountLines(tooltip, data)
    if M.config.showAccountCurrency and S.Finite(data.id) and AccountCurrency(tooltip, data.id) then
        accountFor = data
    end
end

local function Currency(tooltip, data)
    if not IDsWanted() then return end
    idsFor = data
    if M.config.showQuestCurrency then AddID(tooltip, "Currency ID", data.id) end
    AccountLines(tooltip, data)
end

local function Unit(tooltip, data)
    if not IDsWanted() then return end
    idsFor = data
    local guid = S.PublicText(data.guid)
    if not guid then
        local unit = S.TooltipLines.UnitName(data)
        if not unit then unit = P.TooltipUnitDetails.Token(tooltip, data) end
        if unit then guid = S.PublicText(UnitGUID(unit)) end
    end
    if not guid or not (guid:find("^Creature%-") or guid:find("^Vehicle%-")) then return end
    AddID(tooltip, "Creature ID", tonumber((select(6, strsplit("-", guid)))))
end

------------------------------------------------------------------ open tooltips
-- A press over a tooltip that was built without IDs appends them.
local function ModifierPressed(_, _, key, down)
    if not KeyPressed(M.config.idModifier, key, down) then return end
    local lines = S.TooltipLines
    local native, tooltip, data = lines.NativeUnitTooltip()
    if native then tooltip, data = lines.Open(native) end
    local panel = not data and lines.UnitPanel()
    if panel then tooltip, data = lines.Open(panel) end
    if not data then tooltip, data = lines.Open() end
    local handler = data and S.Finite(data.type) and handlers[data.type]
    if not handler or data == idsFor then return end
    handler(tooltip, data)
    S.TooltipLines.Grow(tooltip)
end

-- Account character currency data that arrives while a currency tooltip is
-- open with its ID adds the lines it waited for.
local function AccountArrived()
    requested = nil
    local tooltip, data = S.TooltipLines.Open()
    if not data or data ~= idsFor or data == accountFor
        or not S.Finite(data.type) or data.type ~= Enum.TooltipDataType.Currency then return end
    AccountLines(tooltip, data)
    if accountFor == data then S.TooltipLines.Grow(tooltip) end
end

local function Listen(self)
    if self.config.idModifier == ALWAYS then
        self.context:RemoveEvent("MODIFIER_STATE_CHANGED")
    else
        self.context:Event("MODIFIER_STATE_CHANGED", ModifierPressed)
    end
    if self.config.showAccountCurrency then
        self.context:Event("ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED", AccountArrived)
    else
        self.context:RemoveEvent("ACCOUNT_CHARACTER_CURRENCY_DATA_RECEIVED")
    end
end

function M:Enable()
    local lines, kinds = S.TooltipLines, Enum.TooltipDataType
    lines.Add(self, "Item", Item)
    lines.Add(self, "Spell", Spell)
    lines.Add(self, "UnitAura", Aura)
    lines.Add(self, "Unit", Unit)
    lines.Add(self, "Quest", Quest)
    lines.Add(self, "Currency", Currency)
    handlers[kinds.Item], handlers[kinds.Spell], handlers[kinds.Unit] = Item, Spell, Unit
    handlers[kinds.Quest], handlers[kinds.Currency] = Quest, Currency
    handlers[kinds.UnitAura] = Aura
    Listen(self)
end

function M:Refresh() Listen(self) end

function M:Disable()
    idsFor, accountFor, requested = nil, nil, nil
end

S.Install("tooltipIDs", M)
