local _, P = ...
local NS, S = P.NS, P.Suite
local Consumables = P.MacroConsumables
local MACROS = NS.ConsumableMacros
local Module = {}
local QUESTION_MARK_ICON = 134400
local PREPARE_EVENTS = { "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN", "PLAYER_LEVEL_UP",
    "SKILL_LINES_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "ITEM_DATA_LOAD_RESULT" }

local function Find(macro)
    local index = GetMacroIndexByName(macro.name)
    if NS.Finite(index) and index > 0 then return index end
end

local function Kind(kind)
    for _, macro in ipairs(MACROS) do
        if macro.kind == kind then return macro end
    end
end

local function AnyMade()
    for _, macro in ipairs(MACROS) do
        if Find(macro) then return true end
    end
    return false
end

-- Rewrites only the macro text; the name and the icon the player chose stay.
-- With no matching item in the bags the macro keeps its last item.
local function Update(macro, index, entries)
    local _, _, current = GetMacroInfo(index)
    if NS.IsSecret(current) or type(current) ~= "string" then return end
    current = current:gsub("\r\n", "\n")
    local body = Consumables.Build(macro.kind, Module.config, entries, current)
    if not body or current == body then return end
    -- nil name and icon keep both, as Blizzard's macro window saves a macro.
    NS.Dispatch(NS.Finish, EditMacro, index, nil, nil, body)
end

local function Cancel()
    if Module.pending then
        Module.pending:Cancel()
        Module.pending = nil
    end
end

local function Flush()
    Module.pending = nil
    if not Module.active or Module.suspended or NS.InCombat() then return end
    local entries
    for _, macro in ipairs(MACROS) do
        local index = Find(macro)
        if index then
            entries = entries or Consumables.Scan()
            Update(macro, index, entries)
        end
    end
end

local function Queue()
    if Module.active and not Module.suspended and not Module.pending and not NS.InCombat() then
        Module.pending = C_Timer.NewTimer(0.1, Flush)
    end
end

local function FinishRefresh()
    if Module.active then Module:Refresh() end
end

local function Suspend()
    if NS.CombatGate then NS.CombatGate.Cancel("qol:macro-builder") end
    Module.suspended = true
    Cancel()
    Module.frame:UnregisterAllEvents()
    Module.frame:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function OnEvent(_, event, itemID, success)
    if event == "PLAYER_REGEN_DISABLED" then
        Suspend()
    elseif event == "PLAYER_REGEN_ENABLED" or event == "UPDATE_MACROS" then
        Module:Refresh(event)
    elseif event ~= "ITEM_DATA_LOAD_RESULT" or Consumables.ItemLoaded(itemID, success) then
        Queue()
    end
end

-- The menu's row button: creates the character macro, or picks it up once it exists.
function Module:Use(kind)
    local macro = Kind(kind)
    if not self.active or not macro or NS.InCombat() then return false end
    local index = Find(macro)
    if index then
        if GetCursorInfo() ~= nil then return false end
        PickupMacro(index)
        return true
    end
    local _, characterCount = GetNumMacros()
    local limit = Constants.MacroConsts.MAX_CHARACTER_MACROS
    if not NS.Finite(characterCount) or not NS.Finite(limit) or characterCount >= limit then
        NS.Print(S.Text("Your character macros are full."))
        return false
    end
    local body = Consumables.Build(kind, self.config) or "#showtooltip"
    NS.Dispatch(NS.Finish, CreateMacro, macro.name, QUESTION_MARK_ICON, body, true)
    self:Refresh()
    return Find(macro) ~= nil
end

-- Settings edits and macro list changes land here: the bag events run only while a Suite macro exists.
function Module:Refresh(event)
    Cancel()
    if not self.active then return end
    if not self.frame then
        self.frame = S.CreateFrame("Frame")
        self.frame:SetScript("OnEvent", OnEvent)
    end
    if NS.InCombat() then
        if event == "PLAYER_REGEN_ENABLED" and not NS.IsCombatLocked() and NS.CombatGate then
            self.frame:UnregisterAllEvents()
            self.frame:RegisterEvent("PLAYER_REGEN_DISABLED")
            NS.CombatGate.RunOrDefer("qol:macro-builder", FinishRefresh)
            return
        end
        return Suspend()
    end
    if NS.CombatGate then NS.CombatGate.Cancel("qol:macro-builder") end
    self.frame:UnregisterAllEvents()
    self.suspended = false
    -- The macro list can arrive after login, and players delete or rename macros.
    self.frame:RegisterEvent("UPDATE_MACROS")
    if not AnyMade() then return end
    for _, ev in ipairs(PREPARE_EVENTS) do
        if NS.Client.SupportsEvent(ev) then self.frame:RegisterEvent(ev) end
    end
    self.frame:RegisterEvent("PLAYER_REGEN_DISABLED")
    Queue()
end

function Module:Enable()
    self:Refresh()
end

function Module:Disable()
    if NS.CombatGate then NS.CombatGate.Cancel("qol:macro-builder") end
    Cancel()
    if self.frame then self.frame:UnregisterAllEvents() end
    self.suspended = false
end

S.Install("macroBuilder", Module)
