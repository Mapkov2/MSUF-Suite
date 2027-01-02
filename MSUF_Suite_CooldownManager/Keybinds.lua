local _, P = ...
local NS, S = P.NS, P.Suite
local C = P.CDM
-- Spell -> short key text for icons on bars that show keybinds. Texts are
-- cached per spell (items per item ID); icons get theirs through
-- Icons.SetKeybind. Binding and action slot events and changes of the suite
-- action bars (MSUFSuite.ActionBars.BindingsChanged) drop the cache, bar
-- content changes only push cached texts (new spells are looked up once);
-- a burst of requests shares one pass 0.2 s after its first request.
-- Nothing here runs per cooldown event. Key texts are the action bars' own
-- (S.KeyText), so an icon and its button show the same label.
local Keybinds = { map = {} }
C.Keybinds = Keybinds
local Public = S.Public
local type, pairs = type, pairs
local wipe = C.wipe
local KIND = C.Const.KIND
local DELAY = 0.2

-- Running suite bars resolve their own buttons. In the native fallback
-- keep the legacy bar 10 alias for spells only. Native items on 109-120
-- belong to the main bar's form pages, never to independent buttons.
local SPELL_ONLY = {}
local RANGES = {
    { 1, 12, "ACTIONBUTTON" }, { 61, 72, "MULTIACTIONBAR1BUTTON" }, { 49, 60, "MULTIACTIONBAR2BUTTON" },
    { 25, 36, "MULTIACTIONBAR3BUTTON" }, { 37, 48, "MULTIACTIONBAR4BUTTON" }, { 145, 156, "MULTIACTIONBAR5BUTTON" },
    { 157, 168, "MULTIACTIONBAR6BUTTON" }, { 169, 180, "MULTIACTIONBAR7BUTTON" },
    { 13, 24, "MSUFSUITE_BAR9_BUTTON" }, { 109, 120, "MSUFSUITE_BAR10_BUTTON" },
    { 73, 120, "ACTIONBUTTON" },
}
local SLOTS, COMMANDS, MAIN = {}, {}, {}
for i = 1, #RANGES do
    local first, last, prefix = RANGES[i][1], RANGES[i][2], RANGES[i][3]
    for slot = first, last do
        local n = #SLOTS + 1
        if prefix == "MSUFSUITE_BAR10_BUTTON" then SPELL_ONLY[n] = true end
        SLOTS[n], COMMANDS[n], MAIN[n] = slot, prefix .. ((slot - first) % 12 + 1), prefix == "ACTIONBUTTON"
    end
end
local MAIN_COMMANDS = {}
for n = 1, 12 do MAIN_COMMANDS[n] = "ACTIONBUTTON" .. n end

local function BoundKey(command)
    local key = GetBindingKey(command)
    if Public(key) and type(key) == "string" and key ~= "" then return key end
end

local function Yes(value) return Public(value) and value == true end
-- The page the main bar keys (ACTIONBUTTON1-12) press now, as Blizzard pages
-- MainActionBar (ActionBarController_UpdateAll, Retail and Forever).
local function MainPage()
    local bar, page = C_ActionBar, nil
    if Yes(bar.HasVehicleActionBar()) then
        page = bar.GetVehicleBarIndex()
    elseif Yes(bar.HasOverrideActionBar()) then
        page = bar.GetOverrideBarIndex()
    elseif Yes(bar.HasTempShapeshiftActionBar()) then
        page = bar.GetTempShapeshiftBarIndex()
    else
        page = bar.GetActionBarPage()
        if S.Finite(page) and page == 1 and Yes(bar.HasBonusActionBar()) then page = bar.GetBonusBarIndex() end
    end
    return S.Finite(page) and page or 1
end

-- The first candidate whose slot is in `wanted` and has a key; "" for none.
-- Following the page, the main bar keys answer only for their current page.
local function FirstKey(wanted, match)
    local follow = C.state.keybindStable == false
    if follow then
        local first = (MainPage() - 1) * 12
        for n = 1, 12 do
            if wanted[first + n] == match then
                local key = BoundKey(MAIN_COMMANDS[n])
                if key then return S.KeyText(key) end
            end
        end
    end
    for i = 1, #SLOTS do
        if wanted[SLOTS[i]] == match and (match == true or not SPELL_ONLY[i])
            and (not MAIN[i] or not follow and (SLOTS[i] <= 12 or S.HasFormPages())) then
            local key = BoundKey(COMMANDS[i])
            if key then return S.KeyText(key) end
        end
    end
    return ""
end

