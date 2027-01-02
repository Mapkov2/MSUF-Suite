local _, P = ...
local NS, S = P.NS, P.Suite
local NO_VALUE = P.NO_VALUE
local CREST = NS.DataTextCrestMode

-- The additional DataText sources: one binding per configured place
-- ("kind:bar:place"), their values and the events that change them.
-- Actions.lua owns what their clicks and tooltips do.
local Sources = { bindings = {} }
local ICON_SIZE, ICON_GAP, ICON_TEXT_GAP = 14, 2, 4
-- A reputation step with its name and percentage, such as "Renown 12 - 45%".
local STEP_PROGRESS = S.Text("%s · %d%%", true)
P.DataTextSources = Sources
S.DataTextExtraSources = Sources
local broker, owner
local SeasonSelection
Sources.AUDIO = { "Sound_MasterVolume", "Sound_SFXVolume", "Sound_MusicVolume", "Sound_AmbienceVolume", "Sound_DialogVolume" }
local EVENTS = {
    CURRENCY_DISPLAY_UPDATE = { currency = true, crests = true },
    PLAYER_AVG_ITEM_LEVEL_UPDATE = { itemLevel = true },
    PLAYER_EQUIPMENT_CHANGED = { itemLevel = true },
    SKILL_LINES_CHANGED = { professions = true },
    PLAYER_SPECIALIZATION_CHANGED = { specialization = true, specLoot = true },
    PLAYER_LOOT_SPEC_UPDATED = { specLoot = true },
    PLAYER_LEVEL_UP = { progress = true },
    UPDATE_FACTION = { progress = true },
    MAJOR_FACTION_RENOWN_LEVEL_CHANGED = { progress = true },
    PLAYER_XP_UPDATE = { progress = true },
    UPDATE_EXHAUSTION = { progress = true },
    CVAR_UPDATE = { audio = true },
    BAG_UPDATE_DELAYED = { hearth = true },
    TOYS_UPDATED = { hearth = true },
    SPELLS_CHANGED = { specialization = true, specLoot = true, portals = true },
    ITEM_UPGRADE_MASTER_SET_ITEM = { crests = true },
}
Sources.kinds = {
    broker = true, currency = true, crests = true, itemLevel = true, professions = true, specialization = true,
    audio = true, hearth = true, progress = true, portals = true, microMenu = true, specLoot = true, travel = true,
}
-- Built-in places that borrow the same secure overlay, and the window the
-- Blizzard button it clicks opens (S.PanelButton).
Sources.panelSources = { durability = "character", coordinates = "worldMap", location = "worldMap",
    gold = "bags", sessionGold = "bags", todayGold = "bags", bags = "bags" }
-- Under WoW Forever's Gamepad UI the date, clock and Professions places
-- borrow it too: they otherwise open their windows from the Suite's own code
-- (ToggleCalendar, ToggleProfessionsBook), which leaves Blizzard's gamepad
-- focus state tainted there (MSUF_Suite_Modules/Dialogs.lua, S.GamepadUI).
Sources.gamepadPanelSources = { date = "calendar", clock = "calendar" }
Sources.gamepadPanelKinds = { professions = "professions" }

local function Text(value)
    return S.Public(value) and type(value) == "string" and value or nil
end

local function Number(value)
    return S.Finite(value) and value or nil
end

