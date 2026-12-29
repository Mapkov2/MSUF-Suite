local root = assert(arg[1], "Suite root required")
local path = root .. "/MSUF_Suite_CharacterPanel/"
local function Load(file, ns)
    assert(loadfile(path .. file .. ".lua"))("MSUF_Suite_CharacterPanel", ns)
end

local secret = newproxy()
local hooks, units = {}, { player = "P", target = "A" }
local locked, pad, disabled = false, false, false
local context = { targetCombat = false, inspectEvents = {}, nativeHides = 0, names = {} }
function UnitAffectingCombat(unit)
    if unit == "target" then return context.targetCombat end
    return locked
end
local requests, nativeToggles, gearReads = 0, 0, 0
local snapshotReads, missingLinks = 0, false
local appearancePaints = 0
local openSounds, tabSounds = 0, 0
local screenFits, cancelledGestures = 0, 0
local lastSlot, lastTab, lastKind, lastUnit, lastGroup, actions
local usedSlot, pickedSlot, modifiedClick, linkedItem
local nativeHardware, nativeSlots, nativeModel, nativePanes, gearProxy
local groupReads = 0
local setReads, setUses = 0, 0
local inspectAllowed, currentSet, setMenu, equippedSet
local equipmentSets = {}
function equipmentSets.FindMenu(menu, text)
    for _, entry in ipairs(menu) do
        if entry.text == text then return entry end
    end
    error("menu missing: " .. text)
end