local spellSlots = {}
local function Lookup(spell)
    local export = S.ActionBarsBindingForSpell
    if type(export) == "function" then
        local text = export(spell, C.state.keybindStable == false)
        if Public(text) and type(text) == "string" then return text end
    end
    local slots = C_ActionBar.FindSpellActionButtons(spell)
    if not (Public(slots) and type(slots) == "table") then return "" end
    wipe(spellSlots)
    for i = 1, #slots do
        local slot = slots[i]
        if Public(slot) and type(slot) == "number" then spellSlots[slot] = true end
    end
    return FirstKey(spellSlots, true)
end

function Keybinds.Text(spell)
    if not Public(spell) or not spell then return "" end
    local text = Keybinds.map[spell]
    if text == nil then
        local family = C.Ranks.on and C.Ranks.Family(spell)
        if family then
            for i = #family, 1, -1 do
                text = Lookup(family[i])
                if text ~= "" then break end
            end
        else
            text = Lookup(spell)
        end
        Keybinds.map[spell] = text
    end
    return text
end

-- Trinkets and other items sit on the bars as item actions, which
-- FindSpellActionButtons never matches (there is no item counterpart): one
-- scan per binding change, shared by every item. The original slot order
-- still decides between an active form, the main bar and secondary keys.
local itemMap, itemSlots = {}, {}
-- Page 11 (skyriding) counts only for labels that follow the page: no bar of its own, no stable key.
local FIRST_SKYRIDING, LAST_SKYRIDING = 121, 132
local function ReadItem(slot)
    if itemSlots[slot] ~= nil then return end
    local kind, id = GetActionInfo(slot)
    itemSlots[slot] = Public(kind) and kind == "item" and Public(id) and id or false
end
local function ItemLookup(item)
    if itemSlots[1] == nil then
        for i = 1, #SLOTS do ReadItem(SLOTS[i]) end
        if C.state.keybindStable == false then
            for slot = FIRST_SKYRIDING, LAST_SKYRIDING do ReadItem(slot) end
        end
    end
    local export = S.ActionBarsBindingForItem
    if export then
        local text = export(item, C.state.keybindStable == false, itemSlots)
        if Public(text) and type(text) == "string" then return text end
    end
    return FirstKey(itemSlots, item)
end

-- An item entry (Blizzard's trinket records, the equipment-slot rows and
-- custom items) takes the key of its item action, else its use spell's.
-- An item family goes by the rank the bags hold (categoryItem).
function Keybinds.EntryText(entry)
    local item = entry.itemID
    if entry.src == "i" then
        local category = entry.categoryItem
        if not Public(category) then return "" end
        item = category or item
    end
    if (entry.equipSlot or entry.src == "e" or entry.src == "i") and S.Finite(item) then
        local text = itemMap[item]
        if text == nil then
            text = ItemLookup(item)
            itemMap[item] = text
        end
        if text ~= "" then return text end
    end
    -- Action slots hold the base spell of an override.
    return Keybinds.Text(entry.base or entry.spell)
end

-- Cold: pushes key text to every entry of a cooldown bar that shows
-- keybinds, from the cache where it has the spell.
function Keybinds.Refresh()
    for slot, plan in pairs(C.plans) do
        local view = C.views[slot]
        if plan.kind == KIND.COOLDOWN and view and view.keybind and not view.numbers then
            local entries = plan.entries
            for i = 1, #entries do
                local entry = entries[i]
                if entry.src ~= "p" then
                    local text = Keybinds.EntryText(entry)
                    if entry.keyText ~= text then C.Icons.SetKeybind(entry, text) end
                end
            end
        end
    end
    C.Effects.Recommendation()
end

-- Bindings or action slots changed: every text is looked up again.
function Keybinds.Rebuild()
    wipe(Keybinds.map)
    wipe(itemMap)
    wipe(itemSlots)
    Keybinds.Refresh()
end

-- One pass 0.2 s after the first request of a burst (requests in between
-- join it); stale (binding and action slot events) drops the cache first.
local armed, stale = false, false
local function Fire()
    armed = false
    local fresh = stale
    stale = false
    if not C.M.active then return end
    if fresh then
        Keybinds.Rebuild()
    else
        Keybinds.Refresh()
    end
end
local FIRE_WAKE = C.NewWake(Fire)

function Keybinds.Request(bindings)
    if bindings then stale = true end
    if armed then return end
    armed = true
    C.Wake(FIRE_WAKE, DELAY)
end

function Keybinds.Clear()
    wipe(Keybinds.map)
    wipe(itemMap)
    wipe(itemSlots)
    stale = false
end