local function AddIcon(binding, texture)
    local icon = Number(texture) or Text(texture)
    if icon then binding.icons[#binding.icons + 1] = icon end
end

-- LibDataBroker-1.1 through LibStub when another addon loaded it; the Suite
-- bundles neither.
local function Broker()
    if not broker and _G.LibStub then broker = LibStub:GetLibrary("LibDataBroker-1.1", true) end
    return broker
end

-- The broker data object of a binding, or nil.
function Sources.BrokerObject(binding)
    if NS.Extensions then
        local object, reserved = NS.Extensions.Broker(binding.broker)
        if reserved then return object end
    end
    local lib = Broker()
    return lib and lib:GetDataObjectByName(binding.broker) or nil
end

function Sources.Bind(button, config, index, slot, kind)
    local prefix = "bar" .. index .. "Slot" .. slot
    local key = kind .. ":" .. index .. ":" .. slot
    local binding = Sources.bindings[key] or { icons = {} }
    binding.kind, binding.button, binding.prefix = kind, button, prefix
    binding.broker = config[prefix .. "Broker"] or ""
    binding.currency = tonumber(config[prefix .. "Currency"]) or 0
    binding.stat = config[prefix .. "Stat"]
    binding.maxWidth = config[prefix .. "MaxWidth"] or 180
    binding.padding = NS.DataTextPlacePadding(config[prefix .. "Padding"], button.bar.style)
    binding.iconR, binding.iconG, binding.iconB = S.RGB(config[prefix .. "IconColor"] or "ffffff")
    if kind == "microMenu" then
        binding.caption = NS.DataTextMenuCaption(config[prefix .. "MenuLabel"])
        binding.menuSound = config[prefix .. "MenuSound"] ~= false
    end
    Sources.bindings[key] = binding
    button.source, button.extra = key, binding
    return key
end

function Sources.Has(key)
    return Sources.bindings[key] ~= nil
end

local function Currency(id)
    local info = id > 0 and C_CurrencyInfo.GetCurrencyInfo(id)
    if NS.IsSecret(info) or type(info) ~= "table" then return end
    local discovered, quantity, name = info.discovered, info.quantity, info.name
    if NS.IsSecret(discovered) or discovered == false or not S.PublicText(name) then return end
    if S.Finite(quantity) then return info, name, quantity end
end

-- One event slot per module. Hearthstones and observed upgrade items share the
-- request for an ID, but only the places still waiting for it repaint.
local ITEM_LOADED = "ITEM_DATA_LOAD_RESULT"
local itemLoads, pendingLoads = { hearth = {}, crests = {} }, 0

local function FinishLoad(module, loads, id)
    loads[id], pendingLoads = false, pendingLoads - 1
    if pendingLoads == 0 then module.context:RemoveEvent(ITEM_LOADED) end
end

local function ItemLoaded(module, _, id, success)
    if not S.Finite(id) then return end
    for kind, loads in pairs(itemLoads) do
        if loads[id] then
            FinishLoad(module, loads, id)
            if S.Public(success) and success then Sources.Refresh(kind) end
        end
    end
end

local function StopItemLoads(module, loads, clearFailed, keep)
    if not module or not next(loads) then return end
    for id, loading in pairs(loads) do
        if not keep or not keep[id] then
            if loading then FinishLoad(module, loads, id) end
            if clearFailed or loading then loads[id] = nil end
        end
    end
end

local function LoadItem(kind, id)
    if not owner or owner.paused or itemLoads[kind][id] ~= nil then return end
    local requested = itemLoads.hearth[id] or itemLoads.crests[id]
    itemLoads[kind][id], pendingLoads = true, pendingLoads + 1
    if pendingLoads == 1 then owner.context:Event(ITEM_LOADED, ItemLoaded, true) end
    if not requested then C_Item.RequestLoadItemDataByID(id) end
end

------------------------------------------------------------------ seasonal crests
-- Native season metadata exists only while an upgrade item is selected.
-- Keep the last observed list for this login; never invent a season or
-- replace it with unrelated currency IDs when the API has no item.
function Sources.ObserveSeasonCosts()
    -- Forever has no C_ItemUpgrade and no modern equipment upgrades.
    if not NS.Client.modernEquipment or not C_ItemUpgrade then return end
    local info = C_ItemUpgrade.GetItemUpgradeItemInfo()
    local costs = S.Public(info) and type(info) == "table" and info.upgradeCostTypesForSeason
    if NS.IsSecret(costs) or type(costs) ~= "table" or #costs == 0 then return end
    local observed = {}
    for i = 1, math.min(#costs, 32) do
        local cost = costs[i]
        if S.Public(cost) and type(cost) == "table" then
            local order, currencyID, itemID = Number(cost.orderIndex), Number(cost.currencyID), Number(cost.itemID)
            if order and (currencyID or itemID) then
                observed[#observed + 1] = { order = order, currencyID = currencyID, itemID = itemID, source = Text(cost.sourceString) }
            end
        end
    end
    table.sort(observed, function(a, b) return a.order < b.order end)
    Sources.seasonCosts = #observed > 0 and observed or nil
    Sources.seasonItem = Text(info.name)
    if owner then SeasonSelection(owner.config) end
end

function Sources.CrestChoices()
    return Sources.seasonCosts or {}
end

local selectionText, selectionCosts, selectionMode, selectedCosts, crestTooltipDirty
SeasonSelection = function(config)
    local mode = config.crestMode == CREST.SELECTED and CREST.SELECTED or CREST.OBSERVED
    local text = Text(mode == CREST.SELECTED and config.crestCurrencyIDs or config.crestCurrencies) or ""
    if selectedCosts and selectionText == text and selectionCosts == Sources.seasonCosts and selectionMode == mode then
        return selectedCosts
    end
    selectionText, selectionCosts, selectionMode = text, Sources.seasonCosts, mode
    -- New stage identities and the observed item can change even at identical balances.
    selectedCosts, crestTooltipDirty = {}, true
    local costs = Sources.seasonCosts or {}
    local byOrder = {}
    for _, cost in ipairs(costs) do
        if not byOrder[cost.order] then byOrder[cost.order] = cost end
    end
    local count = 0
    -- Imported configuration is bounded independently of its string length.
    for id in text:sub(1, 4096):gmatch("%d+") do
        count = count + 1
        local number = tonumber(id)
        local cost
        if mode == CREST.SELECTED then
            cost = Number(number) and number > 0 and number < 2147483647 and { currencyID = number, order = count } or nil
        else
            cost = byOrder[number]
        end
        if cost then selectedCosts[#selectedCosts + 1] = cost end
        if count == 128 then break end
    end
    if count == 0 and mode == CREST.OBSERVED then
        for _, cost in ipairs(costs) do selectedCosts[#selectedCosts + 1] = byOrder[cost.order] end
    end
    if next(itemLoads.crests) then
        local keep = {}
        for _, cost in ipairs(selectedCosts) do
            if cost.itemID and not cost.currencyID and itemLoads.crests[cost.itemID] then keep[cost.itemID] = true end
        end
        StopItemLoads(owner, itemLoads.crests, true, keep)
    end
    return selectedCosts
end
function Sources.CrestTooltipCosts()
    crestTooltipDirty = nil
    return selectedCosts
end

-- The upgrade window spends quantity. Only earned-based limits count season progress
-- (Blizzard_FrameXMLUtil/CurrencyContainer.lua, WillCurrencyRewardOverflow).
local function SeasonValue(cost)
    if cost.currencyID then
        local info, name, quantity = Currency(cost.currencyID)
        if not info or quantity < 0 then return end
        local useEarned = info.useTotalEarnedForMaxQty
        if S.Public(useEarned) and useEarned == true then
            local cap, earned = info.maxQuantity, info.totalEarned
            if S.Finite(cap) and cap > 0 and S.Finite(earned) and earned >= 0 then
                return name, quantity, info.iconFileID, earned, cap
            end
        end
        return name, quantity, info.iconFileID
    elseif cost.itemID then
        local name, _, _, _, _, _, _, _, _, icon = C_Item.GetItemInfo(cost.itemID)
        if not S.PublicText(name) then LoadItem("crests", cost.itemID) return end
        local count = C_Item.GetItemCount(cost.itemID, false, false, false)
        if S.Finite(count) then return name, count, icon end
    end
end

------------------------------------------------------------------ values
local FORMAT = {}
local providers = {}
-- provider: Format(binding, config) -> label, value (required); optional
-- Rebind(module, wanted) and Disable() manage what it owns, Sample() reads
-- what Format shows, Prime(module) does so once for an unwanted kind (Sample
-- unless it has its own), Lines(tooltip, button, redraw) adds the detail lines of its
-- tooltip, and delay (seconds) folds a burst of its events into one refresh.
local function Nothing() end

function Sources.Register(kind, provider, events)
    Sources.kinds[kind], FORMAT[kind], providers[kind] = true, provider.Format, provider
    provider.Rebind, provider.Disable, provider.Lines = provider.Rebind or Nothing, provider.Disable or Nothing,
        provider.Lines or Nothing
    provider.Click = provider.Click or Nothing
    provider.Prime = provider.Prime or provider.Sample or Nothing
    for _, event in ipairs(events) do
        EVENTS[event] = EVENTS[event] or {}
        EVENTS[event][kind] = true
    end
end

FORMAT.broker = function(binding)
    local object = Sources.BrokerObject(binding)
    if not object then return binding.broker ~= "" and binding.broker or S.Text("Broker"), NO_VALUE end
    AddIcon(binding, object.icon)
    return Text(object.label) or binding.broker, Text(object.text) or Text(object.value) or NO_VALUE
end

FORMAT.currency = function(binding)
    local info, name, quantity = Currency(binding.currency)
    if not info then return S.Text("Currency"), NO_VALUE end
    AddIcon(binding, info.iconFileID)
    return name, tostring(quantity)
end

FORMAT.itemLevel = function(_, c)
    if not NS.Client.modernEquipment then return S.Text("Item level"), NO_VALUE end
    local overall, equipped = GetAverageItemLevel()
    local value = c.itemLevelEquipped ~= false and equipped or overall
    if not Number(value) then return S.Text("Item level"), NO_VALUE end
    return S.Text("Item level"), string.format("%." .. (c.itemLevelDecimals or 1) .. "f", value)
end

FORMAT.professions = function(binding)
    local first, second = GetProfessions()
    local pieces = binding.pieces
    for i = #pieces, 1, -1 do pieces[i] = nil end
    for _, id in ipairs({ first or false, second or false }) do
        if id then
            local name, texture, rank, maximum = GetProfessionInfo(id)
            if Text(name) and Number(rank) and Number(maximum) then
                pieces[#pieces + 1] = name .. " " .. rank .. "/" .. maximum
                binding.icons[#binding.icons + 1] = Number(texture) or 134400
            end
        end
    end
    return S.Text("Professions"), #pieces > 0 and table.concat(pieces, " / ") or NO_VALUE
end

FORMAT.specialization = function(binding)
    local api = C_SpecializationInfo
    local index = api.GetSpecialization()
    if not Number(index) or index <= 0 then return S.Text("Specialization"), NO_VALUE end
    local _, name, _, texture = api.GetSpecializationInfo(index)
    if not Text(name) then return S.Text("Specialization"), NO_VALUE end
    AddIcon(binding, texture)
    return S.Text("Specialization"), name
end

FORMAT.specLoot = function(binding)
    if NS.Client.isForever then return S.Text("Specialization / loot"), NO_VALUE end
    local _, name = FORMAT.specialization(binding)
    if name == NO_VALUE then return S.Text("Specialization / loot"), NO_VALUE end
    local lootID = GetLootSpecialization()
    local lootName = name
    if Number(lootID) and lootID > 0 then
        local _, selected = GetSpecializationInfoByID(lootID)
        lootName = Text(selected) or NO_VALUE
    end
    return S.Text("Specialization / loot"), S.Text("%s / Loot: %s"):format(name, lootName)
end

FORMAT.audio = function(_, c)
    local value = tonumber(C_CVar.GetCVar(Sources.AUDIO[c.audioChannel or 1]))
    return S.Text("Volume"), Number(value) and math.floor(value * 100 + .5) .. "%" or NO_VALUE
end

FORMAT.hearth = function(binding)
    local item = binding.hearth
    if not item then return S.Text("Hearthstone"), NO_VALUE end
    local name, _, _, _, _, _, _, _, _, texture = C_Item.GetItemInfo(item.id)
    AddIcon(binding, texture)
    name = Text(name)
    if not name then LoadItem("hearth", item.id) end
    return S.Text("Hearthstone"), name or NO_VALUE
end

FORMAT.progress = function()
    local maximum = GetMaxPlayerLevel()
    local level = UnitLevel("player")
    if Number(level) and Number(maximum) and level < maximum then
        local xp, limit = UnitXP("player"), UnitXPMax("player")
        local done = Number(xp) and Number(limit) and limit > 0
        return S.Text("XP"), done and math.floor(xp / limit * 100 + .5) .. "%" or NO_VALUE
    end
    local info = S.ReputationProgress()
    if not info then return S.Text("Reputation"), NO_VALUE end
    -- Nothing left to earn: the standing itself ("Exalted", "Renown 25").
    if info.capped then return info.name, info.label end
    local percent = math.floor(info.current / info.maximum * 100 + .5)
    -- A plain standing shows the percentage alone; renown, friendship ranks
    -- and paragon name their step.
    if info.kind == "standing" then return info.name, percent .. "%" end
    return info.name, STEP_PROGRESS:format(info.label, percent)
end

FORMAT.crests = function(binding, c)
    local pieces = binding.pieces
    for i = #pieces, 1, -1 do pieces[i] = nil end
    for _, cost in ipairs(SeasonSelection(c)) do
        -- Reuse the Suite-owned stage for the tooltip, clearing stale caps on every sample.
        local name, quantity, icon, earned, cap = SeasonValue(cost)
        if cost.name ~= name or cost.quantity ~= quantity or cost.earned ~= earned or cost.cap ~= cap then
            cost.name, cost.quantity, cost.earned, cost.cap = name, quantity, earned, cap
            crestTooltipDirty = true
        end
        if name then
            pieces[#pieces + 1] = cap and quantity .. " (" .. earned .. "/" .. cap .. ")" or tostring(quantity)
            binding.icons[#binding.icons + 1] = Number(icon) or 134400
        end
    end
    return S.Text("Crests"), #pieces > 0 and table.concat(pieces, c.crestSeparator or " / ") or NO_VALUE
end

FORMAT.portals = function()
    return S.Text("Dungeon portals"), S.Text("Open")
end

FORMAT.microMenu = function(binding)
    return nil, binding.caption
end

FORMAT.travel = function()
    return S.Text("Travel cooldowns"), S.Text(NS.Client.isForever and "Hearthstone" or "Hearthstone / portals")
end

-- Label and value of a bound place; its icons land in binding.icons.
function Sources.Format(key, config)
    local binding = Sources.bindings[key]
    if not binding then return end
    local icons = binding.icons
    for i = #icons, 1, -1 do icons[i] = nil end
    binding.pieces = binding.pieces or {}
    return FORMAT[binding.kind](binding, config or owner.config)
end

------------------------------------------------------------------ events
local function RefreshTooltip(kind)
    if kind == "crests" and not crestTooltipDirty then return end
    if kind == "crests" then crestTooltipDirty = nil end
    local button = P.DataTextActions.hovered
    if not (button and button.extra and button.extra.kind == kind and NS.Safety.IsTooltipOwned(button)) then return end
    local shown = GameTooltip:IsShown()
    if not S.Public(shown) or not shown then return end
    P.DataTextActions.Tooltip(button, S.Text(NS.DataTextSources[button.sourceIndex] or ""), true)
end

local function Refresh(kind)
    if not owner or not owner.active then return end
    local sampled
    local provider = providers[kind]
    for key in pairs(owner.activeSources or {}) do
        local binding = Sources.bindings[key]
        if binding and binding.kind == kind then
            if not sampled and provider and provider.Sample then
                provider.Sample()
                sampled = true
            end
            owner:UpdateSource(key, not (provider and provider.Sample))
        end
    end
    if kind == "crests" then RefreshTooltip(kind) end
end

Sources.Refresh = Refresh

local function BrokerChanged(_, name)
    if not owner or not owner.active then return end
    for key in pairs(owner.activeSources or {}) do
        local binding = Sources.bindings[key]
        if binding and binding.kind == "broker" and binding.broker == name then owner:UpdateSource(key, true) end
    end
end

-- SDK publishers share a single repaint job per frame while data bars run.
local changedBrokers, brokerJob = {}, nil
local function FlushBrokers()
    if not owner or not owner.active or owner.paused then return end
    for name in pairs(changedBrokers) do
        changedBrokers[name] = nil
        BrokerChanged(nil, name)
    end
end

function Sources.ExtensionChanged(name)
    if not owner or not owner.active then return end
    changedBrokers[name] = true
    if owner.paused then return end
    if not brokerJob then brokerJob = owner.context:Coalesce(0, FlushBrokers) end
    brokerJob:Request()
end

function Sources.ResumeBrokers(module)
    if module then owner = owner or module end
    if not owner or not owner.active or owner.paused or not next(changedBrokers) then return end
    if not brokerJob then brokerJob = owner.context:Coalesce(0, FlushBrokers) end
    brokerJob:Request()
end

-- A provider with a delay folds a burst of its events (a login's friend
-- updates) into one refresh of its places, a job of the module's context.
local flushes = {}
local function Request(kind)
    local provider = providers[kind]
    if not (provider and provider.delay) then return Refresh(kind) end
    if not owner or not owner.active then return end
    local flush = flushes[kind]
    if not flush then
        flush = function()
            Refresh(kind)
            if kind == "guild" and owner and owner.active then RefreshTooltip(kind) end
        end
        flushes[kind] = flush
    end
    owner.context:Coalesce(provider.delay, flush):Request()
end

-- The detail lines a registered kind adds to its tooltip.
function Sources.AddLines(kind, tooltip, button, redraw)
    local provider = providers[kind]
    if provider then provider.Lines(tooltip, button, redraw) end
end

function Sources.Click(kind, button, mouse)
    local provider = providers[kind]
    if provider then provider.Click(button, mouse) end
end

local function ActiveKind(kind)
    if not owner or not owner.active then return false end
    for key in pairs(owner.activeSources or {}) do
        local binding = Sources.bindings[key]
        if binding and binding.kind == kind then return true end
    end
    return false
end

-- A place of this kind on any enabled bar, shown or not.
local function ConfiguredKind(kind)
    if not owner or not owner.active then return false end
    for _, binding in pairs(Sources.bindings) do
        if binding.kind == kind then return true end
    end
    return false
end

-- Rebind builds this set before event registration. Bag updates need no scan of unrelated places.
local wantedKinds = {}
local function WantsCrestItems()
    if not wantedKinds.crests or not owner or not owner.active or owner.config.crestMode == CREST.SELECTED then return false end
    for _, cost in ipairs(SeasonSelection(owner.config)) do
        if cost.itemID then return true end
    end
    return false
end

function Sources.Changed(_, event, ...)
    if event == "ITEM_UPGRADE_MASTER_SET_ITEM" then
        local previous = WantsCrestItems()
        Sources.ObserveSeasonCosts()
        -- Native metadata can first introduce/remove item stages after login.
        -- Reuse the owner's source/event reconciliation only on that transition.
        if previous ~= WantsCrestItems() and owner then
            owner:Rebind()
            RefreshTooltip("crests")
            return -- Rebind already sampled and painted the active places.
        end
    end
    local kinds = EVENTS[event]
    if kinds then
        for kind in pairs(kinds) do
            local provider = providers[kind]
            if not provider or not provider.Event or (ActiveKind(kind) or event == "TIME_PLAYED_MSG" and provider.pending)
                and provider.Event(event, ...) ~= false then
                Request(kind)
            end
        end
    end
    if event == "BAG_UPDATE_DELAYED" and WantsCrestItems() then Refresh("crests") end
    if event == "BAG_UPDATE_DELAYED" or event == "TOYS_UPDATED" then Sources.HearthsMayHaveChanged() end
end

function Sources.WantedEvents(active, wanted)
    local played = providers.timePlayed
    if played and played.pending then wanted.TIME_PLAYED_MSG = true end
    if WantsCrestItems() then wanted.BAG_UPDATE_DELAYED = true end
    -- The season's upgrade stages exist only while an item sits in Blizzard's
    -- upgrade frame: every configured Crests place observes them, also one
    -- on a bar that is hidden or not hovered at that moment.
    if ConfiguredKind("crests") then wanted.ITEM_UPGRADE_MASTER_SET_ITEM = true end
    if ConfiguredKind("hearth") then
        wanted.BAG_UPDATE_DELAYED, wanted.TOYS_UPDATED = true, true
    end
    for key in pairs(active) do
        local binding = Sources.bindings[key]
        if binding then
            for event, kinds in pairs(EVENTS) do
                if kinds[binding.kind] then wanted[event] = true end
            end
        end
    end
end

-- Called only after the complete bar/slot rebuild; hidden configured slots
-- remain bound so their visibility changes can reactivate them.
function Sources.Prune(module, configured, sources)
    for key, binding in pairs(Sources.bindings) do
        if not configured[key] or binding.button.extra ~= binding or binding.button.source ~= key then
            local button = binding.button
            if button.extra == binding then button.extra = nil end
            if button.source == key then button.source = nil end
            binding.button = nil
            Sources.bindings[key] = nil
            module.values[key], module.due[key] = nil, nil
            if sources then sources[key] = nil end
        end
    end
end

local configuredSources = {}
function Sources.PruneConfigured(module, sources)
    for key in pairs(configuredSources) do configuredSources[key] = nil end
    for _, bar in pairs(module.bars) do
        if module.config[bar.enabledKey] then
            for slot = 1, #bar.slots do
                local key = bar.slots[slot].source
                if key then configuredSources[key] = true end
            end
        end
    end
    Sources.Prune(module, configuredSources, sources)
end

-- One read for the places of a hidden bar. The kind counts as unsampled: its next activation reads again.
function Sources.Prime(module, kind)
    local provider = providers[kind]
    if provider and not provider.sampled then provider.Prime(module) end
end

function Sources.Rebind(module, resample)
    owner = module
    for kind in pairs(wantedKinds) do wantedKinds[kind] = nil end
    for key in pairs(module.activeSources or {}) do
        local binding = Sources.bindings[key]
        if binding then wantedKinds[binding.kind] = true end
    end
    if pendingLoads > 0 then
        if not wantedKinds.hearth then StopItemLoads(module, itemLoads.hearth) end
        if not wantedKinds.crests then StopItemLoads(module, itemLoads.crests) end
    end
    local played = providers.timePlayed
    if played and played.pending and not wantedKinds.timePlayed and not ConfiguredKind("timePlayed") then played.Disable() end
    if module.config.crestMode ~= CREST.SELECTED
        and (wantedKinds.crests and not Sources.seasonCosts or resample and ConfiguredKind("crests")) then
        Sources.ObserveSeasonCosts()
    end
    if wantedKinds.crests then SeasonSelection(module.config) end
    for kind, provider in pairs(providers) do
        if provider.Sample and wantedKinds[kind] and (not provider.sampled or resample) then
            provider.Sample()
        end
        provider.sampled = wantedKinds[kind] == true
        provider.Rebind(module, wantedKinds[kind] == true)
    end
    local lib = Broker()
    if wantedKinds.broker and lib and not Sources.brokerRegistered then
        lib.RegisterCallback(Sources, "LibDataBroker_AttributeChanged", BrokerChanged)
        lib.RegisterCallback(Sources, "LibDataBroker_DataObjectCreated", BrokerChanged)
        Sources.brokerRegistered = true
    elseif not wantedKinds.broker and lib and Sources.brokerRegistered then
        lib.UnregisterAllCallbacks(Sources)
        Sources.brokerRegistered = nil
    end
    local active = module.activeSources
    if module.config.showTokenPrice and NS.Client.modernEquipment
        and (active.gold or active.sessionGold or active.todayGold) and not Sources.tokenQueried then
        -- The price arrives with TOKEN_MARKET_PRICE_UPDATED; tooltips read it then.
        if C_WowTokenPublic.GetCommerceSystemStatus() then
            C_WowTokenPublic.UpdateMarketPrice()
            Sources.tokenQueried = true
        end
    end
end

------------------------------------------------------------------ hearthstones
-- The configured Hearthstone IDs, parsed once per setting text, and which of
-- them the player owned (as an item or a toy) when the places last chose.
local HEARTH_CHOICES = 100
local hearthText, hearthIDs, hearthOwned, hearthToys = nil, {}, {}, {}

local function HearthIDs()
    local text = owner.config.hearthItems or "6948"
    if text == hearthText then return hearthIDs end
    hearthText = text
    for i = #hearthIDs, 1, -1 do hearthIDs[i], hearthOwned[i], hearthToys[i] = nil, nil, nil end
    for value in text:gmatch("%d+") do hearthIDs[#hearthIDs + 1] = tonumber(value) end
    return hearthIDs
end

-- Reads which configured Hearthstones the player owns; true when that
-- differs from the last read.
local function ReadHearths()
    local ids, changed = HearthIDs(), false
    for i = 1, #ids do
        local id = ids[i]
        local toy = PlayerHasToy(id) == true
        local count = C_Item.GetItemCount(id, false, false, false)
        local owned = toy or Number(count) and count > 0 or false
        if hearthOwned[i] ~= owned or hearthToys[i] ~= toy then
            hearthOwned[i], hearthToys[i], changed = owned, toy, true
        end
    end
    return changed
end

local function HearthChoices()
    local choices = {}
    for i = 1, #hearthIDs do
        if hearthOwned[i] then choices[#choices + 1] = { id = hearthIDs[i], toy = hearthToys[i] } end
        if #choices == HEARTH_CHOICES then break end
    end
    return choices
end

-- The travel popup uses the same choices as the Hearthstone place.
function Sources.OwnedHearths()
    ReadHearths()
    return HearthChoices()
end

-- Chooses the Hearthstone each Hearthstone place uses next (data only;
-- Actions.lua hands it to the secure button out of combat). Every configured
-- place chooses, also one on a hidden or not yet hovered Mouseover bar:
-- showing it only rebinds. DataTexts checks ownership again after combat.
local function ApplyHearthChoices()
    local choices = HearthChoices()
    for _, binding in pairs(Sources.bindings) do
        if binding.kind == "hearth" and binding.button.extra == binding then
            local pick = owner.config.randomHearth and #choices > 1 and math.random(#choices) or 1
            binding.hearth = choices[pick]
        end
    end
    Refresh("hearth")
    P.DataTextActions.Refresh()
    return true -- The controller need not rebind the same overlay twice.
end

-- A reload in combat passes the module: its places choose before the first Rebind names the owner.
function Sources.PrepareHearths(module)
    owner = owner or module
    if not ConfiguredKind("hearth") or NS.IsCombatLocked() then return end
    ReadHearths()
    return ApplyHearthChoices()
end

-- Bag and toy updates choose again only when the owned Hearthstones changed:
-- a random variant stays until it is used (Actions.lua OverlayPostClick) or
-- lost, and unrelated loot builds nothing. Data events are paused in combat.
function Sources.HearthsMayHaveChanged()
    if not ConfiguredKind("hearth") or NS.IsCombatLocked() then return end
    if ReadHearths() then ApplyHearthChoices() end
end

------------------------------------------------------------------ icons
function Sources.IconWidth(button)
    local binding = button.extra
    local count = binding and math.min(#binding.icons, 32) or 0
    return count > 0 and count * ICON_SIZE + (count - 1) * ICON_GAP + ICON_TEXT_GAP or 0
end

local function IconTexture(button, index)
    local icons = button.dataIcons
    if not icons then
        icons = {}
        button.dataIcons = icons
    end
    local icon = icons[index]
    if not icon then
        icon = S.CreateTexture(button, nil, "ARTWORK")
        icon:SetSize(ICON_SIZE, ICON_SIZE)
        icons[index] = icon
    end
    return icon
end

-- The icons of a place left of its text. Textures change only with their
-- file, anchors only with the icon count or padding, or after a relayout
-- (Geometry.lua anchored the label anew).
function Sources.Paint(button, relayout)
    local binding = button.extra
    local count = binding and math.min(#binding.icons, 32) or 0
    local shown = button.iconCount or 0
    if count == 0 and shown == 0 then return end
    for i = 1, count do
        local icon = IconTexture(button, i)
        local texture = binding.icons[i]
        if relayout or icon.file ~= texture then
            icon:SetTexture(texture)
            icon:SetVertexColor(binding.iconR, binding.iconG, binding.iconB, 1)
            icon.file = texture
        end
        icon:Show()
    end
    for i = count + 1, shown do button.dataIcons[i]:Hide() end
    local padding = binding and binding.padding or 0
    if count > 0 and (relayout or count ~= shown or button.iconPadding ~= padding) then
        local previous
        for i = 1, count do
            local icon = button.dataIcons[i]
            icon:ClearAllPoints()
            if previous then
                icon:SetPoint("LEFT", previous, "RIGHT", ICON_GAP, 0)
            else
                icon:SetPoint("LEFT", button, "LEFT", padding, 0)
            end
            previous = icon
        end
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", previous, "RIGHT", ICON_TEXT_GAP, 0)
        button.label:SetPoint("RIGHT", button, "RIGHT", -padding, 0)
    elseif count == 0 and shown > 0 and not relayout and button.labelInset then
        -- Icons disappeared: the label goes back to its layout inset.
        button.label:ClearAllPoints()
        button.label:SetPoint("LEFT", button, "LEFT", button.labelInset, 0)
        button.label:SetPoint("RIGHT", button, "RIGHT", -button.labelInset, 0)
    end
    button.iconCount, button.iconPadding = count, padding
end

function Sources.Disable(pausing)
    if brokerJob then brokerJob:Cancel() brokerJob = nil end
    if not pausing then
        for name in pairs(changedBrokers) do changedBrokers[name] = nil end
    end
    for _, provider in pairs(providers) do
        provider.sampled = nil
        provider.Disable()
    end
    if broker and Sources.brokerRegistered then broker.UnregisterAllCallbacks(Sources) end
    Sources.brokerRegistered = nil
    StopItemLoads(owner, itemLoads.hearth, true)
    StopItemLoads(owner, itemLoads.crests, true)
    if not pausing then owner = nil end
end