function equipmentSets.Menu(list)
    return {
        CreateTitle = function(_, title) list[#list + 1] = { text = title } end,
        CreateButton = function(_, text, pick, data)
            local children = {}
            list[#list + 1] = { text = text, pick = pick, data = data, children = children }
            return equipmentSets.Menu(children)
        end,
        CreateRadio = function(_, text, selected, pick, data)
            local entry = { text = text, selected = selected, pick = pick, data = data }
            function entry:SetEnabled(enabled) self.enabled = enabled end
            list[#list + 1] = entry
            return entry
        end,
        CreateCheckbox = function(_, text, selected, pick, data)
            list[#list + 1] = { text = text, selected = selected, pick = pick, data = data }
        end,
    }
end
local itemWorn = true
local frames = {}
local externalKeys, otherKeys, overrideKeys, bindingOwner, bindingWrites
UIParent, UISpecialFrames = { GetEffectiveScale = function() return 2 end }, {}
C_GameRules = { IsGameRuleActive = function() return disabled end }
Enum = { PowerType = { Mana = 0 }, GameRule = { CharacterPanelDisabled = 1 }, AddOnRestrictionState = { Inactive = 0, Activating = 1 } }
SOUNDKIT = { IG_CHARACTER_INFO_OPEN = 839, IG_CHARACTER_INFO_TAB = 841 }
function PlaySound(kit)
    if kit == SOUNDKIT.IG_CHARACTER_INFO_TAB then
        tabSounds = tabSounds + 1
    else
        assert(kit == SOUNDKIT.IG_CHARACTER_INFO_OPEN, "incorrect character window sound")
        openSounds = openSounds + 1
    end
end
C_CurrencyInfo = { GetCurrencyListSize = function() return 2 end }
C_EquipmentSet = {
    CanUseEquipmentSets = function() return not equipmentSets.unavailable end,
    EquipmentSetContainsLockedItems = function() return equipmentSets.lockedItem == true end,
    GetEquipmentSetIDs = function()
        setReads = setReads + 1
        local ids = { secret }
        for id = 0, 2 do if equipmentSets.sets[id] then ids[#ids + 1] = id end end
        return ids
    end,
    GetEquipmentSetInfo = function(id)
        local set = equipmentSets.sets[id]
        if set then return set.name, set.icon, id, id == currentSet, 0, 0, 0, set.missing end
    end,
    GetEquipmentSetID = function(name)
        for id, set in pairs(equipmentSets.sets) do if set.name == name then return id end end
    end,
    GetNumEquipmentSets = function() return #equipmentSets.sets + 1 end,
    GetEquipmentSetAssignedSpec = function(id) return equipmentSets.sets[id].spec end,
    AssignSpecToEquipmentSet = function(id, index) equipmentSets.sets[id].spec = index end,
    UnassignEquipmentSetSpec = function(id) equipmentSets.sets[id].spec = nil end,
    GetIgnoredSlots = function(id) return equipmentSets.sets[id].slots end,
    IsSlotIgnoredForSave = function(slot) return equipmentSets.ignoredSlots[slot] end,
    IgnoreSlotForSave = function(slot) equipmentSets.ignoredSlots[slot] = true end,
    UnignoreSlotForSave = function(slot) equipmentSets.ignoredSlots[slot] = false end,
    CreateEquipmentSet = function(name, icon)
        assert(not locked and not equipmentSets.sets[2] and not equipmentSets.ignoredSlots[1], "create leaked combat or Blizzard's ignore mask")
        equipmentSets.sets[2] = { name = name, icon = tonumber(icon), slots = {} }
    end,
    SaveEquipmentSet = function(id)
        assert(not locked)
        equipmentSets.sets[id].saved = true
        equipmentSets.sets[id].slots = { [1] = equipmentSets.ignoredSlots[1], [2] = equipmentSets.ignoredSlots[2] }
        if equipmentSets.clearSaveMask then wipe(equipmentSets.ignoredSlots) end
    end,
    ModifyEquipmentSet = function(id, name, icon)
        equipmentSets.sets[id].name, equipmentSets.sets[id].icon = name, tonumber(icon)
    end,
    DeleteEquipmentSet = function(id)
        assert(not locked)
        equipmentSets.sets[id] = nil
    end,
    PickupEquipmentSet = function(id) equipmentSets.setCursor = id end,
}
function CursorHasItem() return false end
function GetInventoryItemsForSlot() end
EQUIPMENTFLYOUT_FIRST_SPECIAL_LOCATION = 0xFFFFFFFD
function GetCursorInfo()
    if equipmentSets.setCursor ~= nil then return "equipmentset", equipmentSets.setCursor end
end
function GetNumSpecGroups() return equipmentSets.specGroups end
function GetInventoryItemTexture(_, slot) if slot == 1 then return 135001 end end
function EquipmentManager_EquipSet(id)
    assert(not locked, "equipment sets bypassed the combat gate")
    equippedSet, currentSet, setUses = id, id, setUses + 1
end
C_EquipmentSet.UseEquipmentSet = EquipmentManager_EquipSet
function UnitCastingInfo() return equipmentSets.casting end
function CanInspect() return inspectAllowed end
function GetInventoryItemDurability(slot)
    if slot == 2 then return itemWorn and 1000 or 1001, 1001 end
end
function wipe(values) for key in pairs(values) do values[key] = nil end end
function UnitGUID(unit) return units[unit] end
function UnitClass() return "Priest" end
function UnitLevel() return 22 end
function UnitSex() return 2 end
function UnitName(unit)
    if unit == "target" and rawequal(units.target, secret) then return secret end
    if context.names[unit] then return unpack(context.names[unit], 1, 2) end
    return unit
end
Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }
C_KeyBindings = { GetBindingContextForAction = function(command)
    assert(externalKeys[command], "Suite read an unrelated binding: " .. command)
    return 1
end }
function GetBindingKey(command, _, context)
    assert(context == 1)
    return unpack(assert(externalKeys[command]))
end
function GetBindingAction(key, checkOverride, context)
    assert(context == 1)
    if checkOverride and (otherKeys[key] or overrideKeys[key]) then return otherKeys[key] or overrideKeys[key] end
    for command, keys in pairs(externalKeys) do
        for _, candidate in ipairs(keys) do if key == candidate then return command end end
    end
    return ""
end
local function RunBindingSnippet(frame, snippet)
    local chunk = assert(loadstring(snippet))
    setfenv(chunk, { self = frame })
    chunk()
end
local function SetBindingState(state)
    local owner = assert(bindingOwner)
    assert(owner.driver)
    owner.state = state
    RunBindingSnippet(owner, owner:GetAttribute("_onstate-characterkeys"))
end
function SecureHandlerExecute(frame, snippet)
    assert(frame == bindingOwner and not locked, "override mutated insecurely in combat")
    bindingWrites = bindingWrites + 1
    RunBindingSnippet(frame, snippet)
end
function RegisterStateDriver(frame, state, condition)
    if frame == bindingOwner then
        assert(state == "characterkeys" and condition == "[combat][petbattle][vehicleui] native; suite" and not locked)
        frame.driver = true
        SetBindingState("suite")
        return
    end
    assert(frame == gearProxy and state == "visibility" and condition == "[combat] hide",
        "native click proxy lost the combat visibility driver")
end
function UnregisterStateDriver(frame, state)
    assert(frame == bindingOwner and state == "characterkeys" and not locked)
    frame.driver = nil
end
function IsModifiedClick(kind) return kind == modifiedClick end
function HandleModifiedItemClick(link) linkedItem = link end
function ToggleCharacter(pane, onlyShow)
    local subframe = nativePanes[pane]
    if disabled or not subframe then return end
    nativeToggles = nativeToggles + 1
    local visible = CharacterFrame:IsShown()
    if visible and subframe:IsShown() then
        if not onlyShow then CharacterFrame:Hide() end
        return
    end
    CharacterFrame:ShowSubFrame(pane)
    if not visible then
        CharacterFrame:Show()
        PlaySound(SOUNDKIT.IG_CHARACTER_INFO_OPEN)
    end
    CharacterFrame.stockWidth = 338 -- Blizzard RefreshDisplay runs after toggling.
end
function PickupInventoryItem(slot)
    assert(nativeHardware and PaperDollFrame:IsVisible(), "Suite attempted to pick up a native inventory slot")
    pickedSlot = slot
end
function UseInventoryItem(slot)
    assert(nativeHardware and PaperDollFrame:IsVisible(), "Suite attempted to use a native inventory slot")
    usedSlot = slot
end
function HideUIPanel(frame)
    assert(not locked, "Suite tried to dismiss Blizzard Inspect in combat")
    assert(frame ~= CharacterFrame, "Suite attempted to hide the native player window")
    context.nativeHides = context.nativeHides + 1
    frame:Hide()
    frame.unit = nil
end
function hooksecurefunc(target, method, callback)
    if target == "ToggleCharacter" then
        local original = ToggleCharacter
        ToggleCharacter = function(...)
            original(...)
            method(...)
        end
    elseif target == CharacterFrame then
        local original = assert(target[method])
        target[method] = function(...)
            original(...)
            callback(...)
        end
    else
        hooks[target] = method
    end
end
local function CreateFrame(_, name, parent, template)
    local scripts = {}
    local frame = {
        scripts = scripts,
        GetName = function() return name end,
        SetScript = function(_, key, value) scripts[key] = value end,
        HookScript = function(_, key, value)
            local old = scripts[key]
            scripts[key] = function(...)
                if old then old(...) end
                value(...)
            end
        end,
        IsShown = function(self) return self.shown == true end,
        IsVisible = function(self) return self:IsShown() and (not parent or parent:IsVisible()) end,
        Show = function(self)
            if self.shown then return end
            self.shown = true
            if scripts.OnShow then scripts.OnShow(self) end
        end,
        Hide = function(self)
            if not self.shown then return end
            self.shown = false
            if scripts.OnHide and (not parent or parent:IsVisible()) then scripts.OnHide(self) end
        end,
    }
    if template == "SecureActionButtonTemplate" then
        assert(not locked and parent == UIParent, "click proxy was created under protected UI or in combat")
        gearProxy = frame
        local attributes = {}
        frame.SetAttribute = function(_, key, value) assert(not locked) attributes[key] = value end
        frame.GetAttribute = function(_, key) return attributes[key] end
        frame.ClearAllPoints = function() assert(not locked) end
        frame.SetPoint = function(self, ...) assert(not locked) self.point = { ... } end
        frame.SetSize = function(self, width, height) self.width, self.height = width, height end
        frame.SetFrameStrata = function() end
        frame.SetFrameLevel = function() end
        frame.RegisterForClicks = function(_, button) assert(button == "LeftButtonUp") end
    elseif template == "SecureHandlerStateTemplate" then
        assert(not locked and parent == UIParent and not bindingOwner)
        bindingOwner = frame
        local attrs = {}
        frame.SetAttribute = function(_, key, value)
            assert(not locked)
            attrs[key] = value
            if key == "state-characterkeys" then frame.state = value end
        end
        frame.GetAttribute = function(_, key)
            if key == "state-characterkeys" then return frame.state end
            return attrs[key]
        end
        frame.ClearBindings = function() wipe(overrideKeys) end
        frame.SetBinding = function(_, priority, key, command)
            assert(priority == false)
            overrideKeys[key] = command
        end
        frame.RegisterEvent = function(_, event) frame.event = event end
        frame.UnregisterEvent = function() frame.event = nil end
    end
    frames[#frames + 1] = frame
    return frame
end
local callbacks, jobs, timers, tickers = {}, {}, {}, {}
context.timers = timers
local skinAcquires = 0
function context:Skin() skinAcquires = skinAcquires + 1 end
function context:Event(event, fn, _, unit)
    if event == "UNIT_AURA" then
        assert(unit == "target" or unit == "player" and context.ownSpeed, "mount aura subscription was not unit-filtered")
    end
    callbacks[event] = type(fn) == "table" and function() fn:Request() end or fn
end
function context:RemoveEvent(event) callbacks[event] = nil end
function context:After(delay, fn) timers[fn] = delay end
function context:CurrencyTimeout()
    for fn, delay in pairs(timers) do if delay == 8 then return fn end end
end
function context:Ticker(interval, fn)
    assert(interval == 0.25 and not next(tickers), "mounted speed started a duplicate or hot ticker")
    tickers[fn] = true
end
function context:Cancel(fn) timers[fn], tickers[fn] = nil, nil end
local function Tick()
    local fn = assert(next(tickers), "mounted speed did not start a ticker")
    fn()
end
function context:Coalesce(_, fn)
    local job = {
        Request = function(self) self.pending = true end,
        Clear = function(self) self.pending = nil end,
    }
    jobs[fn] = job
    return job
end
local function Flush(only)
    for fn, job in pairs(jobs) do
        if job.pending and (not only or job == only) then job.pending = nil fn() end
    end
end
function context:EndCombat()
    self.fighting = false
    for key, job in pairs(self.pendingCombat) do
        self.pendingCombat[key] = nil
        job()
    end
end
local function Event(module, event, ...)
    if event == "PLAYER_REGEN_ENABLED" and context.afterCombat then
        local job = context.afterCombat
        context.afterCombat = nil
        job()
    end
    if context.inspectEvents[event] then context.inspectEvents[event](module, event, ...) end
    if callbacks[event] then callbacks[event](module, event, ...) end
end
local function Press(key)
    local pane = key == "C" and "PaperDollFrame" or key == "U" and "ReputationFrame" or key
    ToggleCharacter(pane)
    Flush()
end

local function NativeSlot(slot, event)
    local frame = nativeSlots[slot]
    nativeHardware = true
    frame.scripts[event](frame)
    nativeHardware = nil
end
local function RequestInspect(unit)
    requests = requests + 1
    InspectFrame.unit, InspectFrame.shown = unit, false
    hooks.InspectFrame_Show(unit)
end
function InspectUnit(unit) InspectFrame_Show(unit) end
local function EmptyGear()
    local head = { slot = 1, label = "Head", link = "item:1", audit = { missingEnchant = true } }
    local chest = { slot = 2, label = "Chest", link = "item:2", audit = { emptySockets = 2 } }
    local rows = { head, chest }
    return { bySlot = rows, rows = rows, left = rows, right = {}, weapons = {}, pending = {} }
end

local function CheckInspectItems(ns)
    local previousReader = MSUFSuite.Skin.EquipmentReader
    local oldTexture, oldID, oldLink = GetInventoryItemTexture, GetInventoryItemID, GetInventoryItemLink
    local oldItems, oldTooltips, oldTypes = C_Item, C_TooltipInfo, Enum.TooltipDataLineType
    local public = ns.Public
    local reader = assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/EquipmentInfo.lua"))("MSUF_Suite_Skin", {
        Client = ns.Host.Client, Safety = { Public = public }, L = {},
        AdapterKit = {
            PublicValue = function(value) if public(value) then return value end end,
            ReadValues = function(fn, ...) return fn(...) end,
        },
    })
    local loaded, loads = false, 0
    GetInventoryItemTexture = function(_, slot) if slot == 1 then return secret end end
    GetInventoryItemLink = function(_, slot)
        if slot == 1 then return loaded and "item:123:0:" or secret end
    end
    GetInventoryItemID = function(_, slot) if slot == 1 then return 123 end end
    C_Item = {
        RequestLoadItemDataByID = function(id) assert(id == 123) loads = loads + 1 end,
        GetItemInfo = function() return "Recovered", nil, 2, nil, nil, nil, nil, nil, nil, 333 end,
        GetDetailedItemLevelInfo = function() return 27 end, GetItemNumSockets = function() return 0 end,
        GetItemUpgradeInfo = function() end, GetItemStats = function() end,
    }
    Enum.TooltipDataLineType = {}
    C_TooltipInfo = { GetInventoryItem = function() return { lines = {} } end }
    local gear = EmptyGear()
    ns.Gear.Read(reader, gear, "target", "A", 22)
    ns.Gear.Read(reader, gear, "target", "A", 22)
    assert(gear.missingLinks and gear.rows[1].name == "Loading item…" and gear.rows[2].name == "Empty slot",
        "a hidden item was reported as an empty slot")
    assert(loads == 1 and gear.pending[123], "the public ID of a hidden item was not requested exactly once")
    loaded = true
    ns.Gear.Read(reader, gear, "target", "A", 22)
    assert(not gear.missingLinks and gear.rows[1].name == "Recovered" and gear.rows[1].icon == 333 and gear.visibleAverage == 27,
        "public item data did not fill the hidden slot")
    local player, reads, summaries, clears = EmptyGear(), 0, 0, 0
    local clear = reader.ClearPending
    reader.ClearPending = function(...) clears = clears + 1 return clear(...) end
    local rawRead, rawSummary = reader.Read, reader.Summarize
    reader.Read = function(...) reads = reads + 1 return rawRead(...) end
    reader.Summarize = function(...) summaries = summaries + 1 return rawSummary(...) end
    local link, texture = "item:123:0:", 333
    GetInventoryItemLink = function(_, slot) if slot == 1 then return link end end
    GetInventoryItemTexture = function(_, slot) if slot == 1 then return texture end end
    local function Reopen(id, level)
        ns.Gear.Close(reader, player)
        ns.Gear.Read(reader, player, "player", id or "B", level or 22)
    end
    Reopen()
    Reopen()
    assert(clears == 0 and reads == 2 and summaries == 2 and player.visibleAverage == 27, "stable player gear repeated its audit on reopen")
    texture = 444
    Reopen()
    assert(player.rows[1].icon == 444, "changed slot texture was missed")
    link = "item:123:4321:99:"
    Reopen()
    assert(player.rows[1].audit.enchantID == 4321, "a changed item link reused the previous audit")
    reader.Invalidate(player.rows[1].audit)
    local before = reads
    Reopen()
    assert(reads > before and player.rows[1].audit.settled, "unresolved audit was reused")
    before = reads
    Reopen("B", 23)
    assert(reads > before, "level-dependent player checks were skipped")
    Reopen("C", 23)
    assert(player.rows[1].audit.identity == "C", "gear was reused for a different identity")
    link, texture = secret, secret
    Reopen("C", 23)
    assert(player.missingLinks and not player.rows[1].link, "private equipment leaked its old link")
    player.rows[1].pendingItemID = 123
    player.pending[123] = nil -- previously failed load
    ns.Gear.Close(reader, player)
    assert(not player.rows[1].pendingItemID and clears == 1, "an unresolved slot retained an old item request")
    local equipment = { read = ns.Gear.Read, reader = reader, items = C_Item, tooltips = C_TooltipInfo }
    MSUFSuite.Skin.EquipmentReader = previousReader
    GetInventoryItemTexture, GetInventoryItemID, GetInventoryItemLink = oldTexture, oldID, oldLink
    C_Item, C_TooltipInfo, Enum.TooltipDataLineType = oldItems, oldTooltips, oldTypes
    return equipment
end

local function TrackInspectOpening(skin, frame)
    local function Ignore() end
    local events = { SetScript = Ignore, RegisterEvent = Ignore, UnregisterEvent = Ignore }
    skin.Client, skin.PublicAPI = MSUFSuite.Client, {}
    assert(loadfile(root .. "/MSUF_Suite_Skin/Core/Registry.lua"))("MSUF_Suite_Skin", skin)
    skin.Motion = { WindowEnabled = function() return true end }
    skin.Theme = { GetWindowAnimationMode = function() return "normal" end }
    local motion = assert(loadfile(root .. "/MSUF_Suite_Skin/Rendering/ContentMotion.lua"))
    setfenv(motion, setmetatable({ CreateFrame = function() return events end }, { __index = _G }))
    motion("MSUF_Suite_Skin", skin)
    local alpha = { SetDuration = Ignore, SetSmoothing = Ignore }
    function alpha:SetFromAlpha(value) self.first = value end
    function alpha:SetToAlpha(value) self.last = value end
    function frame:CreateAnimationGroup()
        return {
            SetScript = Ignore, CreateAnimation = function() return alpha end,
            Play = function() self.opening = math.max(alpha.first, alpha.last) > 0 end,
            Stop = function() self.opening = nil end,
            IsPlaying = function() return self.opening end,
        }
    end
    assert(skin.ContentMotion.Watch(frame, "blizzardWindows", true))
end

-- Exercise real alpha ownership and the input path on the native inspect tree.
local function SetupInspect()
    local skin = { Skin = {} }
    MSUFSuite.Client.hasSecrets = true
    MSUFSuite.IsSecret = function(v) return v == secret end
    MSUFSuite.Safety.CanAccessFrame = function(frame) return not frame.forbidden end
    skin.SuiteCore = function() return skin end
    skin.IsCombatLocked = function() return locked end
    skin.WindowFocus = { Present = function(frame, surface) frame.presentation = surface end }
    skin.CombatGate = {
        RunOrDefer = function(_, job) if locked then context.afterCombat = job else job() end end,
        Cancel = function() context.afterCombat = nil end,
    }
    MSUFSuite.AppearancePrimitives = skin
    for _, file in ipairs({ "Safety", "Cosmetics" }) do
        assert(loadfile(root .. "/MSUF_Suite/Appearance/" .. file .. ".lua"))("MSUF_Suite", MSUFSuite)
    end
    assert(loadfile(root .. "/MSUF_Suite_Skin/Adapters/GearGeometry.lua"))("MSUF_Suite_Skin", skin)
    MSUFSuite.Skin.CharacterGeometry.PresentInspect = skin.Skin.CharacterGeometry.PresentInspect
    local function Node(parent, click, motion, wheel)
        local frame = CreateFrame("Frame", nil, parent)
        frame.alpha, frame.click, frame.motion, frame.wheel = 1, click, motion, wheel
        function frame:IsProtected() return self.protected or false end
        function frame:IsForbidden() return self.forbidden or false end
        function frame:GetChildren() if self.child then return self.child end end
        function frame:GetAlpha() return self.alpha end
        -- Alpha is cosmetic even on a protected frame. Its mouse flags are protected.
        function frame:SetAlpha(value) assert(not self.forbidden) self.alpha = value end
        function frame:IsIgnoringParentAlpha() return self.independent == true end
        function frame:IsMouseClickEnabled() return self.click end
        function frame:IsMouseMotionEnabled() return self.motion end
        function frame:IsMouseWheelEnabled() return self.wheel end
        function frame:SetMouseClickEnabled(value) assert(not self.protected) self.click = value end
        function frame:SetMouseMotionEnabled(value) assert(not self.protected) self.motion = value end
        function frame:EnableMouseWheel(value) assert(not self.protected) self.wheel = value end
        if parent then parent.child = frame frame:Show() end
        return frame
    end
    InspectFrame = Node(nil, true, true, false)
    InspectFrame.alpha = .8
    InspectFrame:SetScript("OnHide", function(self) self.unit = nil end)
    local paper = Node(InspectFrame, false, false, false)
    -- The PlayerModel can render even when the parent UI has zero opacity.
    InspectModelFrame = Node(paper, false, false, true)
    InspectModelFrame.alpha, InspectModelFrame.modelAlpha = .85, .65
    function InspectModelFrame:GetModelAlpha() assert(not self.forbidden) return self.modelAlpha end
    function InspectModelFrame:SetModelAlpha(value)
        assert(not self.forbidden and type(value) == "number")
        self.modelAlpha = value
    end
    local panel = Node(paper, false, true, true)
    function paper:GetChildren() return self.child, InspectModelFrame end
    local slot = Node(panel, true, false, false)
    slot.independent = true
    TrackInspectOpening(skin, InspectFrame)
    function context.CheckCustom(runtime)
        assert(runtime.kind == "inspect" and runtime.view.frame:IsShown(), "custom Inspect missing")
        assert(InspectFrame:IsShown() and InspectFrame.unit == "target", "lost the native inspect cache")
        assert(InspectFrame.alpha == 0 and not InspectFrame.opening and slot.alpha == 0,
            "native Inspect, equipment list or independent child visible behind custom Inspect")
        assert(InspectModelFrame.modelAlpha == 0 and InspectModelFrame.alpha == 0,
            "Blizzard's 3D model still renders beside custom Inspect")
        assert(InspectFrame.click == (InspectFrame.protected == true) and InspectFrame.motion == InspectFrame.click
            and not panel.motion and not panel.wheel and slot.click == (slot.protected == true),
            "Inspect changed protected input or retained accessible mouse controls")
        assert(InspectFrame.presentation == runtime.view.frame, "native focus outline remained")
    end
    function context.CheckRestored()
        assert(InspectFrame.alpha == .8 and slot.alpha == 1 and not InspectFrame.presentation, "native Inspect opacity or outline leaked")
        assert(InspectModelFrame.alpha == .85 and InspectModelFrame.modelAlpha == .65 and InspectModelFrame.wheel,
            "Blizzard Inspect lost its model opacity or mouse controls")
        assert(InspectFrame.click and InspectFrame.motion and not panel.click and panel.motion and panel.wheel and slot.click and not slot.motion,
            "native Inspect mouse settings changed")
    end
end

local function Run(forever)
    context.pendingCombat = {}
    local runtime, controller
    local decimalSeparator = forever and "," or "."
    DECIMAL_SEPERATOR = decimalSeparator
    externalKeys, otherKeys, overrideKeys, bindingOwner, bindingWrites = {
        TOGGLEPROFESSIONBOOK = { "F7", "CTRL-F7" },
        TOGGLECHARACTER4 = { "F8" },
        TOGGLESTATISTICS = { "F9" },
    }, {}, {}, nil, 0
    local panelOpens = 0
    local preferences, boundPreferences = {}, nil
    local lastContext, lastReport, lastGearSummary, lastHeader, lastTabs, lastRail
    local armor, armorReads, averageItemLevel = 42, 0, 19
    local shownItemLevel
    local statReads, critReads, lastCombatRail = 0, 0, nil
    local secretStats
    local xp, xpReads = 25, 0
    function UnitXP(unit)
        assert(unit == "player", "custom XP used a foreign unit")
        xpReads = xpReads + 1
        return xp
    end
    function UnitXPMax(unit)
        assert(unit == "player", "custom XP limit used a foreign unit")
        return 100
    end
    LE_UNIT_STAT_STRENGTH, LE_UNIT_STAT_AGILITY, LE_UNIT_STAT_STAMINA, LE_UNIT_STAT_INTELLECT, LE_UNIT_STAT_SPIRIT = 1, 2, 3, 4, 5
    SPELL_STAT1_NAME, SPELL_STAT2_NAME, SPELL_STAT3_NAME, SPELL_STAT4_NAME, SPELL_STAT5_NAME =
        "Strength", "Agility", "Stamina", "Intellect", "Spirit"
    HEALTH, MANA, DEFENSE = "Health", "Mana", "Defense"
    STAT_CRITICAL_STRIKE, STAT_HASTE, STAT_MASTERY, STAT_VERSATILITY = "Crit", "Haste", "Mastery", "Versatility"
    STAT_ARMOR, STAT_DODGE, STAT_AVOIDANCE = "Armor", "Dodge", "Avoidance"
    MELEE, RANGED, SPELLS, MANA_REGEN = "Melee", "Ranged", "Spells", "Mana Regen"
    local classSpecs = forever and { "Priest" } or { "Discipline", "Holy", "Shadow" }
    function GetNumSpecializations() return #classSpecs end
    C_SpecializationInfo = {
        GetSpecialization = function() return nil end,
        GetSpecializationInfo = function(index) return 100 + index, classSpecs[index] end,
    }
    function UnitHealthMax() return 595 end
    function UnitPowerType() return 0, "MANA" end
    BASE_MOVEMENT_SPEED, STAT_MOVEMENT_SPEED = 7, "Movement Speed"
    context.ownSpeed, context.ownSpeedReads = forever and 7 or nil, 0
    function GetManaRegen() return 0, secretStats and secret or 0 end
    function UnitPowerMax() return 1264 end
    function UnitStat(_, id) statReads = statReads + 1 return id, secretStats and secret or id * 10 end
    function UnitArmor() armorReads = armorReads + 1 return 0, secretStats and secret or armor end
    function GetCritChance() critReads = critReads + 1 return secretStats and secret or 1 end
    function GetRangedCritChance() return 0 end
    function GetSpellCritChance() return 0 end
    function GetMeleeHaste() return 2 end
    function GetRangedHaste() return secretStats and secret or 0, 0 end
    function UnitSpellHaste() return 0 end
    function GetDodgeChance() return secretStats and secret or 2 end
    function GetAvoidance() return 3 end
    function UnitDefenseSkill() return 100, secretStats and secret or 5 end
    local zoneReads, guildReads = 0, 0
    local auraReads, speedReads, railPaints = 0, 0, 0
    local currentAura, currentSpeed, restricted
    local mountedAura = { auraInstanceID = 5, spellId = 111, isHelpful = true }
    local function TargetOnly(unit)
        assert(unit == "target", "Inspect travel read a different unit")
    end
    function GetUnitSpeed(unit)
        if unit == "player" then
            assert(forever and not locked, "unexpected player speed read")
            context.ownSpeedReads = context.ownSpeedReads + 1
            return 0, context.ownSpeed, context.ownSpeed, context.ownSpeed
        end
        TargetOnly(unit)
        speedReads = speedReads + 1
        return currentSpeed, 77, 88, 99
    end
    function canaccesstable(value) return type(value) == "table" end
    C_Secrets = {
        ShouldAurasBeSecret = function() return restricted == true end,
        ShouldUnitAuraSlotBeSecret = function() return false end,
    }
    C_UnitAuras = {
        GetAuraSlots = function(unit, filter)
            assert(not restricted, "GetAuraSlots(): Auras cannot be accessed when secret while tainted by 'MSUF_Suite'")
            TargetOnly(unit)
            assert(filter == "HELPFUL")
            auraReads = auraReads + 1
            if currentAura then return nil, 1 end
        end,
        GetAuraDataBySlot = function(unit)
            assert(not restricted, "GetAuraDataBySlot(): Auras cannot be accessed when secret while tainted by 'MSUF_Suite'")
            TargetOnly(unit)
            return currentAura
        end,
    }
    C_MountJournal = {
        GetMountFromSpell = function(id)
            assert(type(id) == "number")
            if id == 111 then return 1 end
        end,
        GetMountInfoByID = function() return "Mount" end,
    }
    function GetGuildInfo() guildReads = guildReads + 1 return secret end
    function GetMinimapZoneText() zoneReads = zoneReads + 1 return "Stormwind" end
    currentSet, inspectAllowed, itemWorn = 0, true, true
    equipmentSets.sets, equipmentSets.ignoredSlots, equipmentSets.setCursor = { [0] = { name = "Dungeons", icon = 111 }, [1] = { name = "PvP" } }, {}, nil
    controller = {
        CreateFrame = CreateFrame, GamepadUI = function() return pad end,
        NewContext = function(id)
            assert(id == "characterPanel")
            return {
                Event = function(_, event, fn) context.inspectEvents[event] = fn end,
                RemoveEvent = function(_, event) context.inspectEvents[event] = nil end,
            }
        end,
        ShowPanel = function(panel)
            assert(panel == "character" and not locked and not pad and not disabled, "unsafe native panel open")
            panelOpens = panelOpens + 1
            CharacterFrame:Show()
            return true
        end,
        ReadCrit = function() critReads = critReads + 1 return 1 end, ReadHaste = function() return 2 end,
        ReadMastery = function() return 3 end, ReadVersatility = function() return 4 end,
        Dispatch = function(callback, ...) return callback(...) end,
        Finish = function(callback, ...) return true, callback(...) end,
        ContextMenu = function(owner, generator, ...)
            setMenu = {}
            generator(owner, equipmentSets.Menu(setMenu), ...)
        end,
        Print = function() end,
        Confirm = function(_, question) equipmentSets.setQuestion = question end,
        AskText = function(_, question) equipmentSets.setQuestion = question end,
        HideQuestion = function() equipmentSets.setQuestion = nil end,
        ModuleState = function(id)
            assert(id == "characterPanel")
            return preferences
        end,
        Install = function(id, module)
            assert(id == "characterPanel")
            runtime = module
        end,
    }
    local readerAvailable, readerChecks = false, 0
    local geometryApplied, geometryReleased = 0, 0
    local lastWindowAction, lastWithModel, presented
    local layout = { width = 940, height = 552 }
    local reader = {
        SpecializationName = function(kind) lastKind = kind end,
        AverageItemLevel = function(kind)
            if kind == "character" then return averageItemLevel end
            if not forever then return 31.25 end
        end,
    }
    local characterView = "modern"
    local chromeRefreshes = 0
    MSUFSuite = {
        Safety = { HookScript = function(frame, script, fn) frame:HookScript(script, fn) end },
        Suite = controller, Text = function(text) return text end, Client = { isForever = forever, isMainline = true },
        CombatGate = {
            RunOrDefer = function(key, job)
                if locked or context.fighting then context.pendingCombat[key] = job else job() end
            end,
            Cancel = function(key) context.pendingCombat[key] = nil end,
        },
        InCombat = function(event)
            return locked or event == "PLAYER_REGEN_DISABLED" or context.fighting and event ~= "PLAYER_REGEN_ENABLED" or false
        end,
        IsCombatLocked = function() return locked end,
        Public = function(value) return not rawequal(value, secret) end,
        Finite = function(value)
            return MSUFSuite.Public(value) and type(value) == "number" and value == value
                and value ~= math.huge and value ~= -math.huge
        end,
        PublicText = function(value) return type(value) == "string" and value ~= "" and value or nil end,
        Skin = {
            GetCharacterView = function() return characterView end,
            Acquire = function(id) assert(id == "characterPanelInspect" or id == "characterPanelDock") end,
            CharacterGeometry = {
                RefreshChrome = function(root)
                    assert(root == CharacterFrame and presented ~= nil, "native chrome refreshed without its presentation")
                    chromeRefreshes = chromeRefreshes + 1
                end,
                Present = function(root, frame)
                    assert(root == CharacterFrame and (not frame or frame:IsVisible()), "focus footprint used an invalid host")
                    presented = frame
                end,
                WindowAction = function(root, action)
                    assert(root == CharacterFrame)
                    if locked and action ~= "release" and action ~= "moveStop" and action ~= "scaleStop" then
                        error("native window gesture started in combat")
                    end
                    lastWindowAction = action
                    return action == "maximize"
                end,
                Apply = function(root, plan)
                    assert(not locked and root == CharacterFrame and plan == layout, "native layout was written in combat or on the wrong root")
                    geometryApplied = geometryApplied + 1
                    return true
                end,
                Release = function(root)
                    assert(not locked and root == CharacterFrame, "native geometry was not released on its owner")
                    geometryReleased = geometryReleased + 1
                end,
            },
            GetEquipmentReader = function()
                assert(not locked, "character panel tried loading a cold provider in combat")
                readerChecks = readerChecks + 1
                return readerAvailable and reader or nil
            end,
        },
        CharacterPanelMode = { BASIC = 1, SUITE = 2 },
        SuiteProfiles = { Names = function() return {} end }, CharacterData = function() end,
    }
    local build = setmetatable({}, { __index = function() return function() return {} end end })
    MSUFSuite.CatalogBuild = { ForAddon = function() return build end }
    assert(loadfile(root .. "/MSUF_Suite/Core/EquipmentProfiles.lua"))("MSUF_Suite", MSUFSuite)
    assert(loadfile(root .. "/MSUF_Suite/Core/CharacterTabs.lua"))("MSUF_Suite", MSUFSuite)
    assert(loadfile(root .. "/MSUF_Suite/Core/CharacterBindings.lua"))("MSUF_Suite", MSUFSuite)
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/CharacterPanel.lua"))("MSUF_Suite", MSUFSuite)
    assert(loadfile(root .. "/MSUF_Suite/Core/CharacterHeader.lua"))("MSUF_Suite", MSUFSuite)
    assert(loadfile(root .. "/MSUF_Suite/Core/UnitMount.lua"))("MSUF_Suite", MSUFSuite)
    gearProxy = nil
    CharacterMicroButton = {
        IsForbidden = function() return false end, IsEnabled = function() return true end,
        Click = function() ToggleCharacter("PaperDollFrame") end,
    }
    CharacterFrame = CreateFrame("Frame")
    CharacterFrame.SetPoint, CharacterFrame.SetScale, CharacterFrame.StopMovingOrSizing =
        function() end, function() end, function() end
    PaperDollFrame = CreateFrame("Frame", nil, CharacterFrame)
    local equipmentSidebar = CreateFrame("Frame", nil, PaperDollFrame)
    PaperDollFrame.EquipmentManagerPane = equipmentSidebar
    PaperDollFrame_SetSidebar = function(owner, index)
        assert(index == 3)
        equipmentSidebar:Show()
        if hooks.PaperDollFrame_SetSidebar then hooks.PaperDollFrame_SetSidebar(owner, index) end
    end
    nativePanes = { PaperDollFrame = PaperDollFrame }
    for _, name in ipairs({ "ReputationFrame", "TokenFrame", "SkillsFrame", "PVPRankFrame", "StatisticsFrame", "UnmappedFrame" }) do
        _G[name] = CreateFrame("Frame", name, CharacterFrame)
        nativePanes[name] = _G[name]
    end
    function CharacterFrame:ShowSubFrame(name)
        if forever then self.activeSubframe = name end
        for id, subframe in pairs(nativePanes) do
            if id ~= name then subframe:Hide() end
        end
        nativePanes[name]:Show()
        if not forever then self.activeSubframe = name end
    end
    function CharacterFrame:ToggleTokenFrame()
        if C_CurrencyInfo.GetCurrencyListSize() > 0 then ToggleCharacter("TokenFrame") end
    end
    nativeModel = CreateFrame("ModelScene", nil, PaperDollFrame)
    nativeModel:Show()
    nativeSlots = { [13] = CreateFrame("ItemButton", nil, PaperDollFrame),
        [16] = CreateFrame("ItemButton", nil, PaperDollFrame) }
    nativeSlots[13]:SetScript("OnClick", function() UseInventoryItem(13) end)
    nativeSlots[16]:SetScript("OnDragStart", function() PickupInventoryItem(16) end)
    nativeSlots[16]:SetScript("OnReceiveDrag", function() PickupInventoryItem(16) end)
    SetupInspect()
    hooks.InspectFrame_Show = nil
    if forever then InspectFrame_Show = nil else InspectFrame_Show = RequestInspect end
    local inspectGuildReads = 0
    IsDualWielding = function() return false end
    IsRangedWeapon = function() return false end
    UnitDamage = function() return 0, 0, 0, 0 end
    GetExpertise = function() return 0, 0, 0 end
    C_PaperDollInfo = {
        OffhandHasShield = function() return false end,
        GetInspectGuildInfo = function(unit)
            assert(InspectFrame.unit == unit, "guild was read after native Inspect cleared its cache")
            inspectGuildReads = inspectGuildReads + 1
            return nil, nil, "Inspect guild"
        end,
    }
    local gearFixture = {
        New = EmptyGear,
        Read = function(_, gear, unit, _, _, slot)
            gearReads, lastSlot = gearReads + 1, slot
            gear.missingLinks = unit == "target" and missingLinks
            if unit == "target" then
                gear.rows[1].missingLink, gear.rows[2].missingLink = nil, nil
                if context.blank then
                    gear.rows[1].link, gear.rows[2].link, gear.visibleAverage = nil, nil, nil
                    gear.rows[1].name, gear.rows[2].name = "Empty slot", "Empty slot"
                    return
                end
                gear.rows[1].link, gear.rows[2].link = "item:1", "item:2"
                gear.pending[123] = true
                gear.visibleAverage = 29.38
            end
            gear.rows[1].name, gear.rows[2].name = "Helm", "Robe"
            gear.rows[1].level = unit == "target" and 24 or 18
            if unit == "player" then
                wipe(gear.pending)
                gear.rows[1].pendingItemID = context.ownPending
                if context.ownGem then gear.pending[context.ownGem] = true end
                if context.ownPending then
                    gear.pending[context.ownPending] = true
                    gear.rows[1].level = nil
                end
            end
            gear.rows[2].level = unit == "player" and 20 or nil
            gear.missingEnchants, gear.emptySockets = 1, 2
        end,
        UpdateSnapshot = function(_, gear, ids)
            assert(InspectFrame.unit == nil and ids[123], "snapshot read requires cached links")
            snapshotReads = snapshotReads + 1
            gear.pending[123] = nil
            gear.visibleAverage = 29.62
        end,
    }
    local ns = {
        View = {
            NativeLayout = function(gear)
                assert(gear.rows[1].slot == 1)
                return layout
            end,
            New = function(buttons, parent, nativeRoot, nativeLayout)
                assert(parent == nil and (not nativeRoot or nativeRoot == CharacterFrame))
                assert(not nativeLayout or not locked, "the native child was built for the first time in combat")
                return {
                    nativeRoot = nativeRoot, nativeLayout = nativeLayout,
                    frame = CreateFrame("Frame", not nativeRoot and buttons.frameName or nil, nativeLayout and nativeRoot or nil),
                    SetTrackedReputation = function(self, id) self.trackedReputation = id end,
                    SetTabs = function(_, tabs, tab)
                        actions = buttons
                        lastTab, lastTabs = tab, tabs
                        local visible = {}
                        for i = 1, #tabs do visible[tabs[i].id] = true end
                        assert(not visible.stats, "standalone character Stats tab remained")
                        assert(visible[tab], "a hidden tab remained selected")
                        if not nativeRoot then
                            assert(not visible.reputation and not visible.custom2 and not visible.attributes,
                                "own tabs leaked into Inspect")
                        elseif not runtime.config.hiddenTabs or runtime.config.hiddenTabs == "" then
                            assert(visible.reputation and visible.currency)
                            assert(visible.skills and visible.pvp and visible.statistics)
                        end
                    end,
                    header = { ForgetPortrait = function() runtime.view.portraitUnit = nil end },
                    SetHeader = function(self, _, _, itemLevel, unit, identity, data)
                        if self.portraitUnit ~= unit or self.portraitIdentity ~= identity then
                            self.portraitUnit, self.portraitIdentity = unit, identity
                            context.portraits = (context.portraits or 0) + 1
                        end
                        lastUnit, lastHeader, shownItemLevel = unit, data, itemLevel
                    end,
                    SetContextAction = function(_, label) lastContext = label end,
                    ShowGear = function(_, _, _, _, groups, _, details, withModel, combat)
                        lastWithModel, lastCombatRail = withModel, combat
                        lastRail = #details > 0 and details or groups
                        lastGearSummary = lastRail[#lastRail] and lastRail[#lastRail].rows
                    end,
                    RefreshInspectSummary = function(_, groups)
                        railPaints = railPaints + 1
                        assert(lastGearSummary == groups[1].rows, "speed repaint used a different rail")
                    end,
                    ShowGroups = function(self, groups, combat)
                        self.fixedReport, self.reportPaints = combat == true, (self.reportPaints or 0) + 1
                        lastReport = groups
                        if nativeRoot and locked and (lastTab == "overview" or lastTab == "gear" or lastTab == "reputation") then
                            assert(combat, "combat report used native scrolling")
                        end
                        if lastTab == "attributes" then lastCombatRail = combat end
                        if nativeRoot and (lastTab == "overview" or lastTab == "gear") then
                            lastRail = groups
                            lastGearSummary = lastRail[#lastRail] and lastRail[#lastRail].rows
                        end
                    end,
                    ShowCurrency = function(self, state, combat)
                        lastGroup = "currency"
                        self.currencyCombat = combat
                        self:ShowGroups(state.groups, false)
                    end,
                    ApplyWindowPreferences = function(_, state)
                        if not nativeRoot then boundPreferences = state end
                    end,
                    FitScreen = function() screenFits = screenFits + 1 end,
                    RefreshModel = function() assert(not nativeRoot, "hosted view allocated a duplicate model") end,
                    IsMinimized = function(self) return self.minimized end,
                    SetMinimized = function(self, minimized, tab, silent)
                        if self.minimized == minimized then return end
                        self.minimized = minimized
                        if not silent then buttons.minimized(minimized, tab) end
                    end,
                    CancelWindowGestures = function() cancelledGestures = cancelledGestures + 1 end,
                    RefreshAppearance = function() appearancePaints = appearancePaints + 1 end,
                }
            end,
        },
    }
    Load("Bootstrap", ns)
    Load("Equipment", ns)
    local equipment = CheckInspectItems(ns)
    reader.ClearPending = equipment.reader.ClearPending
    for key, fn in pairs(gearFixture) do ns.Gear[key] = fn end
    Load("GearActions", ns)
    Load("GearSwap", ns)
    Load("Stats", ns)
    Load("Reputation", ns)
    Load("ReputationList", ns)
    local currencyFilter = 1
    C_CurrencyInfo.GetCurrencyFilter = function() return currencyFilter end
    C_CurrencyInfo.SetCurrencyFilter = function(value) currencyFilter = value end
    C_CurrencyInfo.IsAccountCharacterCurrencyDataReady = function() return true end
    C_CurrencyInfo.GetCurrencyListInfo = function() return nil end
    Enum.CurrencyFilterType = { DiscoveredOnly = 1, DiscoveredAndAllAccountTransferable = 2 }
    Load("Currency", ns)
    Load("Pages", ns)
    Load("Statistics", ns)
    local reputationConfig
    ns.Pages.Read = function(tab, _, config, catalog, observer)
        lastGroup, groupReads = tab, groupReads + 1
        if tab == "reputation" then reputationConfig = config end
        if tab == "statistics" then assert(observer == runtime, "statistics omitted its live paint observer") end
    end
    ns.Pages.Toggle = function() return true end
    do
        local definition = { cards = { { title = "Combat stats", rows = {
            { source = "crit", label = "" }, { source = "health", label = "" },
        } } } }
        local groups, plan = {}, ns.Pages.CustomPlan(definition)
        local before = critReads
        ns.Pages.Custom(groups, plan, {}, false)
        assert(groups[1].rows[1].value == "1.00%" and critReads == before + 1)
        ns.Pages.Custom(groups, plan, {}, true)
        assert(groups[1].rows[1].value == "—" and groups[1].rows[2].value == 595 and critReads == before + 1,
            "custom tab carried a stale combat value or queried its provider")
        ns.Pages.Custom(groups, plan, {}, false)
        assert(groups[1].rows[1].value == "1.00%" and critReads == before + 2)
        critReads = before
    end
    Load("Routing", ns)
    Load("Travel", ns)
    Load("PanelLifecycle", ns)
    Load("Runtime", ns)
    runtime.context, runtime.config, runtime.active = context, { mode = 1 }, true
    controller.Config = function(id) assert(id == "characterPanel") return runtime.config end
    runtime:Enable()
    assert(not callbacks.INSPECT_READY and not runtime.view and readerChecks == 0, "Basic acquired ownership")
    Press("C")
    assert(CharacterFrame:IsVisible() and not runtime.view, "Basic changed native Character ownership")
    Press("C")
    Press("U")
    assert(CharacterFrame:IsVisible() and ReputationFrame:IsVisible() and not runtime.view,
        "Basic replaced a directly opened native report")
    Press("U")
    runtime.config.mode = 2
    runtime:Refresh()
    assert(not runtime.view and runtime.characterView and not runtime.characterView.frame:IsShown()
        and not callbacks.UPDATE_BINDINGS and geometryApplied == 1,
        "Suite failed to prepare the wide layout without opening or overriding C")
    local coldReaderChecks, coldReads, beforeCombatSkin = readerChecks, gearReads, skinAcquires
    locked = true
    local playerGUID = units.player
    units.player = secret
    do
        -- Count even failed lookups. A redundant SetEvents(false) need not call RemoveEvent.
        local probes, reads = 0, setReads
        assert(not getmetatable(runtime.subscriptions))
        setmetatable(runtime.subscriptions, { __index = function(_, event)
            if event == "EQUIPMENT_SETS_CHANGED" or event == "EQUIPMENT_SWAP_FINISHED" then probes = probes + 1 end
        end })
        Press("C")
        setmetatable(runtime.subscriptions, nil)
        assert(probes == 0 and setReads == reads and not callbacks.EQUIPMENT_SETS_CHANGED and not callbacks.EQUIPMENT_SWAP_FINISHED)
    end
    local hostedView = assert(runtime.characterView, "first combat open missed its host")
    ns.UpdateTrackedReputation(47)
    assert(hostedView.trackedReputation == 47, "a new bar selection did not reach the open report")
    ns.UpdateTrackedReputation(nil)
    assert(hostedView.trackedReputation == nil, "disabling tracking did not clear the open report")
    assert(hostedView == runtime.view and hostedView.nativeRoot == CharacterFrame and hostedView.frame:IsShown()
        and hostedView.nativeLayout == layout and presented == hostedView.frame and CharacterFrame.stockWidth == 338 and geometryApplied == 1
        and nativeModel:IsVisible() and readerChecks == coldReaderChecks and gearReads == coldReads,
        "first combat open missed its host or attempted to load optional metadata")
    assert(skinAcquires == beforeCombatSkin + 1, "prepared wide panel lost its skin when first opened in combat")
    assert(lastCombatRail and #lastRail[1].rows == 2 and lastRail[1].rows[1].value == 595
        and lastRail[1].rows[2].value == 1264 and statReads == 0 and critReads == 0 and armorReads == 0,
        "first combat open used the native scroller or queried restricted stats")
    assert(lastRail[2].title == "Full stats after combat" and #lastRail[2].rows == 0,
        "combat stats did not show a compact notice below the vitals")
    if not forever then
        local audit = lastRail[#lastRail].rows
        assert(audit[#audit - 1].value == "—" and audit[#audit].value == "—", "cold gear audit displayed false zeroes")
    end
    units.player = playerGUID
    locked, readerAvailable, context.fighting = false, true, true
    Event(runtime, "PLAYER_REGEN_ENABLED")
    assert(context.pendingCombat["characterPanel:combat-end"], "player repaint skipped the combat gate at regen")
    locked = true
    Event(runtime, "PLAYER_REGEN_DISABLED")
    assert(not context.pendingCombat["characterPanel:combat-end"] and gearReads == coldReads,
        "new combat left the previous repaint queued or read equipment")
    locked = false
    Event(runtime, "PLAYER_REGEN_ENABLED")
    assert(context.pendingCombat["characterPanel:combat-end"], "second combat exit lost its repaint")
    context:EndCombat()
    assert(not lastCombatRail, "combat exit repainted restricted stats")
    Flush()
    assert(runtime.reader == reader and gearReads == coldReads + 1 and hostedView.frame:IsShown(),
        "combat exit did not fill metadata in the same view")
    local nativeHidden = CharacterFrame.scripts.OnHide
    CharacterFrame.scripts.OnHide = function(frame)
        -- The client can report the parent's hide to the hosted child (shown flag kept) before Routing hears it.
        hostedView.frame.scripts.OnHide(hostedView.frame)
        nativeHidden(frame)
    end
    Press("C")
    CharacterFrame.scripts.OnHide = nativeHidden
    assert(not hostedView.frame:IsShown() and not runtime.kind and not presented, "native close retained Suite events")
    local closedAppearance = appearancePaints
    runtime:Refresh()
    Flush()
    assert(appearancePaints == closedAppearance, "a settings refresh painted the closed hosted view")
    armorReads = 0
    local beforeSounds, beforeOpenReads, beforeTabSounds = openSounds, gearReads, tabSounds
    assert(not callbacks.UNIT_PORTRAIT_UPDATE and not callbacks.PORTRAITS_UPDATED, "the closed panel listens for portraits")
    context.portraits = 0
    Press("C")
    assert(context.portraits == 1, "the reopened panel kept the portrait of the last opening")
    Event(runtime, "UNIT_PORTRAIT_UPDATE", "player")
    assert(context.portraits == 2, "the open panel missed a changed look")
    Event(runtime, "PORTRAITS_UPDATED")
    assert(context.portraits == 3, "the open panel missed reloaded portraits")
    assert(runtime.view == hostedView and runtime.view.frame:IsShown() and lastTab == "overview"
        and lastKind == "character" and lastWithModel)
    assert(actions.windowAction("maximize") and lastWindowAction == "maximize", "Suite caption lost its native window owner")
    assert(gearReads == beforeOpenReads + 1 and boundPreferences == nil, "native show painted twice or moved its hosted view")
    local function FindRow(label, groups)
        for _, group in ipairs(groups or lastRail) do
            for _, row in ipairs(group.rows) do
                if row.label == label then return row.value, row end
            end
        end
    end
    local statEvent = forever and "SKILL_LINES_CHANGED" or "AVOIDANCE_UPDATE"
    assert(lastRail[1].title == "Attributes" and lastRail[2].title == "Equipment sets"
        and lastRail[3].title == "Enhancements" and lastRail[4].title == "Defense",
        "default Overview did not move all three Stats groups to the rail")
    assert(FindRow("Health") == 595 and FindRow("Mana") == 1264 and FindRow("Armor") == 42 and FindRow("Durability"),
        "full stats displaced vitals or the equipment audit")
    assert((FindRow("Spirit") == 50) == forever and (FindRow("Avoidance") == "3.00%") ~= forever,
        "full stats used the wrong client capabilities")
    assert(callbacks[statEvent] and armorReads == 1, "default stats were not read once with their events")
    armor = 55
    Event(runtime, statEvent)
    Event(runtime, statEvent)
    Flush()
    assert(FindRow("Armor") == 55 and armorReads == 2, "full-stat events did not coalesce and refresh the rail")
    -- Mounts, sprints and forms are auras. Only one that changes the speed reads the stats again.
    function context.CheckSpeed(groups)
        local function Aura(speed)
            context.ownSpeed = speed
            for _ = 1, 20 do Event(runtime, "UNIT_AURA", "player", { isFullUpdate = false }) end
            Flush()
            Flush()
            return FindRow("Movement Speed", groups and groups() or nil)
        end
        assert(Aura(7) == "100.00%")
        local paints = armorReads
        assert(Aura(11.2) == "160.00%" and armorReads == paints + 1, "mounting kept the old speed or painted it more than once")
        assert(Aura(7) == "100.00%" and armorReads == paints + 2, "dismounting kept the mounted speed")
        local reads = context.ownSpeedReads
        assert(Aura(7) == "100.00%" and armorReads == paints + 2 and context.ownSpeedReads == reads + 1,
            "auras that leave the speed alone read the stats again")
        assert(Aura(secret) == nil and Aura(7) == "100.00%", "a restricted speed kept a stale value or did not return")
        return paints
    end
    if forever then
        armorReads = context.CheckSpeed()
        -- Combat starts between the aura and the frame that would answer it.
        Event(runtime, "UNIT_AURA", "player")
        Event(runtime, "PLAYER_REGEN_DISABLED")
        assert(not callbacks.UNIT_AURA, "auras are still followed in combat")
        locked = true
        Flush()
        Flush()
        locked = false
        Event(runtime, "PLAYER_REGEN_ENABLED")
        Flush()
        assert(callbacks.UNIT_AURA and FindRow("Movement Speed") == "100.00%", "the speed was not followed again after combat")
        armorReads, gearReads = 2, gearReads - 1
    else
        assert(not callbacks.UNIT_AURA and not FindRow("Movement Speed"), "Retail follows the player's auras for a row it does not have")
    end
    NativeSlot(13, "OnClick")
    assert(usedSlot == 13 and not runtime.slot, "original right-click did not reach equipped trinket")
    usedSlot = nil
    assert(tabSounds == beforeTabSounds, "opening or refreshing Character played the tab sound")
    assert(runtime.view.ownRail == true, "the own window lost its Attributes and Equipment switcher")
    actions.railMode("equipment")
    assert(runtime.setManager and lastWithModel, "Overview Equipment rail switcher lost the 3D model or set manager")
    assert(not callbacks[statEvent] and not callbacks.UNIT_STATS and not callbacks.UNIT_AURA, "hidden stats kept event subscriptions")
    Event(runtime, statEvent)
    Flush()
    assert(armorReads == 2, "hidden Overview stats were read behind the Equipment rail")
    actions.railMode("attributes")
    assert(not runtime.setManager and callbacks[statEvent] and armorReads == 3 and FindRow("Armor") == 55,
        "returning to Attributes rail did not refresh stats")
    actions.tab("reputation")
    assert(tabSounds == beforeTabSounds + 1, "switching to Reputation did not play Blizzard's character tab sound")
    actions.tab("overview")
    assert(tabSounds == beforeTabSounds + 2, "switching back to Overview did not play the character tab sound")
    armorReads = 3
    local beforeStatsToggle = gearReads
    runtime.config.showFullStats = false
    runtime:Refresh()
    Flush()
    assert(not callbacks[statEvent] and not callbacks.UNIT_AURA
        and lastRail[1].title == "At a glance" and not FindRow("Armor") and FindRow("Durability"),
        "turning full stats off did not restore the compact rail")
    assert(armorReads == 3 and gearReads == beforeStatsToggle, "option toggle reread full stats or equipment")
    runtime.config.showFullStats = true
    runtime:Refresh()
    Flush()
    assert(callbacks[statEvent] and armorReads == 4 and FindRow("Armor") == 55 and gearReads == beforeStatsToggle,
        "turning full stats on did not restore the full rail in place")
    assert(openSounds == beforeSounds + 1, "new player window missed the native open sound")
    assert(zoneReads == 0 and guildReads == 0 and not callbacks.ZONE_CHANGED, "hidden header info performed work")
    runtime.config.headerGuildVisible, runtime.config.headerZoneVisible = true, true
    runtime.config.tabOrder = "pvp,reputation,stats"
    runtime:Refresh()
    Flush()
    assert(lastTabs[1].id == "pvp" and lastTabs[2].id == "reputation" and lastTabs[3].id == "overview"
        and lastHeader.zone == "Stormwind" and lastHeader.guild == nil,
        "live header settings, order or secret fallback not applied")
    Event(runtime, "ZONE_CHANGED")
    assert(zoneReads == 2 and guildReads == 1 and callbacks.PLAYER_GUILD_UPDATE)
    assert(context.portraits == 3, "a tab, settings or zone change drew the portrait again")
    runtime.config.headerNameSize = 25
    runtime:Refresh()
    Flush()
    assert(zoneReads == 2 and guildReads == 1, "styling changes reread optional character data")
    runtime.config.headerGuildVisible, runtime.config.headerZoneVisible = false, false
    runtime:Refresh()
    Flush()
    assert(not callbacks.ZONE_CHANGED and not callbacks.PLAYER_GUILD_UPDATE and not lastHeader.zone)
    local auditRows = {}
    for _, row in ipairs(lastGearSummary) do auditRows[row.label] = row end
    assert(auditRows.Durability.action == "durability", "a slightly worn slot rounded to 100% and lost its action")
    actions.group(auditRows.Durability.action)
    assert(not runtime.gear.rows[1].marked and runtime.gear.rows[2].marked, "worn slot did not highlight")
    itemWorn = false
    Event(runtime, "UPDATE_INVENTORY_DURABILITY")
    Flush()
    assert(not runtime.gear.rows[2].marked and not runtime.gear.auditFocus, "repaired slot stayed highlighted")
    if forever then
        assert(not auditRows["Missing enchants"] and not auditRows["Empty sockets"], "Retail audit leaked into Forever")
    else
        actions.group(auditRows["Missing enchants"].action)
        assert(runtime.gear.rows[1].marked and not runtime.gear.rows[2].marked, "missing enchant marked the wrong slot")
        actions.group(auditRows["Empty sockets"].action)
        assert(not runtime.gear.rows[1].marked and runtime.gear.rows[2].marked, "empty socket marked the wrong slot")
        actions.group("sockets")
        assert(not runtime.gear.auditFocus and not runtime.gear.rows[2].marked, "second click did not clear the marks")
    end
    local baselineReads = gearReads
    local beforeAppearance = appearancePaints
    preferences = {}
    runtime:Refresh()
    runtime:Refresh()
    Flush()
    assert(appearancePaints == beforeAppearance + 1 and gearReads == baselineReads,
        "appearance change did not refresh the open view without rereading gear")
    assert(boundPreferences == nil, "profile refresh moved the native host from Suite")
    Event(runtime, "PLAYER_EQUIPMENT_CHANGED", secret)
    Event(runtime, "UNIT_STATS", "player")
    Flush()
    assert(gearReads == baselineReads, "stat event reread equipment")
    Event(runtime, "PLAYER_EQUIPMENT_CHANGED", 1)
    Event(runtime, "PLAYER_EQUIPMENT_CHANGED", 1)
    Flush()
    assert(gearReads == baselineReads + 1 and lastSlot == 1, "equipment event lost slot coalescing")
    assert(callbacks.UNIT_INVENTORY_CHANGED and callbacks.SOCKET_INFO_SUCCESS, "visible gear missed in-place socket changes")
    Event(runtime, "UNIT_INVENTORY_CHANGED", "target")
    Event(runtime, "UNIT_INVENTORY_CHANGED", secret)
    Flush()
    assert(gearReads == baselineReads + 1, "non-player inventory changes reread player gear")
    Event(runtime, "UNIT_INVENTORY_CHANGED", "player")
    Event(runtime, "SOCKET_INFO_SUCCESS")
    Flush()
    assert(gearReads == baselineReads + 2 and lastSlot == nil, "socket changes did not refresh visible gear together")
    Event(runtime, "SOCKET_INFO_SUCCESS")
    Flush()
    assert(gearReads == baselineReads + 3, "the native socket confirmation alone did not refresh gear")

    do
        local model = MSUFSuite.CharacterTabs
        local progress = {
            id = "custom1", name = "Field notes", x = -11, y = 6,
            cards = { { title = "Current level", x = 21, y = -15, rows = {
                { source = "xp", label = "Training", x = 19, y = 7 }, { source = "xp" },
                { source = forever and "mastery" or "spirit" },
                { source = "level" },
            } } },
        }
        local audit = {
            id = "custom2", name = "Equipment notes",
            cards = { { title = "Readiness", rows = {
                { source = "itemLevel" }, { source = "durability" }, { source = "missingEnchants" },
            } } },
        }
        local function InstallCustom(...)
            runtime.config.customTabs = assert(model.Encode({ ... }))
            runtime:Refresh()
            Flush()
        end
        InstallCustom(progress, audit)
        assert(lastTabs[#lastTabs - 1].id == "custom1" and lastTabs[#lastTabs].id == "custom2",
            "new custom tabs did not join the open character panel")
        assert(lastTabs[#lastTabs - 1].x == -11 and lastTabs[#lastTabs - 1].y == 6,
            "saved custom tab placement did not reach the live tab bar")
        assert(xpReads == 0 and not callbacks.PLAYER_XP_UPDATE, "inactive custom tab sampled or subscribed to XP")
        local gearBeforeCustom = gearReads
        actions.tab("custom1")
        local rows = lastReport[1].rows
        assert(lastReport[1].title == "Current level" and rows[1].label == "Training" and rows[1].value == "25 / 100"
            and rows[2].label == "Experience" and rows[2].value == rows[1].value and rows[4].value == 22,
            "custom tab did not use shared report rows, the source label, and the value")
        local cardPosition, rowPosition = lastReport[1].layout, rows[1].layout
        assert(cardPosition.x == 21 and cardPosition.y == -15 and cardPosition.rowUp == 7
            and rowPosition.x == 19 and rowPosition.y == 7 and rows[2].layout.x == 0 and rows[2].layout.y == 0,
            "saved card and row placement did not reach pooled report data")
        assert(rows[3].value == "—" and not callbacks[forever and "MASTERY_UPDATE" or "UNIT_STATS"],
            "an unsupported imported source became an active reader")
        assert(xpReads == 1 and gearReads == gearBeforeCustom and callbacks.PLAYER_XP_UPDATE,
            "duplicate custom rows sampled more than once or touched equipment")
        assert(not callbacks.ITEM_DATA_LOAD_RESULT and not callbacks.PLAYER_EQUIPMENT_CHANGED
            and not callbacks.UNIT_MODEL_CHANGED and not callbacks.UPDATE_INVENTORY_DURABILITY,
            "custom XP tab retained inactive equipment listeners")
        Event(runtime, "PLAYER_XP_UPDATE", "target")
        Event(runtime, "PLAYER_XP_UPDATE", secret)
        Flush()
        assert(xpReads == 1, "an unrelated or restricted XP event repainted the tab")
        xp = 75
        Event(runtime, "PLAYER_XP_UPDATE", "player")
        Event(runtime, "PLAYER_XP_UPDATE", "player")
        Flush()
        assert(xpReads == 2 and lastReport[1].rows == rows and rows[1].value == "75 / 100",
            "active events did not coalesce into one pooled repaint")
        xp = secret
        Event(runtime, "PLAYER_XP_UPDATE", "player")
        Flush()
        assert(xpReads == 3 and rows[1].value == "—", "restricted XP did not render as unknown")

        progress.name = "New field notes"
        progress.cards[1].rows[1].label, progress.cards[1].rows[1].y = "New training", -9
        InstallCustom(progress, audit)
        assert(lastTab == "custom1" and lastTabs[#lastTabs - 1].label == progress.name
            and lastReport[1].rows[1].label == "New training" and lastReport[1].rows[1].layout.y == -9 and xpReads == 4,
            "active tab did not update on an in-place rename/content edit")
        xp = 80
        Event(runtime, "PLAYER_XP_UPDATE", "player")
        Flush()
        assert(lastTab == "custom1" and callbacks.PLAYER_XP_UPDATE and xpReads == 5
            and lastReport[1].rows[1].value == "80 / 100" and gearReads == gearBeforeCustom,
            "live hosted source reread hidden equipment or missed the selected data")
        averageItemLevel = 319.75
        Event(runtime, "PLAYER_AVG_ITEM_LEVEL_UPDATE")
        actions.tab("custom2")
        Flush()
        assert(not callbacks.PLAYER_XP_UPDATE and callbacks.UPDATE_INVENTORY_DURABILITY
            and (callbacks.ITEM_DATA_LOAD_RESULT ~= nil) == not forever,
            "source subscription did not switch to supported equipment data")
        assert(gearReads == gearBeforeCustom + (forever and 0 or 1)
            and lastReport[1].rows[2].value == "100%" and lastReport[1].rows[3].value == (forever and "—" or 1),
            "custom gear sources did not reuse a fresh audit and durability cache")
        local expectedItemLevel = "319" .. decimalSeparator .. "75"
        assert(lastReport[1].rows[1].value == expectedItemLevel, "custom item level row dropped the decimal places")
        assert(shownItemLevel == expectedItemLevel, "character header dropped the decimal places")
        InstallCustom(progress)
        assert(lastTab == "overview" and not callbacks.PLAYER_XP_UPDATE and lastRail[1].title == "Attributes",
            "deleting the live selected custom tab did not return to Overview")
        assert(not lastRail[1].layout and not lastRail[1].rows[1].layout,
            "stock report inherited positioned data from the custom pool")
        local reports = { id = "custom3", name = "My reputations", cards = {
            { title = "Reputation", rows = { { source = "reputationReport", label = "" } } },
        } }
        InstallCustom(reports)
        actions.tab("custom3")
        local reportReads, equipmentReads = groupReads, gearReads
        assert(callbacks.UPDATE_FACTION and not callbacks.QUEST_TURNED_IN and not callbacks.PLAYER_EQUIPMENT_CHANGED)
        Event(runtime, "PLAYER_AVG_ITEM_LEVEL_UPDATE")
        Flush()
        assert(groupReads == reportReads and gearReads == equipmentReads, "an unrelated header change rescanned a custom report")
        Event(runtime, "UPDATE_FACTION")
        Event(runtime, "UPDATE_FACTION")
        Flush()
        assert(groupReads == reportReads + 1, "custom report events did not coalesce into one fresh read")
        runtime.config.reputationBarHeight = 7
        runtime:Refresh()
        Flush()
        assert(groupReads == reportReads + 1, "custom bar appearance reread its faction report")
        runtime.config.showReputationBars, runtime.config.reputationGoal = true, 8
        runtime:Refresh()
        Flush()
        assert(groupReads == reportReads + 2 and callbacks.QUEST_TURNED_IN,
            "custom reputation format or goal did not refresh its report and detail events")
        runtime.config.showReputationBars, runtime.config.reputationGoal = false, 1
        runtime:Refresh()
        Flush()
        assert(not callbacks.QUEST_TURNED_IN)
        actions.tab("overview")
        assert(not callbacks.UPDATE_FACTION, "an inactive custom report retained faction events")
        do
            local function Names(rows)
                local names = {}
                for _, row in ipairs(rows) do
                    if row.value == "Helm" or row.value == "Robe" then names[#names + 1] = row.value end
                end
                return table.concat(names, ",")
            end
            InstallCustom({ id = "custom5", name = "My gear", cards = {
                { title = "Gear", rows = { { source = "equipmentReport", label = "" } } },
            } })
            itemWorn = true
            Event(runtime, "UPDATE_INVENTORY_DURABILITY")
            Flush()
            actions.group("durability")
            assert(runtime.gear.auditFocus == "durability", "fixture: the worn robe is not marked")
            actions.tab("custom5")
            assert(Names(lastReport[1].rows) == "Helm,Robe", "a mark from Overview hides items in a custom equipment report")
            locked = true
            Event(runtime, "PLAYER_REGEN_DISABLED")
            assert(Names(lastReport[1].rows) == "Helm,Robe", "the custom equipment report lost items when combat started")
            locked = false
            Event(runtime, "PLAYER_REGEN_ENABLED")
            Flush()
            actions.tab("overview")
            assert(runtime.gear.auditFocus == "durability" and runtime.gear.rows[2].marked, "the custom tab cleared the mark")
            itemWorn = false
            Event(runtime, "UPDATE_INVENTORY_DURABILITY")
            Flush()
            assert(not runtime.gear.auditFocus)
        end
        if forever then
            InstallCustom({ id = "custom4", name = "My stats", cards = {
                { title = "Stats", rows = { { source = "attributesReport", label = "" } } },
            } })
            actions.tab("custom4")
            armorReads = context.CheckSpeed(function() return lastReport end)
            actions.tab("overview")
        end
        InstallCustom(audit)
    end

    local soundsBeforeOverview, wasOverview = tabSounds, runtime.tab == "overview"
    actions.tab("overview")
    assert(tabSounds == soundsBeforeOverview + (wasOverview and 0 or 1), "Overview played the wrong number of tab sounds")
    assert(FindRow("Active set", lastRail) == "Dungeons" and callbacks.EQUIPMENT_SETS_CHANGED,
        "Overview did not show the equipped set by default")
    setMenu = nil
    actions.group("equipmentSets", {})
    assert(runtime.tab == "overview" and runtime.view.setManager and not setMenu,
        "Overview did not open the equipment sets manager in place")
    actions.railMode("attributes")
    runtime.config.showEquipmentSetsInOverview = false
    runtime:Refresh()
    Flush()
    assert(not FindRow("Active set", lastRail) and not callbacks.EQUIPMENT_SETS_CHANGED,
        "hiding the Overview section kept its UI or native set listener")
    do
        local sets, previousGearTab = ns.GearActions, runtime.config.showEquipmentTab
        local function Rename(before, after)
            local pane = assert(runtime.view.setManager)
            assert(pane == runtime.setManager and pane.selected.name == before)
            local draft = assert(sets.BeginEditor(pane, pane.selected))
            assert(sets.SubmitEditor(draft, after, draft.icon))
            sets.ReleaseEditor(draft)
            assert(equipmentSets.sets[pane.selectedID].name == after)
            local reads, inventory = setReads, gearReads
            Event(runtime, "EQUIPMENT_SETS_CHANGED")
            Flush()
            assert(pane.selected.name == after and setReads == reads + 1 and gearReads == inventory)
            sets.ReleaseEditor(assert(sets.BeginEditor(pane, pane.selected)))
        end
        local function Row(shown)
            runtime.config.showEquipmentSetsInOverview = shown
            runtime:Refresh()
            Flush()
        end
        local function Inactive()
            assert(runtime.tab == "overview" and not runtime.setManager and runtime.setName == nil)
            assert(not callbacks.EQUIPMENT_SETS_CHANGED and not callbacks.EQUIPMENT_SWAP_FINISHED)
            assert(callbacks.PLAYER_EQUIPMENT_CHANGED and not callbacks.BAG_UPDATE_DELAYED)
        end
        Inactive()
        assert(runtime.view.ownRail and runtime.view.nativeLayout and lastWithModel and not lastCombatRail)
        Row(true)
        actions.railMode("equipment")
        Rename("Dungeons", "Arena")
        local reads = setReads
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        actions.railMode("attributes")
        Flush()
        assert(callbacks.EQUIPMENT_SETS_CHANGED and setReads == reads + 1 and FindRow("Active set", lastRail) == "Arena")
        -- A rejected open must leave the row's outstanding read alone.
        reads = setReads
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        equipmentSets.unavailable = true
        actions.railMode("equipment")
        equipmentSets.unavailable = false
        assert(not runtime.setManager and runtime.dirtySets and setReads == reads)
        Flush()
        assert(setReads == reads + 1 and FindRow("Active set", lastRail) == "Arena")
        local function Reopen()
            local session, before = assert(runtime.setManager), setReads
            Event(runtime, "EQUIPMENT_SETS_CHANGED")
            actions.contextAction({})
            assert(not runtime.setManager and runtime.dirtySets and callbacks.EQUIPMENT_SETS_CHANGED)
            if runtime.tab == "gear" then actions.contextAction({}) else actions.railMode("equipment") end
            local fresh = assert(runtime.setManager)
            assert(fresh ~= session and fresh.revision == 1 and setReads == before + 1 and runtime.paintJob.pending)
            Flush()
            assert(runtime.setManager == fresh and fresh.revision == 1 and setReads == before + 1)
        end
        actions.railMode("equipment")
        Reopen()
        actions.railMode("attributes")
        Row(false)
        Inactive()
        local add, remove, adds, removes = context.Event, context.RemoveEvent, 0, 0
        function context:Event(name, ...)
            if name == "EQUIPMENT_SETS_CHANGED" or name == "EQUIPMENT_SWAP_FINISHED" then adds = adds + 1 end
            return add(self, name, ...)
        end
        function context:RemoveEvent(name)
            if name == "EQUIPMENT_SETS_CHANGED" or name == "EQUIPMENT_SWAP_FINISHED" then removes = removes + 1 end
            return remove(self, name)
        end
        reads = setReads
        equipmentSets.unavailable = true
        actions.railMode("equipment")
        equipmentSets.unavailable = false
        Inactive()
        assert(adds == 0 and removes == 0 and setReads == reads)
        actions.railMode("equipment")
        actions.railMode("equipment")
        assert(adds == 2 and removes == 0 and setReads == reads + 1 and callbacks.EQUIPMENT_SETS_CHANGED and callbacks.EQUIPMENT_SWAP_FINISHED)
        Rename("Arena", "Raids")
        Rename("Raids", "Dungeons")
        reads = setReads
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        Event(runtime, "EQUIPMENT_SWAP_FINISHED")
        Flush()
        assert(setReads == reads + 1)
        for _, reopen in ipairs({ true, false }) do
            local before, gear = setReads, gearReads
            Event(runtime, "EQUIPMENT_SETS_CHANGED")
            Event(runtime, "PLAYER_EQUIPMENT_CHANGED", 1)
            actions.contextAction({})
            Inactive()
            assert(not runtime.dirtySets and runtime.paintJob.pending and runtime.dirtySlot == 1)
            Event(runtime, statEvent)
            if reopen then actions.railMode("equipment") end
            assert(runtime.dirtyPage and runtime.dirtyHeader and runtime.dirtySlot == 1)
            Flush()
            assert(setReads == before + (reopen and 1 or 0) and gearReads == gear + 1 and lastSlot == 1)
        end
        assert(adds == 4 and removes == 4)
        context.Event, context.RemoveEvent = add, remove
        Inactive()
        reads = setReads
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        Flush()
        assert(setReads == reads)
        Row(true)
        actions.railMode("equipment")
        -- Run only the queued appearance change first. The same session still needs its read.
        do
            local pane, before = assert(runtime.setManager), setReads
            Event(runtime, "EQUIPMENT_SETS_CHANGED")
            runtime.config.showEquipmentSetsInOverview = false
            runtime:Refresh()
            assert(runtime.appearanceJob.pending)
            Flush(runtime.appearanceJob)
            assert(not runtime.showSets and runtime.setManager == pane and runtime.dirtySets and setReads == before)
            Flush()
            assert(runtime.setManager == pane and pane.revision == 2 and setReads == before + 1)
        end
        assert(runtime.setManager and callbacks.EQUIPMENT_SETS_CHANGED)
        actions.railMode("attributes")
        Inactive()
        actions.railMode("equipment")
        local old = assert(runtime.setManager)
        locked = true
        Event(runtime, "PLAYER_REGEN_DISABLED")
        assert(not runtime.setManager and not callbacks.EQUIPMENT_SETS_CHANGED and not callbacks.EQUIPMENT_SWAP_FINISHED)
        locked = false
        Event(runtime, "PLAYER_REGEN_ENABLED")
        Flush()
        assert(runtime.setManager and runtime.setManager ~= old and callbacks.EQUIPMENT_SETS_CHANGED)
        actions.railMode("attributes")
        Inactive()
        runtime.config.showEquipmentTab = true
        runtime:Refresh()
        Flush()
        -- One event, then a different session before the shared paint. No bag event.
        actions.railMode("equipment")
        do
            local previous, before = assert(runtime.setManager), setReads
            equipmentSets.sets[0].name = "Raids"
            Event(runtime, "EQUIPMENT_SETS_CHANGED")
            assert(runtime.dirtySets and runtime.paintJob.pending and setReads == before)
            actions.tab("gear")
            local fresh = assert(runtime.setManager)
            assert(runtime.tab == "gear" and fresh ~= previous and fresh.selected.name == "Raids" and fresh.revision == 1)
            assert(setReads == before + 1 and runtime.paintJob.pending and not runtime.dirtySets)
            Flush()
            assert(runtime.setManager == fresh and fresh.revision == 1 and setReads == before + 1)
            assert(callbacks.EQUIPMENT_SETS_CHANGED and callbacks.EQUIPMENT_SWAP_FINISHED)
            equipmentSets.sets[0].name = "Dungeons"
            Event(runtime, "EQUIPMENT_SETS_CHANGED")
            Flush()
            assert(fresh.selected.name == "Dungeons" and fresh.revision == 2 and setReads == before + 2)
        end
        currentSet = nil
        Reopen()
        assert(runtime.setName == false)
        currentSet = 0
        reads = setReads
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        Flush()
        assert(runtime.setName == "Dungeons" and setReads == reads + 1)
        assert(runtime.tab == "gear" and runtime.setManager and callbacks.EQUIPMENT_SETS_CHANGED)
        actions.contextAction({})
        assert(not runtime.setManager and callbacks.EQUIPMENT_SETS_CHANGED and callbacks.EQUIPMENT_SWAP_FINISHED)
        actions.tab("overview")
        Inactive()
        Row(true)
        -- A second change after the fresh read, still before the original paint, is new work.
        reads = setReads
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        actions.tab("gear")
        assert(setReads == reads + 1 and not runtime.dirtySets and runtime.paintJob.pending)
        equipmentSets.sets[0].name = "Raids"
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        Flush()
        assert(setReads == reads + 2 and runtime.setManager.revision == 2 and runtime.setManager.selected.name == "Raids")
        equipmentSets.sets[0].name = "Dungeons"
        reads = setReads
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        actions.tab("overview")
        assert(not runtime.setManager and runtime.setName == "Dungeons" and setReads == reads + 1 and not runtime.dirtySets)
        Flush()
        assert(setReads == reads + 1 and FindRow("Active set", lastRail) == "Dungeons")
        Row(false)
        Inactive()
        runtime.config.showEquipmentTab = previousGearTab
        runtime:Refresh()
        Flush()
    end
    local initialCustom = runtime.config.customTabs
    runtime.config.customTabs = assert(ns.Host.CharacterTabs.Encode({ { id = "custom8", name = "Sets", cards = {
        { title = "Gear", rows = { { source = "equipmentSets", label = "My set" } } },
    } } }))
    runtime:Refresh()
    Flush()
    local equipmentBeforeSetTab = gearReads
    actions.tab("custom8")
    assert(FindRow("My set", lastReport) == "Dungeons" and lastReport[1].rows[1].action == "equipmentSets"
        and callbacks.EQUIPMENT_SETS_CHANGED and gearReads == equipmentBeforeSetTab,
        "custom source did not reuse the manager or scanned equipped items")
    local reads = setReads
    Event(runtime, "EQUIPMENT_SETS_CHANGED")
    Event(runtime, "EQUIPMENT_SWAP_FINISHED")
    Flush()
    assert(setReads == reads + 1, "set events did not coalesce")
    currentSet = nil
    Event(runtime, "PLAYER_EQUIPMENT_CHANGED", 1)
    Flush()
    assert(FindRow("My set", lastReport) == "No equipment set equipped" and gearReads == equipmentBeforeSetTab,
        "changing a single slot did not invalidate the active set independently of the gear model")
    currentSet = 0
    actions.group("equipmentSets", {})
    assert(runtime.view.setManager and not setMenu, "custom row did not open the inline set pane")
    runtime.config.customTabs, runtime.config.showEquipmentSetsInOverview, runtime.config.showEquipmentTab = initialCustom, nil, true
    runtime:Refresh()
    Flush()

    local gearActions = ns.GearActions
    do
        local existing = equipmentSets.sets
        equipmentSets.sets = {}
        actions.tab("gear")
        local pane = assert(runtime.view.setManager, "empty Equipment tab did not open the set manager directly")
        assert(#pane.rows == 0 and pane.canCreate and pane.selected == nil and not setMenu)
        local draft = assert(gearActions.BeginEditor(pane))
        assert(not gearActions.SubmitEditor(draft, "  ", 135001) and not next(equipmentSets.sets))
        assert(gearActions.SubmitEditor(draft, "  First Set  ", 135001) and not setMenu,
            "the first set could not be made without a menu")
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        Flush()
        assert(pane.selected.name == "First Set" and pane.selected.icon == 135001)
        equipmentSets.sets = existing
    end

    equipmentSets.unavailable = true
    actions.tab("gear")
    assert(not runtime.view.setManager and FindRow("Active set", lastRail) == "Dungeons", "a locked equipment manager opened")
    equipmentSets.unavailable = false
    actions.tab("gear")
    local manager = assert(runtime.view.setManager, "the Equipment tab did not open the inline manager")
    assert(manager.selectedID == 0 and lastContext == "Equipment check" and callbacks.BAG_UPDATE_DELAYED
        and manager.rows[1].id == 0 and manager.rows[1].equipped
        and manager.rows[2].id == 1 and not manager.rows[2].equipped, "the manager did not show the native sets")
    gearActions.Select(manager, manager.rows[2])
    assert(manager.selectedID == 1 and manager.selected == manager.rows[2])
    local beforeUses = setUses
    locked = true
    gearActions.Equip(manager, manager.selected)
    locked = false
    equipmentSets.casting = "Hearthstone"
    gearActions.Equip(manager, manager.selected)
    equipmentSets.casting = nil
    equipmentSets.lockedItem = true
    gearActions.Equip(manager, manager.selected)
    equipmentSets.lockedItem = nil
    assert(setUses == beforeUses, "the manager ignored a swap restriction")
    gearActions.Equip(manager, manager.selected)
    assert(setUses == beforeUses + 1 and equippedSet == 1, "the manager did not use Blizzard's equipment set")
    local beforeFresh, beforeInventory = setReads, gearReads
    Event(runtime, "EQUIPMENT_SETS_CHANGED")
    Event(runtime, "EQUIPMENT_SWAP_FINISHED")
    Flush()
    assert(manager.selected.equipped and not manager.rows[1].equipped and setReads == beforeFresh + 1
        and gearReads == beforeInventory, "swap did not refresh the sets once without scanning gear")
    equipmentSets.sets[0].missing = 1
    Event(runtime, "BAG_UPDATE_DELAYED")
    Flush()
    assert(manager.rows[1].missing == 1 and setReads == beforeFresh + 2 and gearReads == beforeInventory,
        "moving a set item did not refresh missing items independently of equipped slots")
    gearActions.Save(manager, manager.selected)
    local pendingSave = assert(equipmentSets.setQuestion).callback
    actions.contextAction({})
    assert(not runtime.view.setManager and not callbacks.BAG_UPDATE_DELAYED and not equipmentSets.setQuestion
        and lastContext == "Equipment set: PvP")
    do -- a selected slot keeps its bag list current, whatever selected or suspended it
        local slot, bagItem = runtime.gear.rows[1].slot, "First helm"
        local oldContainer, oldItem, oldSlots = C_Container, C_Item, GetInventoryItemsForSlot
        GetInventoryItemsForSlot = function(wanted, items) if wanted == slot then items[42] = true end end
        EquipmentManager_GetLocationData = function() return { isBags = true, bag = 0, slot = 3 } end
        C_Container = { GetContainerItemLink = function() return "item:1:[" .. bagItem .. "]" end,
            GetContainerItemInfo = function() return nil end }
        C_Item = { GetItemInfo = function(link) return link:match("%[(.-)%]") end }
        local function Follows(name, stage)
            bagItem = name
            Event(runtime, "BAG_UPDATE_DELAYED")
            Flush()
            assert(lastRail[#lastRail].rows[1].label == name, "'Equip from bags' went stale after " .. stage)
        end
        actions.slot(slot)
        Follows("Second helm", "a slot click")
        locked = true
        Event(runtime, "PLAYER_REGEN_DISABLED")
        assert(not callbacks.BAG_UPDATE_DELAYED, "a selected slot listened to bags in combat")
        locked = false
        Event(runtime, "PLAYER_REGEN_ENABLED")
        Follows("Third helm", "combat")
        actions.slot(slot)
        assert(not callbacks.BAG_UPDATE_DELAYED, "a deselected slot kept its bag listener")
        actions.group(slot)
        Follows("Fourth helm", "a row click")
        actions.tab("overview")
        assert(not callbacks.BAG_UPDATE_DELAYED, "leaving the tab kept the bag listener")
        actions.slot(slot)
        for _, shown in ipairs({ false, true }) do
            runtime.config.showEquipmentSetsInOverview = shown
            runtime:Refresh()
            Flush()
            Follows("Helm " .. tostring(shown), "a settings change")
        end
        runtime.config.showEquipmentSetsInOverview = nil
        GetInventoryItemsForSlot, EquipmentManager_GetLocationData, C_Container, C_Item = oldSlots, nil, oldContainer, oldItem
        actions.tab("gear")
        actions.contextAction({})
    end
    pendingSave()
    assert(not equipmentSets.sets[1].saved, "a stale save mutated a set after closing the manager")
    assert(FindRow("Active set", lastRail) == "PvP", "the report did not retain the active set")
    actions.slot(runtime.gear.rows[1].slot)
    actions.contextAction({})
    local combatManager = assert(runtime.view.setManager)
    assert(runtime.slot == nil, "opening the manager retained an item detail that covers it")
    gearActions.Select(combatManager, combatManager.rows[2])
    equipmentSets.sets[1].slots, equipmentSets.ignoredSlots[2], equipmentSets.clearSaveMask = { [2] = true }, true, true
    gearActions.EditSlots({}, combatManager, combatManager.selected)
    assert(setMenu[1].text == "Ignored equipment slots" and setMenu[2].pick and not setMenu[2].children,
        "the ignored slots control opened another level instead of the checkboxes")
    setMenu[2].pick(setMenu[2].data)
    gearActions.Save(combatManager, combatManager.selected)
    equipmentSets.setQuestion.callback()
    local savedSlots = equipmentSets.sets[1].slots
    assert(equipmentSets.sets[1].saved and savedSlots[1] and savedSlots[2]
        and not equipmentSets.ignoredSlots[1] and equipmentSets.ignoredSlots[2],
        "toolbar save did not restore the whole native mask after the client cleared it")
    equipmentSets.clearSaveMask, equipmentSets.ignoredSlots[2] = nil, nil
    local draft = assert(gearActions.BeginEditor(combatManager))
    assert(draft.icons[1].id == 135001 and not gearActions.SubmitEditor(draft, "Dungeons", 135001))
    assert(gearActions.SubmitEditor(draft, "Inline set", draft.icons[1].id))
    Event(runtime, "EQUIPMENT_SETS_CHANGED")
    Flush()
    assert(combatManager.selectedID == 2 and combatManager.selected.icon == 135001,
        "creation did not use the chosen icon or select the new native set")
    gearActions.Manage({}, combatManager, combatManager.selected)
    local deleteInline = equipmentSets.FindMenu(setMenu, "Delete")
    deleteInline.pick(deleteInline.data)
    equipmentSets.setQuestion.callback()
    Event(runtime, "EQUIPMENT_SETS_CHANGED")
    Flush()
    assert(combatManager.selectedID == 1 and #combatManager.rows == 2, "deleting the selection did not return to the equipped set")
    locked = true
    Event(runtime, "PLAYER_REGEN_DISABLED")
    assert(not runtime.view.setManager and not callbacks.EQUIPMENT_SETS_CHANGED and not callbacks.BAG_UPDATE_DELAYED and lastContext == nil,
        "combat did not close and suspend the manager")
    runtime.view.glassLook = true
    beforeAppearance = appearancePaints
    locked = false
    Event(runtime, "PLAYER_REGEN_ENABLED")
    assert(appearancePaints > beforeAppearance, "combat exit did not force the character window to verify its native glass suppression")
    runtime.view.glassLook = nil
    gearActions.Equip(combatManager, combatManager.rows[1])
    assert(setUses == beforeUses + 1, "a manager action survived combat")
    local resumed = assert(runtime.view.setManager, "combat exit did not return to the open set manager")
    assert(resumed ~= combatManager and resumed.selectedID == 1 and lastContext == "Equipment check")
    local function OpenSetOptions(row)
        gearActions.Manage({}, resumed, row)
        return setMenu
    end
    local function Pick(entry) entry.pick(entry.data) end
    local savedSet = OpenSetOptions(resumed.rows[1])
    Pick(equipmentSets.FindMenu(savedSet, "Pick up for action bar"))
    assert(equipmentSets.setCursor == 0, "native equipment-set ID zero was not picked up")
    equipmentSets.setCursor = nil
    local function SpecOptions(menu)
        return equipmentSets.FindMenu(menu, "Assign specialization").children
    end
    local specs = SpecOptions(savedSet)
    if forever then
        equipmentSets.specGroups = 1
        specs = SpecOptions(OpenSetOptions(resumed.rows[1]))
        assert(#specs == 3 and specs[1].text == "None" and specs[2].text == "Primary"
            and specs[3].text == "Secondary" and specs[3].enabled == false,
            "Forever must show both talent groups and disable the locked secondary group")
        Pick(specs[2])
        assert(equipmentSets.sets[0].spec == 1, "Primary did not use talent group index 1")

        equipmentSets.specGroups = 2
        specs = SpecOptions(OpenSetOptions(resumed.rows[1]))
        assert(specs[2].selected(specs[2].data) and specs[3].enabled ~= false,
            "Forever did not reflect the Primary assignment and the Secondary unlock")
        Pick(specs[3])
        assert(equipmentSets.sets[0].spec == 2, "Secondary did not use talent group index 2")
        specs = SpecOptions(OpenSetOptions(resumed.rows[1]))
        assert(specs[3].selected(specs[3].data), "Forever did not reflect the Secondary assignment")
    else
        assert(#specs == 4 and specs[1].text == "None" and specs[2].text == "Discipline"
            and specs[3].text == "Holy" and specs[4].text == "Shadow", "Retail did not show the class specializations")
        Pick(specs[4])
        assert(equipmentSets.sets[0].spec == 3, "Retail did not use the native specialization index")
        specs = SpecOptions(OpenSetOptions(resumed.rows[1]))
        assert(specs[4].selected(specs[4].data), "Retail did not reflect the Shadow assignment")
    end
    Pick(equipmentSets.FindMenu(specs, "None"))
    assert(equipmentSets.sets[0].spec == nil, "native spec assignment was not removed")

    equipmentSets.ignoredSlots[1] = true
    local raidDraft = assert(gearActions.BeginEditor(resumed))
    assert(gearActions.SubmitEditor(raidDraft, "  Raid  ", 134400))
    assert(equipmentSets.sets[2].name == "Raid" and equipmentSets.ignoredSlots[1], "create did not restore Blizzard's ignored slots")
    gearActions.ReleaseEditor(raidDraft)
    assert(not gearActions.SubmitEditor(raidDraft, "Stale", 134400), "a closed editor submitted a second time")
    Event(runtime, "EQUIPMENT_SETS_CHANGED")
    Flush()
    local raid = resumed.selected
    savedSet = OpenSetOptions(raid)
    local rename = assert(gearActions.BeginEditor(resumed, raid))
    assert(gearActions.SubmitEditor(rename, "Raid B", 135001))
    assert(equipmentSets.sets[2].name == "Raid B" and equipmentSets.sets[2].icon == 135001,
        "the edit form did not change name and icon together")
    Pick(equipmentSets.FindMenu(savedSet, "Delete"))
    assert(equipmentSets.sets[2], "stale menu acted on a renamed set")
    Event(runtime, "EQUIPMENT_SETS_CHANGED")
    Flush()
    savedSet = OpenSetOptions(resumed.selected)
    Pick(equipmentSets.FindMenu(savedSet, "Delete"))
    locked = true
    equipmentSets.setQuestion.callback()
    assert(equipmentSets.sets[2], "queued delete wrote in combat")
    locked = false
    equipmentSets.setQuestion.callback()
    assert(not equipmentSets.sets[2], "confirmed delete missed the native set")
    actions.tab("reputation")
    assert(lastGroup == "reputation" and callbacks.UPDATE_FACTION and not callbacks.UNIT_STATS)
    assert(not callbacks.QUEST_TURNED_IN, "plain Reputation listens to Paragon reward events")
    assert(reputationConfig == runtime.config, "the live Reputation tab did not receive profile settings")
    local reputationReads = groupReads
    runtime.config.reputationBarHeight, runtime.config.reputationBarColor = 6, "14a0ff"
    runtime:Refresh()
    Flush()
    assert(groupReads == reputationReads, "a bar style edit reread the faction list")
    runtime.config.showReputationBars, runtime.config.reputationGoal, runtime.config.reputationValue = true, 8, 3
    runtime:Refresh()
    Flush()
    assert(groupReads == reputationReads + 1, "the current Reputation tab ignored data settings")
    assert(callbacks.QUEST_TURNED_IN, "detailed Reputation omitted reward updates")
    runtime.config.showReputationBars, runtime.config.reputationGoal, runtime.config.reputationValue = false, 1, 1
    runtime:Refresh()
    Flush()
    assert(not callbacks.QUEST_TURNED_IN, "disabling detailed Reputation retained reward updates")
    local beforeSets = setReads
    Event(runtime, "EQUIPMENT_SETS_CHANGED")
    Flush()
    assert(setReads == beforeSets and not callbacks.EQUIPMENT_SETS_CHANGED, "inactive tab listened to set updates")
    local beforeGroups = groupReads
    actions.group("Alliance")
    Flush()
    assert(groupReads == beforeGroups and runtime.reputations.closed.Alliance, "folding a group reread the native list")
    local beforeFits, beforeChrome = screenFits, chromeRefreshes
    CharacterFrame.scripts.OnSizeChanged()
    CharacterFrame:SetPoint("CENTER")
    CharacterFrame:SetScale(1)
    CharacterFrame:StopMovingOrSizing()
    Flush()
    assert(screenFits == beforeFits, "the inherited wide host rescheduled a detached layout on native movement")
    assert(chromeRefreshes == beforeChrome + 1, "native movement did not coalesce the chrome refresh")
    local beforeClose = gearReads
    Event(runtime, "PLAYER_EQUIPMENT_CHANGED", 1)
    Press("C")
    assert(not runtime.view.frame:IsShown() and not callbacks.UPDATE_FACTION and not callbacks.PLAYER_EQUIPMENT_CHANGED
        and gearReads == beforeClose, "native close retained Suite events or a queued equipment repaint")
    assert(openSounds == beforeSounds + 1, "changing tabs or closing replayed the opening sound")
    beforeAppearance = appearancePaints
    runtime:Refresh()
    Flush()
    assert(appearancePaints == beforeAppearance, "appearance update painted the closed window")
    if forever then
        locked = true
        InspectFrame_Show = RequestInspect
        Event(runtime, "ADDON_LOADED", "Blizzard_InspectUI")
        assert(hooks.InspectFrame_Show, "first combat load missed the inspect hook")
        InspectFrame.protected = true
        RequestInspect("target")
        InspectFrame:Show()
        Event(runtime, "INSPECT_READY", "A")
        Flush()
        context.CheckCustom(runtime)
        InspectFrame:Hide()
        context.CheckRestored()
        actions.close()
        InspectFrame.protected, locked = nil, false
        Event(runtime, "PLAYER_REGEN_ENABLED")
        Flush()
        assert(inspectGuildReads == 1)
        inspectGuildReads = 0
    end
    local beforeRequests = requests
    missingLinks = true
    RequestInspect("target")
    InspectFrame:Show()
    Event(runtime, "INSPECT_READY", "A")
    Flush()
    assert(InspectFrame:IsShown() and not runtime.view.frame:IsShown(), "replaced Inspect before links were readable")
    missingLinks = false
    RequestInspect("target")
    InspectFrame:Show()
    Event(runtime, "INSPECT_READY", "B")
    Flush()
    assert(InspectFrame:IsShown() and not runtime.view.frame:IsShown(), "accepted mismatched Inspect data")
    Event(runtime, "INSPECT_READY", "A")
    Flush()
    assert(requests == beforeRequests + 2 and not callbacks.INSPECT_READY, "issued or retained an Inspect request")
    assert(not InspectFrame:IsShown() and runtime.view.frame:IsShown() and lastKind == "inspect" and lastUnit == "target")
    assert(shownItemLevel == (forever and "29,38" or "31.25"),
        "Inspect must show the native average or the visible gear estimate as a decimal number")
    assert(lastTabs[1].id == "overview" and boundPreferences == preferences,
        "Inspect lost its independent tab order or free position")
    assert(callbacks.UNIT_AURA and callbacks.ADDON_RESTRICTION_STATE_CHANGED and not next(tickers)
        and auraReads == 1 and speedReads == 0 and not lastGearSummary[3], "unmounted Inspect polled speed")
    local readsBeforeSpeed = gearReads
    Event(runtime, "UNIT_AURA", "target", { addedAuras = {
        { spellId = secret, isHelpful = true }, { spellId = 111, isHelpful = false },
        { spellId = 112, isHelpful = true },
    }, updatedAuraInstanceIDs = { 77 } })
    assert(auraReads == 1 and speedReads == 0 and railPaints == 0, "unrelated auras refreshed travel")
    currentAura, currentSpeed = mountedAura, 14
    Event(runtime, "UNIT_AURA", "focus", { addedAuras = { mountedAura } })
    assert(not next(tickers), "a different unit started the ticker")
    Event(runtime, "UNIT_AURA", "target", { addedAuras = { mountedAura } })
    assert(lastGearSummary[3].label == "Speed" and lastGearSummary[3].value == "200%"
        and auraReads == 1 and speedReads == 1 and railPaints == 1, "mount addition did not show native current speed")
    Tick()
    assert(speedReads == 2 and railPaints == 1 and auraReads == 1, "unchanged speed repainted or scanned auras")
    currentSpeed = 16.1
    Tick()
    assert(lastGearSummary[3].value == "230%" and railPaints == 2 and gearReads == readsBeforeSpeed,
        "speed change did not stay within the summary rail")
    currentSpeed = secret
    Tick()
    assert(not lastGearSummary[3] and railPaints == 3, "secret speed leaked or kept a stale value")
    currentSpeed = 0
    Tick()
    assert(lastGearSummary[3].value == "0%" and railPaints == 4, "mounted standing speed was not shown")
    Event(runtime, "UNIT_AURA", "target", { removedAuraInstanceIDs = { 77 } })
    assert(auraReads == 1 and railPaints == 4, "unrelated aura removal rescanned travel")
    currentAura = nil
    Event(runtime, "UNIT_AURA", "target", { removedAuraInstanceIDs = { 5 } })
    assert(not lastGearSummary[3] and not next(tickers) and railPaints == 5 and auraReads == 2,
        "dismount left speed or a ticker active")
    currentAura, currentSpeed = mountedAura, 7
    Event(runtime, "UNIT_AURA", "target", { isFullUpdate = true })
    assert(lastGearSummary[3].value == "100%" and next(tickers), "full aura update did not recover mounting")
    Event(runtime, "ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Activating)
    assert(not lastGearSummary[3] and not next(tickers), "activating restrictions retained speed")
    Event(runtime, "UNIT_AURA", "target", { addedAuras = { mountedAura } })
    assert(not next(tickers), "aura restored speed before restrictions took effect")
    restricted = true
    Flush()
    assert(not lastGearSummary[3] and not next(tickers), "restricted mount retained speed")
    restricted = false
    Event(runtime, "ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Inactive)
    assert(lastGearSummary[3].value == "100%" and next(tickers), "public mount did not resume speed")
    actions.slot(1)
    assert(not callbacks.UNIT_AURA and not next(tickers), "item details retained travel work")
    actions.slot(1)
    assert(lastGearSummary[3].value == "100%" and next(tickers), "closing details did not resume travel")
    runtime.config.inspectTabOrder = "compare,gear,overview"
    runtime:Refresh()
    Flush()
    assert(lastTabs[1].id == "compare" and lastTabs[3].id == "overview", "Inspect tab order was not applied live")
    assert(not lastHeader.guild and inspectGuildReads == 1, "Inspect guild snapshot was not captured once")
    runtime.config.headerGuildVisible = true
    runtime:Refresh()
    Flush()
    assert(lastHeader.guild == "Inspect guild" and inspectGuildReads == 1, "Inspect preview settings reread native guild")
    runtime.config.headerGuildVisible = false
    assert(lastContext == "Blizzard Inspect")
    assert(runtime.view.ownRail == false, "Inspect offered the switcher for the player's own equipment sets")
    actions.tab("compare")
    assert(not callbacks.UNIT_AURA and not callbacks.ADDON_RESTRICTION_STATE_CHANGED and not next(tickers),
        "comparison retained travel work")
    assert(#lastReport == 1 and lastReport[1].rows[1].value == "18 > 24 - +6"
        and lastReport[1].rows[2].value == "20 > —", "comparison lost aligned slots or treated unknown as zero")
    assert(openSounds == beforeSounds + 1, "Inspect handoff replayed the native opening sound")
    do
        -- The player swaps the helm while the comparison is open.
        local read, ownReads, level = ns.Gear.Read, 0, 30
        ns.Gear.Read = function(reader, gear, unit, ...)
            read(reader, gear, unit, ...)
            if unit == "player" then gear.rows[1].level, ownReads = level, ownReads + 1 end
        end
        local before = snapshotReads
        Event(runtime, "PLAYER_EQUIPMENT_CHANGED", 1, true)
        Event(runtime, "PLAYER_EQUIPMENT_CHANGED", 16, false)
        Flush()
        assert(lastReport[1].rows[1].value == "30 > 24 - -6", "the comparison kept the old own item: " .. lastReport[1].rows[1].value)
        assert(ownReads == 1 and snapshotReads == before, "one swap read the own gear more than once or touched the snapshot")
        Event(runtime, "UNIT_MODEL_CHANGED", "target")
        Flush()
        assert(ownReads == 1, "an unrelated update read the own gear again")
        actions.tab("overview")
        assert(not callbacks.PLAYER_EQUIPMENT_CHANGED, "leaving the comparison kept its equipment listener")
        level = 18
        actions.tab("compare")
        assert(lastReport[1].rows[1].value == "18 > 24 - +6" and ownReads == 2)
        ns.Gear.Read = read
    end
    actions.slot(1, nil, "RightButton")
    assert(not usedSlot, "right clicking an inspected item used the player's slot")
    local beforeSnapshot = snapshotReads
    Event(runtime, "ITEM_DATA_LOAD_RESULT", 456, true)
    Event(runtime, "ITEM_DATA_LOAD_RESULT", 123, true)
    Event(runtime, "GET_ITEM_INFO_RECEIVED", 123, true)
    runtime.view:SetMinimized(true)
    Flush()
    assert(snapshotReads == beforeSnapshot and callbacks.PLAYER_TARGET_CHANGED and not callbacks.ITEM_DATA_LOAD_RESULT,
        "minimized Inspect kept painting or lost identity tracking")
    runtime.view:SetMinimized(false)
    assert(snapshotReads == beforeSnapshot + 1 and not callbacks.ITEM_DATA_LOAD_RESULT,
        "Inspect restore did not resolve cached snapshot data")
    assert(shownItemLevel == (forever and "29,62" or "31.25"),
        "Inspect must refresh its estimate when pending gear resolves and prefer the native average when available")
    do
        context.ownPending = 456
        Event(runtime, "PLAYER_EQUIPMENT_CHANGED", 1, true)
        Flush()
        assert(lastReport[1].rows[1].value == "— > 24" and runtime.ownGear.pending[456])
        local reads, snapshots, paints = gearReads, snapshotReads, runtime.view.reportPaints
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 999, true)
        assert(not runtime.paintJob.pending, "unrelated item queued a comparison")
        context.ownPending = nil
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 456, true)
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 456, true)
        Flush()
        assert(lastReport[1].rows[1].value == "18 > 24 - +6", "late player item left the comparison incomplete")
        assert(gearReads == reads + 1 and snapshotReads == snapshots and runtime.view.reportPaints == paints + 1,
            "player completion duplicated work or touched the snapshot")
        assert(not callbacks.ITEM_DATA_LOAD_RESULT and not callbacks.GET_ITEM_INFO_RECEIVED, "resolved comparison kept item events")

        context.ownGem = 777
        actions.tab("compare")
        assert(not callbacks.ITEM_DATA_LOAD_RESULT and not callbacks.GET_ITEM_INFO_RECEIVED,
            "gem data kept a complete comparison waiting")
        context.ownPending = 457
        actions.tab("compare")
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 777, true)
        assert(runtime.ownGear.pending[457] and not runtime.paintJob.pending, "gem data repainted the comparison")
        context.ownGem = nil
        assert(callbacks.GET_ITEM_INFO_RECEIVED and callbacks.ITEM_DATA_LOAD_RESULT)
        actions.tab("overview")
        assert(not callbacks.GET_ITEM_INFO_RECEIVED and not callbacks.ITEM_DATA_LOAD_RESULT, "hidden comparison kept item events")
        actions.tab("compare")
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 457, false)
        assert(not runtime.ownGear.pending[457] and not runtime.paintJob.pending and not callbacks.ITEM_DATA_LOAD_RESULT,
            "a failed player request retained work")
        context.ownPending = nil
    end
    actions.tab("overview")
    assert(lastGearSummary[3].value == "100%" and next(tickers), "returning to Overview did not resume mounted speed")
    runtime.view:SetMinimized(true)
    assert(not callbacks.UNIT_AURA and not next(tickers), "minimized Inspect retained travel work")
    context.portraits = 0
    Event(runtime, "UNIT_PORTRAIT_UPDATE", "target")
    assert(context.portraits == 1, "minimized Inspect missed a changed look")
    units.target = "B"
    Event(runtime, "PORTRAITS_UPDATED")
    assert(context.portraits == 1, "Inspect drew another player's portrait")
    Event(runtime, "PLAYER_TARGET_CHANGED")
    assert(not runtime.view.frame:IsShown(), "stale Inspect remained")
    units.target = "A"
    RequestInspect("target")
    InspectFrame:Show()
    Event(runtime, "INSPECT_READY", "A")
    Flush()
    assert(context.portraits == 2, "Inspect kept the portrait of the last opening")
    assert(next(tickers), "reopening Inspect did not resume mounted speed")
    do
        context.ownPending = 123
        actions.tab("compare")
        local reads, snapshots, paints = gearReads, snapshotReads, runtime.view.reportPaints
        context.ownPending = nil
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 123, true)
        Flush()
        assert(gearReads == reads + 1 and snapshotReads == snapshots + 1 and runtime.view.reportPaints == paints + 1,
            "a shared item ID did not refresh both sides once")
        assert(not callbacks.GET_ITEM_INFO_RECEIVED and lastReport[1].rows[1].value == "18 > 24 - +6")
        actions.tab("overview")
    end
    do
        -- Fail a real player link request before leaving Compare and closing Inspect.
        local oldID, oldLink = GetInventoryItemID, GetInventoryItemLink
        local oldItems, oldTooltips, oldTypes = C_Item, C_TooltipInfo, Enum.TooltipDataLineType
        local own = runtime.ownGear
        local link, loads = nil, 0
        C_Item, C_TooltipInfo, Enum.TooltipDataLineType = equipment.items, equipment.tooltips, {}
        C_Item.RequestLoadItemDataByID = function(id) assert(id == 457) loads = loads + 1 end
        GetInventoryItemID = function(_, slot) if slot == 1 then return 457 end end
        GetInventoryItemLink = function(_, slot) if slot == 1 then return link end end
        runtime.ownGear = EmptyGear()
        ns.Gear.Read = function(provider, model, unit, ...)
            if unit == "player" then return equipment.read(equipment.reader, model, unit, ...) end
            return gearFixture.Read(provider, model, unit, ...)
        end
        actions.tab("compare")
        assert(loads == 1 and runtime.ownGear.pending[457] and lastReport[1].rows[1].value == "— > 24")
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 457, false)
        assert(not runtime.ownGear.pending[457] and loads == 1)
        actions.tab("overview")
        local function NoItemDemand()
            return not next(runtime.ownGear.pending) and not callbacks.ITEM_DATA_LOAD_RESULT and not callbacks.GET_ITEM_INFO_RECEIVED
        end
        actions.tab("compare")
        assert(loads == 1 and NoItemDemand(), "returning to Compare revived a failed link")
        actions.tab("overview")
        -- Hiding the UI (Alt+Z, cinematics) hides UIParent: the view hears OnHide but keeps its own shown flag.
        runtime.view.frame.scripts.OnHide(runtime.view.frame)
        assert(not runtime.kind and not runtime.view.frame:IsShown() and not callbacks.UNIT_AURA and not next(tickers),
            "hiding the UI left a closed Inspect flagged shown or subscribed")
        local hiddenAppearance = appearancePaints
        runtime:Refresh()
        Flush()
        assert(appearancePaints == hiddenAppearance, "a settings refresh painted Inspect closed by the hidden UI")
        RequestInspect("target")
        InspectFrame:Show()
        Event(runtime, "INSPECT_READY", "A")
        Flush()
        assert(runtime.kind == "inspect" and runtime.view.frame:IsShown() and next(tickers), "Inspect did not reopen after a UI hide")
        assert(loads == 1, "the failed player request restarted outside Compare")
        actions.tab("compare")
        assert(loads == 2 and runtime.ownGear.pending[457], "reopening Inspect kept the failed player item request")
        link = "item:457:0:"
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 457, true)
        Flush()
        assert(loads == 2 and lastReport[1].rows[1].value == "27 > 24 - -3")
        -- Finish the target snapshot so only the two player slots can hold item events.
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 123, true)
        Flush()
        assert(not next(runtime.gear.pending) and NoItemDemand())
        local oldTexture = GetInventoryItemTexture
        local ids, links, requests = { 457, 458 }, {}, {}
        GetInventoryItemTexture = function(_, slot) if ids[slot] then return 135001 end end
        GetInventoryItemID = function(_, slot) return ids[slot] end
        GetInventoryItemLink = function(_, slot) return links[slot] end
        C_Item.RequestLoadItemDataByID = function(id) requests[id] = (requests[id] or 0) + 1 end
        local function Changed(slot)
            Event(runtime, "PLAYER_EQUIPMENT_CHANGED", slot, ids[slot] ~= nil)
            Flush()
        end
        Changed(1)
        assert(requests[457] == 1 and requests[458] == 1 and runtime.ownGear.pending[457] and runtime.ownGear.pending[458])
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 457, false)
        assert(not runtime.ownGear.pending[457] and runtime.ownGear.pending[458] and callbacks.GET_ITEM_INFO_RECEIVED)
        links[2] = "item:458:0:"
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 458, true)
        Flush()
        assert(lastReport[1].rows[1].value == "— > 24" and lastReport[1].rows[2].value == "27 > —")
        assert(requests[457] == 1 and requests[458] == 1 and NoItemDemand(), "the second success revived the failed link")
        Changed(1)
        assert(requests[457] == 1 and NoItemDemand(), "unchanged gear retried a failed link")

        ids[1] = nil
        Changed(1)
        assert(NoItemDemand() and not runtime.ownGear.rows[1].pendingItemID)
        ids[1] = 457
        Changed(1)
        assert(requests[457] == 2 and runtime.ownGear.pending[457] and callbacks.ITEM_DATA_LOAD_RESULT and callbacks.GET_ITEM_INFO_RECEIVED,
            "equipping the same item again did not start a fresh request")
        links[1] = "item:457:0:"
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 457, true)
        Flush()
        assert(NoItemDemand() and lastReport[1].rows[1].value == "27 > 24 - -3")
        -- Reverse the order. The first success must leave the other request active.
        links[1], links[2] = nil, nil
        Changed(2)
        assert(requests[457] == 3 and requests[458] == 2)
        links[2] = "item:458:0:"
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 458, true)
        Flush()
        assert(runtime.ownGear.pending[457] and not runtime.ownGear.pending[458] and callbacks.ITEM_DATA_LOAD_RESULT)
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 457, false)
        assert(NoItemDemand() and requests[457] == 3)
        ids[1] = 459
        Changed(1)
        assert(runtime.ownGear.pending[459] and requests[459] == 1 and callbacks.GET_ITEM_INFO_RECEIVED)
        links[1] = "item:459:0:"
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 459, true)
        Flush()
        assert(NoItemDemand() and lastReport[1].rows[1].value == "27 > 24 - -3")
        -- Both links are public, but neither item level is available yet.
        local levels = {}
        C_Item.GetDetailedItemLevelInfo = function(item) return levels[item] end
        ids[1], links[1], links[2] = 457, "item:457:0:", "item:458:1:"
        Changed(1)
        local gear = runtime.ownGear
        assert(not gear.missingLinks and gear.pending[457] and gear.pending[458])
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 457, false)
        assert(not gear.pending[457] and gear.pending[458] and callbacks.GET_ITEM_INFO_RECEIVED)
        levels[links[2]] = 27
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 458, true)
        Flush()
        assert(lastReport[1].rows[2].value == "27 > —" and NoItemDemand(), "a second success revived the unchanged linked item")
        actions.tab("overview")
        actions.tab("compare")
        assert(NoItemDemand(), "the same link revived on tab return")
        links[1] = "item:457:1:"
        Changed(1)
        assert(gear.pending[457] and callbacks.ITEM_DATA_LOAD_RESULT, "a different link with the same ID stayed suppressed")
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 457, false)
        assert(NoItemDemand() and not gear.missingLinks)
        ns.Gear.Close(reader, gear)
        Changed(1)
        assert(gear.pending[457] and callbacks.GET_ITEM_INFO_RECEIVED, "closing kept a failed linked item suppressed")
        levels[links[1]] = 28
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 457, true)
        Flush()
        assert(lastReport[1].rows[1].value == "28 > 24 - -4" and NoItemDemand())
        GetInventoryItemTexture = oldTexture
        actions.tab("overview")
        runtime.ownGear, ns.Gear.Read = own, gearFixture.Read
        GetInventoryItemID, GetInventoryItemLink = oldID, oldLink
        C_Item, C_TooltipInfo, Enum.TooltipDataLineType = oldItems, oldTooltips, oldTypes
    end
    local nativeRequest = requests
    inspectAllowed = secret
    actions.contextAction({})
    assert(requests == nativeRequest and runtime.view.frame:IsShown(), "unknown Inspect eligibility triggered a request")
    inspectAllowed = true
    actions.contextAction({})
    assert(requests == nativeRequest + 1 and not runtime.view.frame:IsShown() and not callbacks.INSPECT_READY,
        "native Inspect action did not issue exactly one native request")
    assert(not callbacks.UNIT_AURA and not next(tickers), "closing Inspect retained travel work")
    InspectFrame:Show()
    Event(runtime, "INSPECT_READY", "A")
    Flush()
    assert(InspectFrame:IsShown() and not runtime.view.frame:IsShown(), "explicit native Inspect was reintercepted")
    context.CheckRestored()
    InspectFrame:Hide()
    do
        local function InspectTarget(guid)
            RequestInspect("target")
            InspectFrame:Show()
            Event(runtime, "INSPECT_READY", guid)
            Flush()
        end
        local before, hides = requests, context.nativeHides
        context.targetCombat, units.target = true, secret
        RequestInspect("target")
        Event(runtime, "INSPECT_READY", "foreign")
        Flush()
        assert(not runtime.kind and callbacks.INSPECT_READY, "a foreign response consumed the hidden native request")
        InspectFrame:Show()
        Event(runtime, "INSPECT_READY", secret)
        Flush()
        assert(runtime.kind == "inspect" and not InspectFrame:IsShown(), "native-confirmed fighting target lost to restricted GUID")
        Event(runtime, "UNIT_MODEL_CHANGED", "target")
        Flush()
        assert(runtime.kind == "inspect", "a restricted GUID closed the same target on repaint")
        assert(runtime.name == "Inspect", "a restricted name leaked into the header")
        units.target = "A"
        Event(runtime, "UNIT_FLAGS", "target")
        Flush()
        assert(runtime.name == "target" and not next(context.inspectEvents) and next(tickers), "public header and travel did not recover")
        units.target = secret
        Tick()
        assert(runtime.kind == "inspect", "a mount tick closed the same target when its GUID became protected")
        Event(runtime, "PLAYER_TARGET_CHANGED")
        assert(not runtime.kind, "a different restricted target retained the old gear")

        units.target, missingLinks = "A", true
        InspectTarget("A")
        assert(InspectFrame:IsShown() and runtime.kind == "inspect", "cold links hid both the native cache and the combat snapshot")
        context.CheckCustom(runtime)
        for _, delay in pairs(context.timers) do assert(delay < 1, "long fights still expire the inventory listener") end
        if forever then assert(shownItemLevel == "—", "published a partial gear average") end
        context.ownPending = 456
        actions.tab("compare")
        context.ownPending = nil
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 456, true)
        Flush()
        assert(lastReport[1].rows[1].value == "18 > 24 - +6" and callbacks.ITEM_DATA_LOAD_RESULT
            and InspectFrame:IsShown(), "pending Inspect links blocked the player completion or lost target demand")
        actions.tab("overview")
        context.ownPending = 457
        actions.tab("compare")
        local coldReads = gearReads
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 999, true)
        Event(runtime, "UNIT_FLAGS", "player")
        Flush()
        assert(gearReads == coldReads, "unrelated item or unit retried the gear scan")
        missingLinks = false
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 123, true)
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 123, true)
        Flush()
        assert(runtime.kind == "inspect" and not InspectFrame:IsShown() and not next(context.inspectEvents)
            and gearReads == coldReads + 1 and requests == before + 2, "late combat links needed another Inspect request")
        context.CheckRestored()
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 123, true)
        Flush()
        assert(callbacks.GET_ITEM_INFO_RECEIVED and not next(runtime.gear.pending), "target completion dropped pending player items")
        context.ownPending = nil
        Event(runtime, "GET_ITEM_INFO_RECEIVED", 457, true)
        Flush()
        assert(lastReport[1].rows[1].value == "18 > 24 - +6" and not callbacks.GET_ITEM_INFO_RECEIVED)
        actions.tab("overview")
        Event(runtime, "PLAYER_REGEN_DISABLED")
        locked = true
        assert(runtime.kind == "inspect" and lastCombatRail and not lastContext and not next(tickers),
            "combat entry closed Inspect or retained unsafe controls")
        actions.tab("compare")
        assert(lastTab == "compare" and runtime.view.fixedReport, "Inspect comparison did not use the safe combat report")
        actions.tab("overview")
        actions.contextAction({})
        assert(requests == before + 2, "Inspect requested the native window in combat")
        actions.close()

        missingLinks = true
        InspectTarget("A")
        assert(runtime.kind == "inspect" and lastCombatRail and InspectFrame:IsShown(), "combat Inspect did not present readable gear")
        context.CheckCustom(runtime)
        missingLinks = false
        Event(runtime, "UNIT_INVENTORY_CHANGED", "target")
        Flush()
        assert(not context.inspectEvents.UNIT_FLAGS and not next(context.timers), "resolved slots continued scanning during combat")
        context.CheckCustom(runtime)
        locked, context.targetCombat = false, false
        Event(runtime, "PLAYER_REGEN_ENABLED")
        Flush()
        assert(runtime.kind == "inspect" and not lastCombatRail and not InspectFrame:IsShown() and lastContext == "Blizzard Inspect"
            and context.nativeHides == hides + 3 and requests == before + 3, "combat exit did not complete the same inspection")
        context.CheckRestored()
        actions.close()

        context.blank, context.targetCombat = true, true
        InspectTarget("A")
        context.CheckCustom(runtime)
        assert(runtime.gear.missingLinks and runtime.gear.rows[1].name == "Loading item…",
            "a blank combat reply showed empty slots instead of pending items")
        context.blank, context.targetCombat = false, false
        Event(runtime, "UNIT_FLAGS", "target")
        Flush()
        assert(runtime.kind == "inspect" and not InspectFrame:IsShown() and not runtime.gear.missingLinks
            and runtime.gear.rows[1].name == "Helm", "target combat exit did not recover the delayed response")
        actions.close()

        units.target = secret
        RequestInspect("target")
        InspectFrame:Show()
        Event(runtime, "INSPECT_READY", "A")
        Event(runtime, "INSPECT_READY", "B")
        Flush()
        assert(runtime.kind == "inspect")
        units.target = "B"
        Event(runtime, "PLAYER_TARGET_CHANGED")
        assert(not runtime.kind, "a second ready event attached the old snapshot to another target")

        locked, units.target = true, secret
        InspectTarget(secret)
        context.CheckCustom(runtime)
        InspectFrame:Hide()
        context.CheckRestored()
        InspectFrame.unit = nil
        units.target, locked = "A", false
        Event(runtime, "PLAYER_REGEN_ENABLED")
        Flush()
        assert(runtime.kind == "inspect" and runtime.name == "target" and not next(context.inspectEvents),
            "closing native Inspect in combat lost header recovery")
        actions.close()

        missingLinks = true
        InspectTarget("A")
        InspectFrame:Hide()
        missingLinks = false
        Event(runtime, "ITEM_DATA_LOAD_RESULT", 123, true)
        Flush()
        assert(not runtime.kind and not next(context.inspectEvents) and not next(context.timers), "native close retained a delayed Inspect")

        locked = true
        local slot = InspectFrame.child.child.child
        slot:Hide()
        InspectTarget("A")
        slot:Show()
        context.CheckCustom(runtime)
        actions.close()
        assert(not runtime.kind and InspectFrame.alpha == 0 and context.afterCombat,
            "closing custom Inspect in combat revealed its native window")
        InspectTarget("A")
        assert(not context.afterCombat, "repeat inspect inherited a stale close")
        context.CheckCustom(runtime)
        -- UIParent hides both children without clearing their shown flags.
        InspectFrame.scripts.OnHide(InspectFrame)
        runtime.view.frame.scripts.OnHide(runtime.view.frame)
        InspectFrame.scripts.OnShow(InspectFrame)
        assert(not InspectFrame.opening, "restoring UIParent faded native Inspect back into view")
        assert(InspectFrame.alpha == 0 and not InspectFrame.click and context.afterCombat, "UI hide exposed stale native Inspect")
        locked = false
        Event(runtime, "PLAYER_REGEN_ENABLED")
        Flush()
        assert(not runtime.kind and not InspectFrame:IsShown() and not context.afterCombat,
            "the hidden native window survived combat after custom Inspect closed")
        context.CheckRestored()

        locked = true
        InspectTarget("A")
        pad = true
        Event(runtime, "GAME_PAD_ACTIVE_CHANGED")
        assert(not runtime.kind and InspectFrame:IsShown() and not context.afterCombat, "gamepad lost its native Inspect")
        context.CheckRestored()
        InspectFrame:Hide()
        pad = false

        slot.protected = true
        context.names.target = { "Mira", "Stone" }
        InspectTarget("A")
        context.CheckCustom(runtime)
        assert(runtime.name == (forever and "Mira Stone" or "Mira"), "Inspect shows " .. runtime.name .. " for Mira Stone")
        context.names.target = nil
        InspectFrame:Hide()
        context.CheckRestored()
        actions.close()
        slot.protected = nil
        InspectModelFrame.protected = true
        InspectTarget("A")
        context.CheckCustom(runtime)
        assert(InspectModelFrame.wheel, "changed protected Inspect model controls")
        InspectModelFrame.modelAlpha = .4
        InspectFrame:Hide()
        assert(InspectModelFrame.modelAlpha == .4, "overwrote a later native model opacity change")
        actions.close()
        InspectModelFrame.protected, InspectModelFrame.modelAlpha = nil, .65
        context.CheckRestored()
        InspectModelFrame.forbidden = true
        InspectTarget("A")
        assert(runtime.kind == "inspect" and InspectModelFrame.modelAlpha == .65, "inaccessible model blocked custom Inspect")
        InspectFrame:Hide()
        actions.close()
        InspectModelFrame.forbidden = nil
        context.CheckRestored()
        local paper = InspectFrame.child
        paper.forbidden = true
        InspectTarget("A")
        assert(runtime.kind == "inspect" and InspectFrame.alpha == 0, "an inaccessible child cancelled custom Inspect")
        InspectFrame:Hide()
        actions.close()
        paper.forbidden = nil
        context.CheckRestored()
        locked = false
        Event(runtime, "PLAYER_REGEN_ENABLED")
        Flush()
    end
    Press("C")
    assert(openSounds == beforeSounds + 2, "reopening the player window did not replay its sound")
    -- The second value of UnitName is the surname on Forever and the realm on Retail.
    for _, case in ipairs({
        { "Torven", "Steinweg", "Torven Steinweg" }, { "Torven Steinweg", "Steinweg", "Torven Steinweg" }, { "Stein", "Stein", "Stein Stein" },
        { "Torven", "", "Torven" }, { "Torven", secret, "Torven" }, { "Torven", nil, "Torven" }, { secret, secret, "Character" },
    }) do
        context.names.player = case
        Event(runtime, "PLAYER_AVG_ITEM_LEVEL_UPDATE")
        Flush()
        local expected = (forever or rawequal(case[1], secret)) and case[3] or case[1]
        assert(runtime.name == expected, ("the own header shows %s instead of %s"):format(runtime.name, expected))
    end
    context.names.player = nil
    local beforeCancel = cancelledGestures
    local beforeCombatStats, beforeCombatCrit = statReads, critReads
    Event(runtime, "PLAYER_REGEN_DISABLED")
    assert(lastCombatRail and not FindRow("Crit") and FindRow("Health") == 595
        and statReads == beforeCombatStats and critReads == beforeCombatCrit,
        "stat restriction waited for lockdown or sampled combat stats")
    assert(runtime.view == hostedView and hostedView.frame:IsShown() and cancelledGestures == beforeCancel + 1
        and lastWindowAction == "scaleStop",
        "entering combat closed the hosted view or kept an old gesture")
    locked = true
    local nativeClick, nativeDrag = nativeSlots[13].scripts.OnClick, nativeSlots[16].scripts.OnDragStart
    NativeSlot(13, "OnClick")
    NativeSlot(16, "OnDragStart")
    assert(usedSlot == 13 and pickedSlot == 16 and nativeModel:IsVisible() and runtime.view.frame:IsShown(),
        "the same combat window lost native trinket, weapon or model behavior")
    usedSlot, pickedSlot = nil, nil
    NativeSlot(16, "OnReceiveDrag")
    assert(pickedSlot == 16 and nativeSlots[13].scripts.OnClick == nativeClick
        and nativeSlots[16].scripts.OnDragStart == nativeDrag, "Suite replaced a native slot script")
    actions.tab("gear")
    actions.group(1)
    assert(runtime.slot == 1 and lastRail[1].title == "Helm" and not usedSlot and not lastWithModel,
        "combat item details no longer belong to the same window")
    local beforeCombatRep = groupReads
    actions.tab("reputation")
    assert(groupReads == beforeCombatRep and not callbacks.UPDATE_FACTION and not callbacks.FACTION_STANDING_CHANGED,
        "opening Reputation in combat scanned factions or subscribed the search to updates")
    assert(lastTab == "reputation" and nativeModel:IsVisible(), "combat tab displaced the native viewport")
    local beforeNative = nativeToggles
    Press("C")
    assert(nativeToggles == beforeNative + 1 and not CharacterFrame:IsVisible() and not hostedView.frame:IsShown()
        and not runtime.kind and not presented, "native close left the hosted window or its footprint active")
    pad = true
    Press("C")
    assert(CharacterFrame:IsVisible() and hostedView.frame:IsShown() and runtime.view == hostedView
        and lastTab == "overview", "C did not reopen the same hosted panel in combat")
    pad = false
    Press("U")
    assert(CharacterFrame:IsVisible() and hostedView.frame:IsShown() and not nativeModel:IsVisible()
        and lastTab == "reputation" and lastGroup == "reputation", "Reputation routed to the native report in combat")
    actions.tab("gear")
    assert(not nativeModel:IsVisible() and lastTab == "gear" and lastReport,
        "a report backing pane did not keep the Suite equipment data available")
    itemWorn = true
    Event(runtime, "UPDATE_INVENTORY_DURABILITY")
    Flush()
    assert(#lastReport[#lastReport].rows == 2, "the Equipment tab does not list every item")
    actions.group("durability")
    local marked = lastReport[#lastReport].rows
    assert(#marked == 1 and marked[1].value == "Robe" and lastReport[1].rows[1].action == "durability",
        "the Equipment tab does not narrow its list to the marked items beside the row that clears it")
    actions.group("durability")
    assert(#lastReport[#lastReport].rows == 2, "a second click did not show all items again")
    itemWorn = false
    Event(runtime, "UPDATE_INVENTORY_DURABILITY")
    Flush()
    Press("C")
    assert(CharacterFrame:IsVisible() and hostedView.frame:IsShown() and nativeModel:IsVisible() and lastTab == "overview",
        "returning to PaperDoll lost the hosted view or native equipment")
    locked = false
    Event(runtime, "PLAYER_REGEN_ENABLED")
    assert(hostedView.frame:IsShown() and CharacterFrame:IsVisible(), "combat exit changed the active window")
    assert(not lastCombatRail and FindRow("Crit") == "1.00%" and FindRow("Armor") == 55,
        "public stats did not return after combat")
    if forever then
        local function CheckDisplay(label, format, expected, extra, groups)
            local value, row = FindRow(label, groups)
            assert(row and row.displayFormat == format and rawequal(value, expected)
                and rawequal(row.displayExtra, extra), "restricted " .. label .. " was lost or exposed to Lua")
        end
        Event(runtime, "ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Activating)
        secretStats = true -- The event precedes enforcement. The queued paint sees the new state.
        Flush()
        for _, label in ipairs({ "Strength", "Agility", "Stamina", "Intellect", "Spirit", "Armor" }) do
            CheckDisplay(label, "%d", secret)
        end
        CheckDisplay("Dodge", "%.2f%%", secret)
        CheckDisplay("Mana Regen", "%.2f/s", secret)
        CheckDisplay("Crit (Melee)", "%.2f%%", secret)
        CheckDisplay("Haste (Ranged)", "%.2f%% %+.2f%%", secret, 0)
        CheckDisplay("Defense", "%d (%+d)", 100, secret)
        assert(FindRow("Crit (Spells)") == "0.00%" and FindRow("Haste (Melee)") == "2.00%"
            and not FindRow("Crit") and not FindRow("Haste"), "restricted stats invented a combined total")
        local overview = ns.Pages.Overview({}, false, false)
        CheckDisplay("Spirit", "%d", secret, nil, overview)
        local definition = { cards = { { title = "Stats", rows = { { source = "spirit", label = "Custom Spirit" } } } } }
        local customPlan = ns.Pages.CustomPlan(definition)
        local custom = ns.Pages.Custom({}, customPlan, {}, false)
        CheckDisplay("Custom Spirit", "%d", secret, nil, custom)
        secretStats = false
        Event(runtime, "ADDON_RESTRICTION_STATE_CHANGED", 0, Enum.AddOnRestrictionState.Inactive)
        Flush()
        local spirit, spiritRow = FindRow("Spirit")
        assert(spirit == 50 and spiritRow.tooltip and not spiritRow.displayFormat and not spiritRow.displayExtra
            and FindRow("Crit") == "1.00%" and FindRow("Haste") == "2.00%" and FindRow("Defense") == 105
            and not FindRow("Crit (Melee)"), "restriction release kept a stale display row")
    end
    missingLinks = true
    RequestInspect("target")
    InspectFrame:Show()
    Event(runtime, "INSPECT_READY", "A")
    Flush()
    assert(hostedView.frame:IsShown() and InspectFrame:IsShown(), "failed Inspect handoff hid the character dock")
    missingLinks = false
    RequestInspect("target")
    InspectFrame:Show()
    Event(runtime, "INSPECT_READY", "A")
    Flush()
    assert(not hostedView.frame:IsShown() and runtime.view == runtime.inspectView, "Inspect did not claim its own view")
    assert(not runtime.layoutRoot and geometryReleased == 1 and not presented,
        "Inspect exposed the Suite model and equipment anchors on the visible stock CharacterFrame")
    runtime.config.hiddenInspectTabs = "overview"
    runtime:Refresh()
    Flush()
    assert(lastTab == "compare" and not callbacks.UNIT_AURA and not next(tickers),
        "hiding the Inspect home retained the old page or its work")
    runtime.config.hiddenInspectTabs = ""
    runtime:Refresh()
    Flush()
    actions.tab("overview")
    assert(lastTab == "overview", "restoring Inspect Overview did not reopen its page")
    actions.close()
    Flush()
    assert(hostedView.frame:IsShown() and CharacterFrame:IsVisible() and runtime.layoutRoot == CharacterFrame
        and presented == hostedView.frame, "closing Inspect did not resume the already visible character dock")
    Event(runtime, "PLAYER_REGEN_DISABLED")
    locked = true
    RequestInspect("target")
    InspectFrame:Show()
    Event(runtime, "INSPECT_READY", "A")
    Flush()
    assert(hostedView.frame:IsShown() and presented == hostedView.frame and InspectFrame:IsShown()
        and geometryReleased == 1, "lockdown exposed the detached player layout")
    locked = false
    Event(runtime, "PLAYER_REGEN_ENABLED")
    Flush()
    Flush()
    assert(runtime.kind == "inspect" and not InspectFrame:IsShown() and not runtime.layoutRoot
        and geometryReleased == 2, "combat exit did not complete the pending handoff")
    actions.close()
    Flush()
    assert(hostedView.frame:IsShown() and presented == hostedView.frame, "lost the player after combat Inspect")
    Event(runtime, "PLAYER_REGEN_DISABLED")
    locked = true
    RequestInspect("target")
    InspectFrame:Show()
    Event(runtime, "INSPECT_READY", "A")
    Flush()
    Press("C")
    assert(runtime.kind == "inspect" and not CharacterFrame:IsVisible() and geometryReleased == 2,
        "closing the player in combat did not resume the confirmed inspection")
    context.CheckCustom(runtime)
    locked = false
    Event(runtime, "PLAYER_REGEN_ENABLED")
    Flush()
    actions.close()
    Flush()
    assert(not CharacterFrame:IsVisible() and not runtime.kind, "Inspect reopened a player window closed in combat")
    Press("C")
    if forever then
        if not CharacterFrame:IsShown() then Press("C") end
        actions.tab("overview")
        itemWorn = true
        Event(runtime, "UPDATE_INVENTORY_DURABILITY")
        Flush()
        actions.group("durability")
        for _, layoutName in ipairs({ "list", "classic", "modern" }) do
            characterView = layoutName
            lastReport = nil
            runtime:Refresh()
            Flush()
            assert(runtime.view == hostedView and hostedView.characterView == layoutName,
                "open Suite character window ignored the profile's " .. layoutName .. " view")
            assert((lastReport ~= nil) == (layoutName == "list"), "the equipment list did not replace the model")
            assert(not lastReport or runtime.gear.auditFocus and #lastReport[#lastReport].rows == 2,
                "a mark from Overview hides items in the list view")
        end
    end
    runtime.config.mode = 1
    runtime:Refresh()
    assert(CharacterFrame:IsVisible() and not hostedView.frame:IsShown() and not callbacks.INSPECT_READY
        and geometryReleased == 3 and lastWindowAction == "release",
        "Basic stopped the native Character window or kept the custom geometry")
    Press("C")
    assert(not CharacterFrame:IsVisible() and not hostedView.frame:IsShown(), "Basic retained the Suite view")

    local beforeFallback = geometryApplied
    locked = true
    runtime.config.mode = 2
    runtime:Refresh()
    Press("C")
    assert(runtime.view == runtime.dockView and runtime.view.frame:IsShown() and geometryApplied == beforeFallback,
        "combat startup applied unprepared geometry or lost the native fallback")
    actions.tab("reputation")
    locked, context.fighting = false, true
    Event(runtime, "PLAYER_REGEN_ENABLED")
    context:EndCombat()
    assert(runtime.view == hostedView and runtime.view.frame:IsShown() and lastTab == "reputation"
        and geometryApplied == beforeFallback + 1 and not runtime.dockView.frame:IsShown(),
        "combat exit did not restore wide art and retain the selected tab")
    local beforeStock = geometryReleased
    Press("UnmappedFrame")
    assert(CharacterFrame:IsVisible() and not hostedView.frame:IsShown() and geometryReleased == beforeStock + 1
        and not runtime.layoutRoot, "an unmapped native subframe kept Suite anchors")
    Press("C")
    assert(runtime.view == hostedView and hostedView.frame:IsShown() and runtime.layoutRoot == CharacterFrame,
        "the Suite geometry did not return after visiting a stock subframe")
    actions.slot(1)
    assert(callbacks.BAG_UPDATE_DELAYED)
    Press("C")
    assert(not callbacks.BAG_UPDATE_DELAYED, "closing the panel kept the bag listener")
    do
        local api, requests = C_CurrencyInfo, 0
        local ready, request = api.IsAccountCharacterCurrencyDataReady, api.RequestCurrencyDataForAccountCharacters
        api.IsAccountCharacterCurrencyDataReady = function() return false end
        api.RequestCurrencyDataForAccountCharacters = function() requests = requests + 1 end
        Press("TokenFrame")
        assert(runtime.view == hostedView and lastTab == "currency" and lastGroup == "currency" and not nativeModel:IsVisible(),
            "opening Currency directly did not start the Suite report")
        local timeout = context:CurrencyTimeout()
        assert(timeout and requests == 1 and runtime.currencies.waiting, "missing currency timeout")
        actions.tab("reputation")
        assert(not context:CurrencyTimeout() and not runtime.currencies, "leaving Currency kept the request")
        ToggleCharacter("TokenFrame", true)
        Flush()
        assert(requests == 2 and context:CurrencyTimeout() == timeout, "reopening Currency did not reuse its timeout")
        actions.close()
        assert(not context:CurrencyTimeout() and not runtime.currencies, "closing the panel kept the request")
        api.IsAccountCharacterCurrencyDataReady, api.RequestCurrencyDataForAccountCharacters = ready, request
        Press("TokenFrame")
        actions.tab("reputation")
    end
    ToggleCharacter("TokenFrame", true)
    Flush()
    assert(runtime.view == hostedView and lastTab == "currency", "an explicit link to the already-open native pane was ignored")
    local function HoverGearTab(id)
        ns.Routing.HoverGearTab({
            id = id, view = hostedView,
            GetRect = function() return 10, 20, 50, 30 end,
            GetEffectiveScale = function() return 3 end,
            GetFrameStrata = function() return "HIGH" end,
            GetFrameLevel = function() return 551 end,
        })
    end
    local function NativeGearClick(id)
        HoverGearTab(id)
        assert(gearProxy:IsShown() and gearProxy:GetAttribute("type1") == "click"
            and gearProxy:GetAttribute("clickbutton1") == CharacterMicroButton
            and gearProxy:GetAttribute("useOnKeyDown") == false and gearProxy.point[2] == UIParent
            and gearProxy.point[4] == 15 and gearProxy.point[5] == 30 and gearProxy.width == 75 and gearProxy.height == 45,
            "gear route did not prepare a detached Blizzard click at the tab's scaled position")
        local before = nativeToggles
        gearProxy.scripts.PreClick(gearProxy)
        gearProxy:GetAttribute("clickbutton1"):Click()
        gearProxy.scripts.PostClick(gearProxy)
        Flush()
        assert(nativeToggles == before + 1 and not gearProxy:IsShown() and lastTab == id
            and runtime.view == hostedView and nativeModel:IsVisible(), "gear tab click did not restore the native model and slots")
    end
    NativeGearClick("overview")
    HoverGearTab("overview")
    assert(not gearProxy:IsShown(), "gear overlay could toggle an already-shown PaperDoll closed")
    Press("TokenFrame")
    HoverGearTab("gear")
    Event(runtime, "PLAYER_REGEN_DISABLED")
    assert(not gearProxy:IsShown(), "combat transition kept a prepared detached click")
    locked = true
    HoverGearTab("overview")
    assert(not gearProxy:IsShown(), "a detached gear click armed in combat")
    locked = false
    Event(runtime, "PLAYER_REGEN_ENABLED")
    Flush()
    NativeGearClick("gear")
    NativeSlot(13, "OnClick")
    assert(usedSlot == 13, "returning through Equipment lost the native trinket")
    Press("TokenFrame")
    local routeReads, routeOpens = gearReads, openSounds
    if forever then
        for _, route in ipairs({ { "SkillsFrame", "skills" }, { "PVPRankFrame", "pvp" }, { "StatisticsFrame", "statistics" } }) do
            Press(route[1])
            assert(runtime.view == hostedView and lastTab == route[2] and lastGroup == route[2],
                "Forever link routed to the wrong tab: " .. route[1])
        end
    end
    Press("U")
    assert(runtime.view == hostedView and lastTab == "reputation" and gearReads == routeReads and openSounds == routeOpens,
        "changing native reports reopened the Suite or reread equipment")
    Press("U")
    assert(not hostedView.frame:IsShown() and not CharacterFrame:IsShown(), "the same native report did not toggle closed")
    CharacterFrame:Show()
    Flush()
    assert(hostedView.frame:IsShown() and lastTab == "reputation", "reopening the last native report missed the Suite")
    for _, tab in ipairs(lastTabs) do assert(tab.id ~= "attributes", "Attributes tab must be opt-in") end
    runtime.config.showAttributesTab, runtime.config.showFullStats = true, false
    runtime:Refresh()
    Flush()
    for i, tab in ipairs(lastTabs) do
        if tab.id == "reputation" then assert(lastTabs[i + 1].id == "attributes") end
    end
    local attrsReads = gearReads
    actions.tab("attributes")
    assert(lastTab == "attributes" and lastReport[1].title == "Attributes" and callbacks[statEvent]
        and FindRow("Armor", lastReport) == 55 and not FindRow("Durability", lastReport),
        "Attributes report did not read the full sheet without equipment details")
    armor = 58
    Event(runtime, "PLAYER_EQUIPMENT_CHANGED", 1)
    Flush()
    assert(FindRow("Armor", lastReport) == 58 and gearReads == attrsReads,
        "Attributes ignored an equipment change or read the gear model")
    local beforeCombatArmor = armorReads
    Event(runtime, "PLAYER_REGEN_DISABLED")
    assert(lastTab == "attributes" and lastCombatRail and not callbacks[statEvent]
        and lastReport[2].title == "Full stats after combat" and armorReads == beforeCombatArmor,
        "Attributes did not suspend restricted reads on combat entry")
    locked = true
    Event(runtime, "UNIT_MAXHEALTH", "player")
    Flush()
    assert(lastCombatRail and armorReads == beforeCombatArmor, "a vital update read restricted stats")
    locked = false
    Event(runtime, "PLAYER_REGEN_ENABLED")
    Flush()
    assert(lastTab == "attributes" and not lastCombatRail and callbacks[statEvent]
        and FindRow("Armor", lastReport) == 58 and gearReads == attrsReads,
        "Attributes did not refresh in place after combat")
    actions.tab("reputation")
    assert(not callbacks.UNIT_STATS and not callbacks[statEvent], "hidden Attributes retained its event work")
    actions.tab("attributes")
    runtime.config.showAttributesTab = false
    runtime:Refresh()
    Flush()
    assert(lastTab == "overview" and lastRail[1].title == "At a glance" and not callbacks[statEvent],
        "hiding the selected Attributes tab did not restore Overview")
    ToggleCharacter("TokenFrame", true)
    CharacterFrame:Hide()
    Flush()
    assert(not hostedView.frame:IsShown(), "closing the native window replayed a queued link")

    local addedFrames = #frames
    local config = runtime.config
    config.homeTab = "reputation"
    local scans = gearReads
    Press("C")
    assert(lastTab == "reputation" and lastGroup == "reputation" and PaperDollFrame:IsVisible(),
        "C did not keep the native PaperDoll owner and open the configured home")
    assert(gearReads == scans and not callbacks.PLAYER_EQUIPMENT_CHANGED and not callbacks.UPDATE_INVENTORY_DURABILITY,
        "a report home read equipment or retained its events")
    assert(not callbacks.UNIT_INVENTORY_CHANGED and not callbacks.SOCKET_INFO_SUCCESS, "a report home retained socket events")
    actions.tab("gear")
    assert(lastTab == "gear" and nativeModel:IsVisible(), "an explicit Suite tab was redirected to the home")
    assert(gearReads == scans + 1 and callbacks.PLAYER_EQUIPMENT_CHANGED,
        "the equipment page did not acquire its deferred data and events")
    Press("C")
    Press("C")
    assert(lastTab == "reputation", "reopening C remembered the previous selection instead of its home")
    ToggleCharacter("PaperDollFrame", true)
    Flush()
    assert(lastTab == "overview", "an explicit native PaperDoll link did not open available Overview")
    actions.tab("reputation")
    config.hiddenTabs, config.showEquipmentTab = "gear,reputation", false
    runtime:Refresh()
    Flush()
    assert(lastTab == "overview" and not callbacks.UPDATE_FACTION, "hiding the active home left its report running")
    local beforeHidden = nativeToggles
    assert(controller.OpenCharacterPanelTab("gear") == false and nativeToggles == beforeHidden,
        "a hidden shortcut touched the native window")
    Press("U")
    assert(lastTab == "overview" and ReputationFrame:IsVisible(), "a hidden native report bypassed the visible home")
    Press("TokenFrame")
    assert(lastTab == "currency" and lastGroup == "currency", "an available direct native report was redirected")

    ToggleCharacter("PaperDollFrame", true)
    PaperDollFrame_SetSidebar(nil, 3)
    Flush()
    assert(equipmentSidebar:IsVisible() and not hostedView.frame:IsShown() and not runtime.layoutRoot,
        "the Planner's native equipment-manager fallback remained covered by the Suite")
    Press("C")
    local model, customTabs = MSUFSuite.CharacterTabs, {}
    local home = assert(model.Create(customTabs, "empty", "My home"))
    config.customTabs, config.homeTab, config.searchTabs = assert(model.Encode(customTabs)), home, home
    scans = gearReads
    locked = true
    Press("C")
    assert(lastTab == home and PaperDollFrame:IsVisible() and hostedView.frame:IsShown(),
        "C in combat did not open the custom home through the native owner")
    assert(not hostedView.tabSearch, "a custom search was attached while in combat")
    locked = false
    Event(runtime, "PLAYER_REGEN_ENABLED")
    Flush()
    assert(lastTab == home and gearReads == scans, "custom home changed or reread equipment across combat")
    assert(hostedView.tabSearch and hostedView.tabSearch.tab == home)
    config.searchTabs = ""
    runtime:Refresh()
    Flush()
    assert(not hostedView.tabSearch and not runtime.searchState, "disabling search did not update the open custom tab")
    do
        actions.tab("currency")
        local currency = assert(runtime.currencies)
        currency.query = "coin"
        local cached = lastReport
        locked = true
        Event(runtime, "PLAYER_REGEN_DISABLED")
        assert(not hostedView.tabSearch and hostedView.currencyCombat and not hostedView.fixedReport
            and lastReport == cached and currency.query == "coin", "combat lost cached currency rows or search")
        locked = false
        Event(runtime, "PLAYER_REGEN_ENABLED")
        assert(not hostedView.currencyCombat and currency.query == "coin")
        actions.tab(home)
    end
    config.customTabs, config.homeTab = "", home
    runtime:Refresh()
    Flush()
    assert(lastTab == "overview", "deleting the custom home left stale content selected")
    runtime.config = { mode = 2, hiddenTabs = "overview,gear", homeTab = "currency" }
    runtime:Refresh()
    Flush()
    assert(lastTab == "currency" and lastGroup == "currency", "profile replacement kept a hidden active tab")
    runtime.config = config
    config.hiddenTabs, config.showEquipmentTab = "", true
    runtime:Refresh()
    Flush()
    actions.tab("gear")
    assert(lastTab == "gear" and #frames == addedFrames, "restoring a tab created extra routing frames")
    local function QueueGear()
        Press("TokenFrame")
        HoverGearTab("gear")
        gearProxy.scripts.PreClick(gearProxy)
        gearProxy:GetAttribute("clickbutton1"):Click()
        gearProxy.scripts.PostClick(gearProxy)
    end
    QueueGear()
    ToggleCharacter("TokenFrame")
    ToggleCharacter("PaperDollFrame")
    Flush()
    assert(lastTab == "overview", "native pane switches replayed a stale gear request")
    QueueGear()
    config.mode = 1
    runtime:Refresh()
    config.mode = 2
    runtime:Refresh()
    Flush()
    assert(lastTab == "overview" and #frames == addedFrames, "stopping Suite replayed a stale gear request")
    do
        local shown = config.showEquipmentSetsInOverview
        config.showEquipmentSetsInOverview = false
        runtime:Refresh()
        Flush()
        actions.railMode("equipment")
        assert(runtime.setManager and callbacks.EQUIPMENT_SETS_CHANGED)
        Event(runtime, "EQUIPMENT_SETS_CHANGED")
        local reads = setReads
        Press("C")
        actions.railMode("equipment")
        actions.contextAction({})
        assert(not runtime.kind and not runtime.setManager and not callbacks.EQUIPMENT_SETS_CHANGED and setReads == reads)
        Press("C")
        assert(runtime.tab == "overview" and not runtime.setManager and not callbacks.EQUIPMENT_SETS_CHANGED)
        actions.railMode("equipment")
        assert(runtime.setManager)
        config.mode = 1
        runtime:Refresh()
        assert(not runtime.kind and not runtime.setManager and not callbacks.EQUIPMENT_SETS_CHANGED and not callbacks.EQUIPMENT_SWAP_FINISHED)
        config.mode, config.showEquipmentSetsInOverview = 2, shown
        runtime:Refresh()
        Flush()
    end
    Press("C")
    do
        local bindings = MSUFSuite.CharacterBindings
        local function ApplyBinding(patch)
            for key, value in pairs(assert(patch)) do config[key] = value end
        end
        ApplyBinding(bindings.SetNativeTab(config, "reputation", "skills"))
        Press("U")
        assert(ReputationFrame:IsVisible() and lastTab == "skills", "native Reputation binding missed the mapped tab")
        ToggleCharacter("ReputationFrame", true)
        Flush()
        assert(lastTab == "reputation", "an explicit native Reputation link inherited the binding remap")
        Press("U")
        assert(not hostedView.frame:IsShown(), "the native toggle did not close its already-shown pane")
        Press("U")
        assert(lastTab == "skills", "native remap was lost after close")
        config.hiddenTabs = "skills"
        runtime:Refresh()
        Flush()
        assert(lastTab == "overview", "hiding a remapped destination did not return to Home")
        Press("U")
        Press("U")
        assert(lastTab == "overview", "a hidden native mapping did not resolve to Home")
        config.hiddenTabs = ""
        ApplyBinding(bindings.SetNativeTab(config, "currency", "statistics"))
        CharacterFrame:ToggleTokenFrame()
        Flush()
        assert(TokenFrame:IsVisible() and lastTab == "statistics", "the Blizzard Currency command missed its remap")
        assert(runtime:StatisticsVisible(), "the active statistics tab rejected its pending scan")
        local beforeStats = groupReads
        runtime:StatisticsReady()
        Flush()
        assert(groupReads == beforeStats + 1 and lastGroup == "statistics", "finished statistics never repainted")
        assert(controller.OpenCharacterPanelTab("currency"))
        Flush()
        assert(lastTab == "currency", "the Suite Currency link inherited the binding remap")
        assert(not runtime:StatisticsVisible(), "the previous statistics tab kept its scan alive")
        if forever then
            ApplyBinding(bindings.SetNativeTab(config, "pvp", "reputation"))
            Press("PVPRankFrame")
            assert(PVPRankFrame:IsVisible() and lastTab == "reputation", "Forever PvP binding missed its remap")
        end
        local tabID = assert(model.Create(customTabs, "empty", "Bound custom"))
        config.customTabs = assert(model.Encode(customTabs))
        ApplyBinding(bindings.SetSlot(config, 1, tabID))
        local customCommand = bindings.Slots[1].command
        local customLabel = "BINDING_NAME_" .. customCommand
        runtime:Refresh()
        Flush()
        assert(_G[customLabel]:find("Bound custom", 1, true), "a refreshed custom slot missed its Blizzard binding label")
        local beforeOpens = panelOpens
        local beforeReads = gearReads
        assert(controller.OpenBoundCharacterTab(customCommand))
        Flush()
        assert(panelOpens == beforeOpens + 1 and lastTab == tabID and gearReads == beforeReads,
            "a direct custom binding missed its exact tab or acquired equipment")
        assert(controller.OpenBoundCharacterTab("MSUFSUITE_CHARACTER_PVP"))
        Flush()
        assert(lastTab == "pvp", "the direct PvP command was unavailable")
        config.hiddenTabs = "pvp"
        locked = true
        local blockedOpens = panelOpens
        assert(not controller.OpenBoundCharacterTab(customCommand), "combat allowed a direct binding")
        locked, pad = false, true
        assert(not controller.OpenBoundCharacterTab(customCommand), "gamepad allowed a direct binding")
        pad, disabled = false, true
        assert(not controller.OpenBoundCharacterTab(customCommand), "a restricted Character panel allowed a direct binding")
        disabled = false
        assert(not controller.OpenBoundCharacterTab("MSUFSUITE_CHARACTER_PVP"), "a hidden bound tab opened")
        assert(not controller.OpenBoundCharacterTab(secret), "a secret binding command opened")
        assert(not controller.OpenBoundCharacterTab(bindings.Slots[2].command), "an unassigned slot opened")
        assert(panelOpens == blockedOpens and #frames == addedFrames, "a rejected binding touched native routing")
        config.customTabs = ""
        assert(not controller.OpenBoundCharacterTab(customCommand), "a deleted custom tab kept its binding route")
        config.hiddenTabs = ""
        CharacterFrame:Hide()
        Flush()
        assert(not bindingOwner and not callbacks.UPDATE_BINDINGS and not callbacks.ACTIVE_GAME_MODE_UPDATED,
            "default routes installed an override owner or event")
        config.customTabs = assert(model.Encode(customTabs))
        ApplyBinding(bindings.SetNativeTab(config, "professions", tabID))
        if not forever then
            ApplyBinding(bindings.SetNativeTab(config, "pvp", "pvp"))
            ApplyBinding(bindings.SetNativeTab(config, "statistics", "statistics"))
        end
        otherKeys["CTRL-F7"] = "ANOTHER_ADDON"
        runtime:Refresh()
        Flush()
        local professions = "MSUFSUITE_CHARACTER_FROM_PROFESSIONS"
        assert(overrideKeys.F7 == professions and not overrideKeys["CTRL-F7"] and bindingWrites == 1,
            "the opt-in Professions route missed a native key or overrode another owner")
        assert(overrideKeys.F8 == (not forever and "MSUFSUITE_CHARACTER_FROM_PVP" or nil))
        assert(overrideKeys.F9 == (not forever and "MSUFSUITE_CHARACTER_FROM_STATISTICS" or nil))
        assert(controller.OpenBoundCharacterTab(overrideKeys.F7))
        Flush()
        assert(lastTab == tabID, "a native shortcut could not open a custom tab without a direct slot")
        Event(runtime, "UPDATE_BINDINGS")
        assert(bindingWrites == 1, "an identical binding update rewrote routes")
        externalKeys.TOGGLEPROFESSIONBOOK[1] = "F6"
        Event(runtime, "UPDATE_BINDINGS")
        assert(not overrideKeys.F7 and overrideKeys.F6 == professions, "the override did not follow Blizzard's new key")
        if not forever then
            externalKeys.TOGGLESTATISTICS[1], externalKeys.TOGGLEPROFESSIONBOOK[1] = "F6", "F9"
            Event(runtime, "UPDATE_BINDINGS")
            assert(overrideKeys.F9 == professions and overrideKeys.F6 == "MSUFSUITE_CHARACTER_FROM_STATISTICS",
                "a reassigned key kept its previous override")
            externalKeys.TOGGLESTATISTICS[1], externalKeys.TOGGLEPROFESSIONBOOK[1] = "F9", "F6"
            Event(runtime, "UPDATE_BINDINGS")
        end
        locked = true
        SetBindingState("native")
        assert(not next(overrideKeys) and GetBindingAction("F6", true, 1) == "TOGGLEPROFESSIONBOOK",
            "the secure driver did not give Blizzard its combat shortcut")
        locked = false
        SetBindingState("suite")
        externalKeys.TOGGLEPROFESSIONBOOK[1], context.fighting = "F4", true
        Event(runtime, "PLAYER_REGEN_ENABLED")
        context:EndCombat()
        assert(overrideKeys.F4 == professions and not overrideKeys.F6, "stale key after combat")
        externalKeys.TOGGLEPROFESSIONBOOK[1] = "F6"
        Event(runtime, "UPDATE_BINDINGS")
        assert(overrideKeys.F6 == professions)
        pad = true
        Event(runtime, "GAME_PAD_ACTIVE_CHANGED")
        assert(not next(overrideKeys), "gamepad retained a shortcut it could not open")
        pad = false
        Event(runtime, "GAME_PAD_ACTIVE_CHANGED")
        assert(overrideKeys.F6 == professions)
        disabled = true
        Event(runtime, "ACTIVE_GAME_MODE_UPDATED")
        assert(not next(overrideKeys), "a restricted mode retained a shortcut it could not open")
        disabled = false
        Event(runtime, "ACTIVE_GAME_MODE_UPDATED")
        assert(overrideKeys.F6 == professions)
        config.customTabs = ""
        runtime:Refresh()
        assert(not overrideKeys.F6 and not controller.OpenBoundCharacterTab(professions))
        config.pvpBindingTab, config.statisticsBindingTab = "", ""
        runtime:Refresh()
        Flush()
        assert(not next(overrideKeys) and not bindingOwner.driver and not callbacks.UPDATE_BINDINGS and #frames == addedFrames + 1,
            "resetting the optional routes left a driver or listener, or created another owner")
    end
    runtime.config.mode = 1
    runtime:Refresh()
    assert(not controller.OpenBoundCharacterTab("MSUFSUITE_CHARACTER_OVERVIEW"), "Basic mode opened a Suite binding")
    local slot = MSUFSuite.CharacterBindings.Slots[1]
    assert(_G["BINDING_NAME_" .. slot.command] == slot.label, "Basic mode left a custom slot label behind")
    Press("U")
    assert(ReputationFrame:IsVisible() and not hostedView.frame:IsShown(), "Basic retained the Suite native routes")
    Press("U")
    assert(#UISpecialFrames == (forever and 2 or 1))
end

Run(false)
Run(true)
assert(context.nativeHides == 24) -- eleven completed handoffs and one deferred close per client
print("Character Panel: both clients, audit navigation, native equipment sets, Inspect comparison and native-hosted combat model and equipment passed")
