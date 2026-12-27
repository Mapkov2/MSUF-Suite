-- Action bar flyouts (MSUF_Suite_ActionBars/Flyouts.lua, FlyoutFrames.lua,
-- FlyoutAPI.lua; MSUF_Suite/Core/Catalog/ActionBarFlyouts.lua) against a
-- small client model, once for Retail and once for WoW Forever:
--  * presets per WoW version, data cleaning and UTF-8 safe names;
--  * nothing is created or listened to without a flyout;
--  * an account macro "/click MSUFSuiteFlyouts <id>" per flyout, placed on
--    the first empty button, and the slot and macro maps the opener reads;
--  * the opener's restricted handler, run as written: the button under the
--    mouse wins, else the first visible holder; toggle, size, the four
--    directions, the combat wait, closing after use;
--  * in combat nothing listens but the combat end: zero handler calls;
--  * "only what I carry", the bag food group and cursor drops.
local root = assert(arg[1], "repository root required")

local failures = {}
local function Check(ok, message)
    if not ok then failures[#failures + 1] = message end
end

------------------------------------------------------------------ client model
local World
local SECRET = {}

local Frame = {}
Frame.__index = Frame
local function Sink()
    return setmetatable({}, { __index = function(t, key)
        local method = function(self, ...) rawset(self, "last" .. key, { ... }) end
        rawset(t, key, method)
        return method
    end })
end

-- The regions of a protected (Secure template) frame inherit its protection:
-- in the lockdown they cannot move or resize (SimpleScriptRegionResizing and
-- SimpleRegion mark these IsProtectedFunction).
local LAYOUT_WRITES = { SetPoint = true, ClearAllPoints = true, SetAllPoints = true, SetSize = true, SetWidth = true,
    SetHeight = true, SetScale = true }
local function Protected(frame)
    return type(frame) == "table" and type(frame.template) == "string" and frame.template:find("Secure") ~= nil
end
local function InLockdown(owner)
    return World.lockdown and Protected(owner)
end
local function Region(parent)
    return setmetatable({ parent = parent }, { __index = function(t, key)
        local method = function(self, ...)
            assert(not (LAYOUT_WRITES[key] and InLockdown(self.parent)),
                "moved or resized a protected button's region in combat: " .. key)
            rawset(self, "last" .. key, { ... })
        end
        rawset(t, key, method)
        return method
    end })
end

local function NewFrame(kind, name, parent, template)
    -- A frame reference is an attribute, as in Blizzard's SecureHandlers.lua and RestrictedFrames.lua.
    local attrs = {}
    local refs = setmetatable({}, { __index = function(_, label) return attrs["frameref-" .. label] end })
    local frame = setmetatable({ kind = kind, name = name, parent = parent, template = template or "", attrs = attrs,
        shown = true, points = {}, scripts = {}, hooks = {}, refs = refs, width = 0, height = 0, events = {},
        wraps = {}, mouse = false }, Frame)
    if name then _G[name] = frame end
    World.frames[#World.frames + 1] = frame
    return frame
end
function Frame:SetSize(w, h) self.width, self.height = w, h end
function Frame:SetWidth(w) self.width = w end
function Frame:SetHeight(h) self.height = h end
function Frame:GetWidth() return self.width end
function Frame:GetHighlightTexture() return self.lastSetHighlightTexture[1] end
function Frame:GetPushedTexture() return self.lastSetPushedTexture[1] end
function Frame:CreateMaskTexture() return Region(self) end
function Frame:GetHeight() return self.height end
function Frame:SetFrameLevel(level) self.level = level end
function Frame:GetFrameLevel() return self.level or 1 end
function Frame:SetPoint(...) self.points[#self.points + 1] = { ... } end
function Frame:ClearAllPoints() self.points = {} end
function Frame:GetPoint(i) local p = self.points[i or 1] if p then return unpack(p) end end
function Frame:SetAllPoints() end
local function Run(frame, script, ...)
    if frame.scripts[script] then frame.scripts[script](frame, ...) end
    for _, hook in ipairs(frame.hooks[script] or {}) do hook(frame, ...) end
end
function Frame:Show()
    if self.shown then return end
    self.shown = true
    Run(self, "OnShow")
end
function Frame:Hide()
    if not self.shown then return end
    self.shown = false
    self.autoHide = nil
    Run(self, "OnHide")
end
function Frame:IsShown() return self.shown end
function Frame:SetShown(on) if on then self:Show() else self:Hide() end end
function Frame:IsVisible() return self.shown and (not self.parent or self.parent == UIParent or self.parent:IsVisible()) end
function Frame:SetAttribute(name, value)
    assert(not World.lockdown or self.restricted, "protected attribute write in combat: " .. tostring(name))
    self.attrs[name] = value
end
function Frame:GetAttribute(name) return self.attrs[name] end
function Frame:GetFrameRef(name) return self.refs[name] end
function Frame:HookScript(script, fn)
    self.hooks[script] = self.hooks[script] or {}
    table.insert(self.hooks[script], fn)
end
function Frame:SetScript(script, fn) self.scripts[script] = fn end
function Frame:GetScript(script) return self.scripts[script] end
function Frame:RegisterEvent(event) self.events[event] = true end
function Frame:UnregisterEvent(event) self.events[event] = nil end
function Frame:UnregisterAllEvents() self.events = {} end
function Frame:IsMouseOver() return self.mouse end
-- Restricted handles have no IsMouseOver; the secure snippet uses IsUnderMouse.
Frame.IsUnderMouse = Frame.IsMouseOver
function Frame:GetName() return self.name end
function Frame:GetParent() return self.parent end
function Frame:SetParent(parent) self.parent = parent end
function Frame:RegisterAutoHide(delay) self.autoHide = delay end
function Frame:UnregisterAutoHide() self.autoHide = nil end
function Frame:AddToAutoHide(other) self.autoHideWith = other end
function Frame:Clear()
    assert(self.kind == "Cooldown")
    self:Hide()
end
for _, name in ipairs({ "RegisterForClicks", "EnableMouse", "SetFrameStrata", "SetClampedToScreen", "SetHighlightTexture",
    "SetPushedTexture", "SetSwipeColor", "SetSwipeTexture", "SetHideCountdownNumbers", "SetCooldown", "SetCooldownFromDurationObject",
    "SetOwner", "SetItemByID", "SetSpellByID", "SetToyByItemID", "SetText", "SetAlpha", "SetIgnoreParentAlpha",
    "RegisterForDrag", "AddLine" }) do
    Frame[name] = function(self, ...) self["last" .. name] = { ... } end
end
function Frame:CreateTexture() return Region(self) end
function Frame:CreateFontString() return Sink() end

local function Fire(event, ...)
    local calls = 0
    for _, frame in ipairs(World.frames) do
        if frame.events[event] and frame.scripts.OnEvent then
            calls = calls + 1
            frame.scripts.OnEvent(frame, event, ...)
        end
    end
    World.handlerCalls = World.handlerCalls + calls
    return calls
end

local function RunTimers()
    while #World.timers > 0 do table.remove(World.timers, 1)() end
end

-- The restricted environment the snippets need, over the plain frames.
local function Snippet(body, env)
    local chunk = assert(loadstring(body))
    env.floor, env.tonumber = math.floor, tonumber
    env.SecureCmdOptionParse = function(text)
        assert(text == "[combat] 1; 0", "unexpected option text")
        return World.combat and "1" or "0"
    end
    env.GetActionInfo = GetActionInfo
    setfenv(chunk, env)
    World.restricted = true
    local a, b = chunk()
    World.restricted = false
    return a, b
end

local function Click(name, button)
    local frame = _G[name]
    assert(frame, "no frame " .. name)
    Run(frame, "PreClick", button, false)
    for _, f in ipairs(World.frames) do f.restricted = true end
    Snippet(frame.attrs._onclick, { self = frame, button = button, down = false })
    for _, f in ipairs(World.frames) do f.restricted = nil end
end

local function UseEntry(entry)
    local wrap = entry.wraps.OnClick
    for _, f in ipairs(World.frames) do f.restricted = true end
    local _, message = Snippet(wrap.pre, { self = entry, control = wrap.header })
    if message ~= nil then Snippet(wrap.post, { self = entry, control = wrap.header }) end
    for _, f in ipairs(World.frames) do f.restricted = nil end
end

local function NewWorld(forever)
    for _, frame in ipairs(World and World.frames or {}) do
        if frame.name then _G[frame.name] = nil end
    end
    World = { frames = {}, timers = {}, events = {}, handlerCalls = 0, combat = false, lockdown = false,
        bags = { [-2] = {}, [0] = {}, [1] = {}, [2] = {}, [3] = {}, [4] = {} }, items = {}, spells = {}, toys = {}, mounts = {},
        spellbooks = {}, season = {}, class = "WARRIOR",
        macros = {}, charMacros = {}, actions = {}, cursor = nil, triggered = {} }
    _G.MSUFSuiteFlyoutsDB = nil
    UIParent = NewFrame("Frame", "UIParent")
    GameTooltip = NewFrame("GameTooltip", "GameTooltip")
    function GameTooltip:SetOwner(owner) self.owner = owner end
    function GameTooltip:IsOwned(owner) return self.shown and self.owner == owner end
    function GameTooltip:SetBagItem(bag, slot) self.bag, self.slot = bag, slot end
    STANDARD_TEXT_FONT, NUM_BAG_SLOTS, NUM_TOTAL_EQUIPPED_BAG_SLOTS = "font", 4, nil
    KEYRING_CONTAINER = -2
    Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } }
    function wipe(t) for key in pairs(t) do t[key] = nil end return t end
    C_Timer = {
        After = function(_, fn) World.timers[#World.timers + 1] = fn end,
        NewTimer = function(_, fn)
            local cancelled
            World.timers[#World.timers + 1] = function() if not cancelled then fn() end end
            return { Cancel = function() cancelled = true end }
        end,
    }
    local callbacks = {}
    EventRegistry = {
        RegisterCallback = function(_, event, fn, owner)
            callbacks[event] = { fn = fn, owner = owner }
        end,
        UnregisterCallback = function(_, event, owner)
            if callbacks[event] and callbacks[event].owner == owner then callbacks[event] = nil end
        end,
        TriggerEvent = function(_, event)
            World.triggered[event] = (World.triggered[event] or 0) + 1
            if callbacks[event] then callbacks[event].fn() end
        end,
    }
    function SecureHandlerSetFrameRef(frame, name, ref) frame:SetAttribute("frameref-" .. name, ref) end
    function SecureHandlerExecute(frame, body) Snippet(body, { self = frame }) end
    function SecureHandlerWrapScript(frame, script, header, pre, post)
        frame.wraps[script] = { header = header, pre = pre, post = post }
    end
    return forever
end

------------------------------------------------------------------ item, spell, macro and action model
local function InstallClient()
    local W = World
    local function Count(id)
        local n = 0
        for _, bag in pairs(W.bags) do for _, stack in pairs(bag) do if stack.id == id then n = n + stack.count end end end
        return n
    end
    C_Item = {
        GetItemCount = function(id) return Count(id) end,
        GetItemIconByID = function(id) return 1000000 + id end,
        GetItemNameByID = function(id) return "Item" .. id end,
        GetItemInfoInstant = function(id)
            local info = W.items[id]
            if not info then return nil end
            return id, "", "", "", 1000000 + id, info.class or 0, info.sub or 5
        end,
        GetItemInfo = function(id)
            local info = W.items[id] or {}
            return "Item" .. id, "link", 1, info.level or 1, info.minimum or 1
        end,
        IsUsableItem = function(id) return (W.items[id] or {}).usable ~= false end,
        GetItemCooldown = function() return 0, 0, 1 end,
        RequestLoadItemDataByID = function() end,
    }
    C_Container = {
        GetContainerNumSlots = function(bag) return W.bags[bag] and 20 or 0 end,
        GetContainerItemID = function(bag, slot) local s = W.bags[bag] and W.bags[bag][slot] return s and s.id end,
        GetContainerItemLink = function(bag, slot) local s = W.bags[bag][slot] return s and s.link end,
        PickupContainerItem = function(bag, slot)
            assert(not W.combat and not W.cursor)
            W.cursor = { kind = "item", id = W.bags[bag][slot].id }
        end,
    }
    C_Spell = {
        GetSpellTexture = function(id) return 2000000 + id end,
        GetSpellName = function(id) return W.spells[id] and ("Spell" .. id) or nil end,
        GetSpellInfo = function(id) return { name = "Spell" .. id, iconID = 2000000 + id } end,
        GetSpellSubtext = function() end,
        GetSpellCooldownDuration = function() return nil end,
    }
    function IsPlayerSpell(id) return W.spells[id] == true end
    C_SpellBook = { IsSpellKnown = IsPlayerSpell, GetNumSpellBookSkillLines = function() return 0 end }
    C_ChallengeMode = { GetMapTable = function() return W.season end, GetMapUIInfo = function(id) return "Dungeon " .. id end }
    C_MythicPlus = { RequestMapInfo = function() end }
    function UnitClass() return World.class, World.class end
    function GetFlyoutInfo(id)
        local book = W.spellbooks[id]
        if book then return book.name, nil, #book, true end
    end
    function GetFlyoutSlotInfo(id, slot) return unpack(W.spellbooks[id][slot]) end
    function PlayerHasToy(id) return W.toys[id] == true end
    C_MountJournal = { GetMountInfoByID = function(id)
        local m = W.mounts[id]
        if not m then return nil end
        return "Mount" .. id, m.spell, 3000000 + id, false, true, 0, false, false, 0, false, m.collected
    end }
    local function All()
        local list = {}
        for i, m in ipairs(W.macros) do list[i] = m end
        return list
    end
    local function IndexOf(macro)
        for i, m in ipairs(W.macros) do if m == macro then return i end end
        for i, m in ipairs(W.charMacros) do if m == macro then return 120 + i end end
    end
    local function ByIndex(index)
        if index > 120 then return W.charMacros[index - 120] end
        return W.macros[index]
    end
    local function Sort() table.sort(W.macros, function(a, b) return a.name < b.name end) end
    function GetNumMacros() return #W.macros, #W.charMacros end
    function GetMacroInfo(index)
        local m = ByIndex(index)
        if m then return m.name, m.icon, m.body end
    end
    function GetMacroIndexByName(name)
        for _, m in ipairs(All()) do if m.name == name then return IndexOf(m) end end
        return 0
    end
    function CreateMacro(name, icon, body, perCharacter)
        assert(not W.lockdown, "CreateMacro in combat")
        assert(not perCharacter, "flyout macros are account-wide")
        local macro = { name = name, icon = icon, body = body }
        table.insert(W.macros, macro)
        Sort()
        W.created = (W.created or 0) + 1
        return IndexOf(macro)
    end
    function EditMacro(index, name, icon, body)
        local m = ByIndex(index)
        m.name, m.icon, m.body = name or m.name, icon or m.icon, body or m.body
        Sort()
        return IndexOf(m)
    end
    function DeleteMacro(index)
        local m = ByIndex(index)
        for slot, action in pairs(W.actions) do if action.macro == m then W.actions[slot] = nil end end
        for i, candidate in ipairs(W.macros) do if candidate == m then table.remove(W.macros, i) end end
    end
    function GetActionInfo(slot)
        local action = W.actions[slot]
        if not action then return nil end
        if action.macro then return "macro", IndexOf(action.macro), "" end
        return action.kind, action.id, ""
    end
    function GetActionText(slot)
        local action = W.actions[slot]
        return action and action.macro and action.macro.name or nil
    end
    function HasAction(slot) return W.actions[slot] ~= nil end
    C_ActionBar = { HasAction = HasAction, GetActionText = GetActionText }
    function PickupMacro(index) W.cursor = { kind = "macro", macro = ByIndex(index) } end
    function PickupAction(slot) W.cursor, W.actions[slot] = W.actions[slot], nil end
    function PlaceAction(slot)
        assert(not W.lockdown, "PlaceAction in combat")
        if not W.failPlacement then W.actions[slot], W.cursor = W.cursor, W.actions[slot] end
    end
    function ClearCursor() W.cursor = nil end
    function GetCursorInfo()
        local c = W.cursor
        if not c then return nil end
        if c.kind == "macro" then return "macro", IndexOf(c.macro) end
        if c.kind == "spell" then return "spell", 1, "spell", c.id end
        return c.kind, c.id
    end
    function IsModifiedClick(key)
        assert(key == "PICKUPACTION")
        return W.modified == true
    end
end

------------------------------------------------------------------ the Suite around the module
local function Load(forever)
    NewWorld(forever)
    InstallClient()
    local _, catalog = dofile(root .. "/tools/tests/suite_test_support.lua").CatalogDefaults(root, "actionbars", "ActionBars")
    local Suite = { Client = { isForever = forever, SupportsEvent = function() return true end },
        ActionBarFlyoutBorder = catalog.ActionBarFlyoutBorder, PlaceActionBarIcon = catalog.PlaceActionBarIcon }
    function Suite.IsCombatLocked() return World.lockdown end
    function Suite.InCombat() return World.combat end
    function Suite.ActionBarVisibilityMode(config, index) return config["bar" .. index .. "Visibility"] or 1 end
    assert(loadfile(root .. "/MSUF_Suite/Core/Catalog/ActionBarFlyouts.lua"))("MSUF_Suite", Suite)
    local S = {}
    S.Public = function(value) return value ~= SECRET end
    S.Finite = function(v) return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge end
    S.PublicText = function(v) return type(v) == "string" and v ~= "" and v or nil end
    Suite.Public, Suite.Finite, Suite.PublicText, Suite.Text = S.Public, S.Finite, S.PublicText, function(text) return text end
    assert(loadfile(root .. "/MSUF_Suite/Core/DungeonPortalBook.lua"))("MSUF_Suite", Suite)
    S.Text = function(text) return text end
    S.Print = function(text) World.feedback = text end
    S.CloseOwnedContextMenu, S.HideQuestion = function() end, function() end
    local function MenuNode()
        local node = {}
        function node:CreateButton(text, callback)
            local child = MenuNode()
            child.callback = callback
            self[text] = child
            return child
        end
        node.CreateCheckbox, node.CreateTitle, node.SetTooltip = node.CreateButton, function() end, function() end
        return node
    end
    S.ContextMenu = function(owner, build)
        World.menu = MenuNode()
        build(owner, World.menu)
    end
    S.Confirm = function(_, data) World.confirmDelete = data.callback end
    S.CreateFrame = function(kind, name, parent, template) return NewFrame(kind, name, parent, template) end
    dofile(root .. "/tools/tests/suite_test_support.lua").IconSampling(root, S)
    S.CreateTexture = function(parent) return Region(parent) end
    S.CreateFontString = function(parent)
        local region = Sink()
        region.parent = parent
        return region
    end
    S.PlaceEdges = function(edges, owner, width)
        assert(not InLockdown(owner), "placed a protected button's edges in combat")
        edges.width = width
    end
    S.SetStyledFont = function() end
    S.Dispatch = function(fn, ...) return fn(...) end
    local AB = {
        ENUM = { TOOLTIP = { ALWAYS = 1, OUT_OF_COMBAT = 2, NEVER = 3 }, BAR = { INDEPENDENT = 10 },
            VISIBILITY = { NEVER = 6 }, BORDER_ART = { BLIZZARD = 2 }, PROC_GLOW = { PIXEL = 2 } },
        Diagnostics = {}, records = {}, bars = {}, owned = {}, styleGen = 1,
        M = { active = true, config = { cooldownNumbers = true, borderSize = 1, borderExpansion = 0, borderScale = 100 } },
        BUTTONS = 12,
    }
    AB.grid = NewFrame("Frame")
    AB.grid.attrs.unlocked = true
    function AB.DecorationHost(rec) return rec.button end
    AB.Virtual = {
        SetFlyout = function(rec, name)
            rec.virtualAction = name and { kind = "macro", id = name }
            rec.button:SetAttribute("macro", name and GetMacroIndexByName(name))
            rec.button:SetAttribute("type", name and "macro")
            return true
        end,
        PickupNative = function(action) World.cursor = action end,
        UpdateFlyoutName = function()
            for _, rec in ipairs(AB.bars[10].buttons) do
                if rec.virtualAction then
                    local name = rec.virtualAction.id
                    AB.Virtual.SetFlyout(rec, GetMacroIndexByName(name) > 0 and name or nil)
                end
            end
        end,
    }
    function AB.BuildStyle()
        AB.style = { sr = 0, sg = 0, sb = 0, slotAlpha = .5, br = 1, bg = 1, bb = 1, ir = 1, ig = 1, ib = 1, cr = 1, cg = 1,
            cb = 1, wr = 0, wg = 0, wb = 0, swipeAlpha = .8, border = 1, zoom = .06, texts = {} }
        return AB.style
    end
    Suite.HostBridge = {
        WatchMenuAppearance = function(_, fn) World.repaint = fn end,
        MenuColor = function(token) return World.palette[token] end,
        MenuMaterial = function() return false end,
        MenuButton = function() return nil end,
        PaintIconSkin = function(button, look, width, height)
            assert(not InLockdown(button), "painted a protected button's icon skin in combat")
            button.skinPaints = (button.skinPaints or 0) + 1
            button.skinLook, button.skinWidth, button.skinHeight = look, width, height
            return look ~= nil
        end,
        ApplyIconShape = function(button, shape, anchor, cooldowns, icon, slot, hover, press)
            assert(not InLockdown(button), "shaped a protected button in combat")
            assert(anchor == button.icon and cooldowns[1] == button.cooldown and icon == anchor
                and slot == button.slot and hover == button.hover and press == button.press,
                "flyout shape was not applied to its icon, fills and cooldown")
            button.appliedShape = shape
            return shape
        end,
    }
    World.palette = { accent = { .24, .54, .72 }, panel = { .01, .02, .03 }, borderSoft = { .2, .3, .4 } }
    function AB.Available() return true end
    local first = { 1, 61, 49, 25, 37, 145, 157, 169, 13 }
    for index = 1, 10 do
        local bar = { index = index, buttons = {}, count = 12, key = { Tooltip = "bar" .. index .. "Tooltip" }, owned = true }
        bar.header = NewFrame("Frame", "Bar" .. index, UIParent)
        AB.bars[index] = bar
        for i = 1, 12 do
            local button = NewFrame("CheckButton", "Bar" .. index .. "Button" .. i, bar.header)
            button.width = 40
            local rec = { button = button, bar = bar, index = i, virtual = index == 10 }
            if first[index] then
                rec.slot, rec.base = first[index] + i - 1, first[index] + i - 1
                button.attrs.action = rec.slot
            end
            button.attrs.flyoutDirection = index == 4 and "LEFT" or "UP"
            bar.buttons[i], AB.records[button] = rec, rec
            AB.owned[#AB.owned + 1] = rec
        end
    end
    Suite.Safety = { IsForbidden = function(frame) return frame == GameTooltip and frame.forbidden end,
        CanAccessFrame = function(frame) return type(frame) == "table" end,
        HideOwnedTooltip = function(owner) if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end end }
    local P = { NS = Suite, Suite = S, ActionBars = AB }
    for _, file in ipairs({ "Decorations", "FlyoutSources", "FlyoutFrames", "Flyouts", "FlyoutAPI", "FlyoutEdit" }) do
        assert(loadfile(root .. "/MSUF_Suite_ActionBars/" .. file .. ".lua"))("MSUF_Suite_ActionBars", P)
    end
    return Suite, S, AB
end

local function EnterCombat()
    World.combat = true
    Fire("PLAYER_REGEN_DISABLED")
    World.lockdown = true
end
local function LeaveCombat()
    World.lockdown = false
    World.combat = false
    Fire("PLAYER_REGEN_ENABLED")
end
local function Stack(bag, slot, id, count) World.bags[bag][slot] = { id = id, count = count } end

------------------------------------------------------------------ data
local function DataCases(Suite, forever)
    local Data = Suite.ActionBarFlyouts
    assert(Data.Preset("bagFood") and Data.Preset("potions") and Data.Preset("bandages"))
    assert(Data.Preset("hearthstones") and Data.Preset("engineering"))
    if forever then
        assert(Data.Preset("keys") and not Data.Preset("keystone") and not Data.Preset("dungeonSeason"))
        assert(Data.Preset("vendorDrinks"))
        local cooking = Data.Preset("cooking")
        Check(#cooking.entries == #Suite.ForeverCookedFood and #cooking.entries == 100, "Cooking preset lost entries")
        Check(Data.Preset("vendorFood").entries[1].id == 8932, "vendor food is not best first")
    else
        assert(Data.Preset("keystone") and Data.Preset("dungeonSeason") and not Data.Preset("keys"))
        assert(not Data.Preset("vendorFood") and not Data.Preset("vendorDrinks") and not Data.Preset("cooking"))
    end
    for _, preset in ipairs(Data.Presets()) do
        Check(Data.CleanName(preset.flyoutName) == preset.flyoutName, preset.key .. ": preset name is not a valid macro name")
    end
    Check(Data.CleanName("  Essen\nund Trinken mit Käse  ") == "Essen und Trinke", "names are not cut to 16 characters")
    Check(Data.CleanName("äöüäöüäöüäöüäöüäöü") == "äöüäöüäöüäöüäöüä", "a cut name broke a UTF-8 character")
    Check(Data.CleanName("   ") == nil and Data.CleanName(5) == nil, "empty names were accepted")
    local store = Data.CleanStore({ nextID = 2, list = {
        { id = 1, name = "A", entries = { { kind = "item", id = 5 }, { kind = "item", id = 5 }, { kind = "nope", id = 1 },
            { kind = "bag", id = "food" }, { kind = "bag", id = "gold" }, { kind = "macro", id = "" } } },
        { id = 1, name = "Duplicate" }, { id = 7, name = "" }, { id = 9, name = "B", owned = false } } })
    Check(#store.list == 2 and store.nextID == 10, "store cleaning kept invalid flyouts or lost the next id")
    Check(#store.list[1].entries == 2 and store.list[1].owned == true and store.list[2].owned == false,
        "entry cleaning kept invalid or duplicate entries")
end

------------------------------------------------------------------ runtime
local function Listening()
    local events = {}
    for _, frame in ipairs(World.frames) do
        for event in pairs(frame.events) do events[#events + 1] = event end
    end
    table.sort(events)
    return events
end

local function NoFlyout(AB, client, other)
    AB.Flyouts.Start()
    local saved = rawget(_G, "MSUFSuiteFlyoutsDB")
    Check(type(saved) == "table" and type(saved[client]) == "table", "the saved table was not opened")
    Check(saved and saved[client] and #saved[client].list == 0, "a fresh account has flyouts")
    Check(saved and saved[other] == nil, "the other WoW version's list was touched")
    Check(rawget(_G, AB.FlyoutFrames.OPENER) == nil, "the opener exists without a flyout")
    Check(#Listening() == 0, "something listens without a flyout: " .. table.concat(Listening(), ","))
end

-- A food flyout: only carried items, best first; placed on bar 2's first
-- empty button; opens there, above the button, at its size.
local function FoodFlyout(S, AB, forever)
    local API = S.ActionBarFlyouts
    Stack(0, 1, 4540, 5)
    Stack(1, 3, 8950, 2)
    Stack(2, 1, 6948, 1)
    World.items[4540], World.items[8950] = { minimum = 1, level = 5 }, { minimum = 45, level = 55 }
    World.items[6948] = { class = 15, sub = 0 }
    local key = forever and "vendorFood" or "bagFood"
    local id = API.AddPreset(key, "Food")
    Check(id == 1, "the preset did not create flyout 1")
    local box = AB.Diagnostics.Flyouts.Box(1)
    Check(box and box.attrs.count == 2, "the food flyout does not show the two carried foods")
    local first, second = box.refs.e1, box.refs.e2
    Check(first and first.attrs.type == "item" and first.attrs.item == "item:8950", "the best food is not first")
    Check(second and second.attrs.item == "item:4540", "the second food is wrong")
    Check(#Listening() == 0, "a closed flyout started listening")
    World.actions[61] = { kind = "spell", id = 1 }
    local ok, number = API.Place(1, 2)
    Check(ok == true and number == 2, "the flyout did not go onto bar 2's first empty button")
    local macro = World.actions[62] and World.actions[62].macro
    Check(macro and macro.body == "/click MSUFSuiteFlyouts 1" and macro.name == "Food", "the macro body or name is wrong")
    Check(macro and macro.icon == 1000000 + 4540, "the macro icon is not the preset's")
    Check(World.cursor == nil, "placing left something on the cursor")
    local opener = rawget(_G, "MSUFSuiteFlyouts")
    Check(opener and opener.attrs["m" .. GetMacroIndexByName("Food")] == 1 and opener.attrs.enabled == true,
        "the opener did not prepare the macro index")
    local rec = AB.bars[2].buttons[2]
    assert(rec.flyoutMarker and rec.flyoutMarkerDirection == "UP", "the placed flyout has no direction marker")
    Check(not AB.bars[2].buttons[1].flyoutMarker, "a regular action received a flyout marker")
    local readMacro = GetMacroInfo
    GetMacroInfo = function() error("redrawing a slot re-read macro data") end
    local slot, calls, marker = {rec}, 0, AB.FlyoutFrames.Marker
    AB.FlyoutFrames.Marker = function(...)
        calls = calls + 1
        return marker(...)
    end
    for _ = 1, 114 do AB.Flyouts.SlotMarkers(slot, GetActionInfo(62)) end
    Check(calls == 1, "unchanged slot events replayed the flyout marker")
    AB.Flyouts.SlotMarkers(slot, "spell", 8676)
    Check(calls == 2 and not rec.flyoutMarkerShown, "a changed slot kept its old flyout marker")
    AB.Flyouts.BarMarkers(AB.bars[2])
    AB.Flyouts.SlotMarkers(slot, "spell", 8676)
    Check(not rec.flyoutMarkerShown, "a full marker refresh left the slot cache stale")
    AB.FlyoutFrames.Marker = function() error("test: marker paint failed") end
    Check(not pcall(AB.Flyouts.SlotMarkers, slot, GetActionInfo(62)), "fixture did not fail a marker paint")
    AB.FlyoutFrames.Marker = marker
    AB.Flyouts.SlotMarkers(slot, GetActionInfo(62))
    Check(rec.flyoutMarkerShown, "a failed marker paint blocked the next event's retry")
    GetMacroInfo = readMacro
    AB.Flyouts.BarMarkers(AB.bars[2])
    return id, box
end

local function OpenCases(AB, box)
    local opener = rawget(_G, "MSUFSuiteFlyouts")
    local holder = AB.bars[2].buttons[2].button
    Click("MSUFSuiteFlyouts", "1")
    Check(box.shown and opener.attrs.openid == 1, "the flyout did not open")
    local item = box.entries[1]
    assert(not item.cooldown:IsShown() and item.count.parent:IsVisible(),
        "the stack count disappeared when the cooldown hid")
    local point = box.points[1]
    Check(point and point[1] == "BOTTOMLEFT" and point[2] == holder and point[3] == "TOPLEFT", "not opened above its button")
    Check(box.refs.e1.width == 40 and box.width == 46 and box.height == 90, "entries do not take the button size")
    Check(box.refs.e2.points[1][5] == 47, "the second entry is not stacked upward")
    Check(box.autoHide == nil, "out of combat the flyout waits for the mouse")
    Click("MSUFSuiteFlyouts", "1")
    Check(not box.shown, "a second press did not close the flyout")
    -- A second holder on bar 4 (opens to the left): the one under the mouse wins.
    World.actions[25] = World.actions[62]
    local record = AB.bars[4].buttons[1]
    local left = record.button
    AB.Flyouts.SlotMarkers({ record }, GetActionInfo(25))
    Check(record.flyoutMarker and record.flyoutMarkerDirection == "LEFT", "the marker did not follow the new slot")
    AB.FlyoutFrames.LayoutMarker(record, "RIGHT")
    Check(record.flyoutMarker.lastSetPoint[1] == "RIGHT", "the arrow stayed on the old edge")
    AB.FlyoutFrames.LayoutMarker(record, "LEFT")
    left.mouse = true
    Click("MSUFSuiteFlyouts", "1")
    point = box.points[1]
    Check(point and point[2] == left and point[1] == "TOPRIGHT", "the button under the mouse did not anchor the flyout")
    Check(box.width == 90 and box.height == 46, "a left flyout is not one row")
    left.mouse = false
    UseEntry(box.refs.e1)
    Check(not box.shown, "using an entry did not close the flyout")
    -- Hidden holder: the next visible one anchors.
    AB.bars[2].header.shown = false
    Click("MSUFSuiteFlyouts", "1")
    Check(box.points[1][2] == left, "a hidden holder anchored the flyout")
    Click("MSUFSuiteFlyouts", "1")
    AB.bars[2].header.shown = true
    Click("MSUFSuiteFlyouts", "99")
    Check(opener.attrs.openid == nil, "an unknown flyout opened")
end

-- Combat: one handler call at each edge, none in between; the flyout opens
-- with the combat wait; a bag change catches up after combat.
local function CombatCases(AB, box)
    World.handlerCalls = 0
    Click("MSUFSuiteFlyouts", "1")
    EnterCombat()
    Check(not box.shown, "combat start did not close the open flyout")
    local events = Listening()
    Check(#events == 0,
        "events in combat: " .. table.concat(events, ","))
    local before = World.handlerCalls
    Stack(3, 1, 8950, 3)
    for _ = 1, 50 do
        Fire("BAG_UPDATE_DELAYED")
        Fire("ACTIONBAR_SLOT_CHANGED", 62)
        Fire("UPDATE_MACROS")
        Fire("SPELLS_CHANGED")
    end
    RunTimers()
    Check(World.handlerCalls == before, "flyout code ran in combat: " .. (World.handlerCalls - before) .. " calls")
    Click("MSUFSuiteFlyouts", "1")
    Check(box.shown and box.autoHide == 4 and box.autoHideWith == AB.bars[2].buttons[2].button,
        "in combat the flyout does not wait for the mouse next to its button")
    Click("MSUFSuiteFlyouts", "1")
    LeaveCombat()
    local apply, applies = AB.FlyoutFrames.Apply, 0
    AB.FlyoutFrames.Apply = function(...)
        applies = applies + 1
        return apply(...)
    end
    AB.Flyouts.Resume()
    RunTimers()
    AB.FlyoutFrames.Apply = apply
    Check(#Listening() == 0 and applies == 0, "closing combat started an idle listener or prepared a closed flyout")
    -- Held open past the end of the fight, it follows the bags again and the next fight closes it,
    -- without scanning macros twice when UPDATE_MACROS also fired in combat.
    EnterCombat()
    Click("MSUFSuiteFlyouts", "1")
    AB.Flyouts.MacrosChanged()
    LeaveCombat()
    local macroReads, readMacro = 0, GetMacroInfo
    GetMacroInfo = function(...) macroReads = macroReads + 1 return readMacro(...) end
    AB.Flyouts.Resume()
    GetMacroInfo = readMacro
    assert(macroReads == #World.macros + #World.charMacros,
        "resuming a combat-open flyout scanned macros twice: " .. macroReads .. " reads")
    Stack(3, 1, 8950, 10)
    Fire("BAG_UPDATE_DELAYED")
    RunTimers()
    assert(box.shown and box.entries[1].count.lastSetText[1] == 12, "a flyout held open past the fight kept its old counts")
    EnterCombat()
    assert(not box.shown and #Listening() == 0, "the next fight did not close a flyout held open past the last one")
    LeaveCombat()
    AB.Flyouts.Resume()
    Check(#Listening() == 0, "a flyout closed by the fight listened again after it")
end

local function EditCases(S, AB, id)
    local API = S.ActionBarFlyouts
    Check(API.SetOwned(id, false), "show-all could not be set")
    local box = AB.Diagnostics.Flyouts.Box(id)
    local total = World.client == "forever" and math.min(#API.Entries(id), 24) or 2
    Check(box.attrs.count == total, "show-all does not list every entry")
    API.SetOwned(id, true)
    World.cursor = { kind = "spell", id = 8690 }
    World.spells[8690] = true
    Check(API.AddCursor(id) and World.cursor == nil, "a dropped spell was refused")
    local rows = API.Entries(id)
    Check(rows[#rows].kind == "spell" and rows[#rows].id == 8690 and rows[#rows].active, "the spell is not the last entry")
    World.cursor = { kind = "macro", macro = World.actions[62].macro }
    local ok, problem = API.AddCursor(id)
    Check(not ok and problem == "A flyout cannot hold another flyout.", "a flyout macro went into a flyout")
    World.cursor = nil
    Check(API.AddText(id, "item:6948") and not API.AddText(id, "6948"), "item text or duplicate handling is wrong")
    Check(not API.AddText(id, "spell:1"), "an unknown spell ID was accepted")
    Check(API.MoveEntry(id, #API.Entries(id), -1), "moving an entry failed")
    Check(API.Rename(id, "Snacks") and World.actions[62].macro.name == "Snacks", "renaming did not rename the macro")
    EnterCombat()
    ok, problem = API.Rename(id, "Late")
    Check(not ok and problem == "Flyouts can be edited out of combat.", "an edit went through in combat")
    LeaveCombat()
    RunTimers()
end

local function DeleteCases(S, AB, id)
    local API = S.ActionBarFlyouts
    local second = API.Create("Hearth")
    Check(second == 2 and AB.Diagnostics.Flyouts.Box(2).attrs.count == 0, "an empty flyout was not created")
    Check(API.Delete(id), "delete failed")
    Check(not AB.bars[2].buttons[2].flyoutMarkerShown and not AB.bars[4].buttons[1].flyoutMarkerShown,
        "deleted flyout markers stayed visible")
    Check(World.actions[62] == nil and World.actions[25] == nil, "deleting kept the macro on the bars")
    Check(#World.macros == 0, "deleting kept the macro")
    local opener = rawget(_G, "MSUFSuiteFlyouts")
    Check(opener.attrs.m1 == nil, "deleting kept the macro owner")
    Check(not AB.Diagnostics.Flyouts.Box(id) and not opener.refs["c" .. id], "a deleted flyout can still open")
    AB.Flyouts.Stop()
    Check(opener.attrs.enabled == false and #Listening() == 0, "disable left the opener on or listeners")
end

local function ModeCases(S, AB)
    local API = S.ActionBarFlyouts
    local empty, occupied, independent = AB.bars[1].buttons[3], AB.bars[1].buttons[4], AB.bars[10].buttons[1]
    local cursorChanged = AB.FlyoutEdit.CursorChanged
    local frameCount = #World.frames
    cursorChanged()
    cursorChanged("money")
    Check(API.Ready() and #World.frames == frameCount and #Listening() == 0, "idle or unsupported cursors built the editor")
    World.cursor = { kind = "item", id = 4540 }
    cursorChanged(GetCursorInfo())
    local overlay
    for _, frame in ipairs(World.frames) do if frame.record == empty then overlay = frame end end
    Check(overlay and overlay:IsShown() and overlay.strokes[1].lastSetColorTexture[1] == .24, "badge ignored the MSUF palette")
    World.palette.accent = { .91, .76, .65 }
    World.repaint()
    Check(overlay.strokes[1].lastSetColorTexture[1] == .91, "badge did not repaint after a theme change")
    Check(overlay.width == 14 and overlay.height == 14, "the drag badge intercepts the whole native drop target")
    Check(table.concat(Listening(), ",") == "PLAYER_REGEN_DISABLED", "the empty editor registered gameplay listeners")
    World.actions[4] = { kind = "spell", id = 8690 }
    World.cursor = { kind = "item", id = 4540 }
    World.failPlacement = true
    Check(not API.DropOnButton(empty) and #World.macros == 0 and #API.List() == 0, "failed placement left an orphan")
    Check(World.cursor and World.cursor.id == 4540, "failed placement lost the cursor")
    World.failPlacement = false
    local id = API.DropOnButton(occupied)
    Check(id == 1 and API.ButtonFlyout(occupied) == id and World.cursor == nil, "the occupied button did not become a flyout")
    local entries = API.Entries(id)
    Check(#entries == 2 and entries[1].id == 8690 and entries[2].id == 4540, "the previous action was not kept first")
    World.cursor = { kind = "item", id = 8950 }
    Run(overlay, "OnReceiveDrag")
    Check(API.ButtonFlyout(empty) == 2 and World.cursor == nil, "overlay drag did not create a flyout and place it")
    Check(not overlay:IsShown(), "plus stayed visible after dropping")
    World.cursor = { kind = "macro", macro = World.actions[4].macro }
    cursorChanged(GetCursorInfo())
    Check(not overlay:IsShown(), "moving a flyout macro showed nested flyout targets")
    World.cursor = nil
    World.cursor = { kind = "spell", id = 8690 }
    local independentID = API.DropOnButton(independent)
    Check(independentID == 3 and API.ButtonFlyout(independent) == independentID and not World.cursor, "bar 10 placement failed")
    Check(independent.flyoutMarkerShown, "the independent action bar did not show the flyout marker")
    AB.Flyouts.SlotMarkers({ independent }, "spell", 8690)
    Check(independent.flyoutMarkerShown, "a native slot changed the virtual marker")
    Check(API.ButtonFlyout(occupied) == id, "assigning bar 10 replaced another flyout")
    World.spells[8690] = true
    Stack(0, 1, 4540, 5)
    AB.Flyouts.Sync()
    Click("MSUFSuiteFlyouts", tostring(id))
    local box = AB.Diagnostics.Flyouts.Box(id)
    Check(box:IsShown() and box.entries[2].count.lastSetText[1] == 5, "open flyout lost item stack numbers")
    Check(Fire("GLOBAL_MOUSE_DOWN") == 0 and box:IsShown(), "clicking a drag source closed the open flyout")
    AB.grid.attrs.unlocked = false
    Run(box.entries[1], "OnDragStart")
    Check(not World.cursor and box.count == 2, "flyout drag ignored the action bar lock")
    World.modified = true
    Run(box.entries[1], "OnDragStart")
    assert(World.cursor and World.cursor.id == 8690 and box.count == 1 and box:IsShown(),
        "dragging from the open flyout did not remove the spell")
    cursorChanged(GetCursorInfo())
    local plus
    for _, frame in ipairs(World.frames) do
        if frame:GetParent() == box and frame.strokes then plus = frame end
    end
    Check(plus and plus:IsShown(), "the open flyout lacks a drag-only plus")
    Run(plus, "OnReceiveDrag")
    Check(#API.Entries(id) == 2 and API.Entries(id)[2].id == 8690 and not plus:IsShown(), "dropping on the plus did not append")
    Stack(0, 1, 4540, 7)
    Fire("BAG_UPDATE_DELAYED")
    RunTimers()
    Check(box:IsShown() and box.entries[1].count.lastSetText[1] == 7, "an open stack did not update after a bag change")
    Stack(1, 1, 8950, 2)
    World.cursor = { kind = "item", id = 8950 }
    local button = box.entries[1]
    Run(button, "PreClick", "LeftButton", false)
    local allowed = Snippet(button.wraps.OnClick.pre, { self = button, control = box })
    Check(allowed == false, "a click with a cursor action went through to the secure cast")
    Run(button, "PostClick", "LeftButton", false)
    Check(not World.cursor and API.Entries(id)[1].id == 8950 and box:IsShown(), "click drop did not insert at the target")
    World.cursor = { kind = "spell", id = 8690 }
    cursorChanged(GetCursorInfo())
    Check(overlay:IsShown(), "starting another drag did not show the plus")
    World.cursor = nil
    cursorChanged()
    Check(not overlay:IsShown(), "the plus stayed visible after cancelling a drag")
    World.cursor = { kind = "spell", id = 8690 }
    cursorChanged(GetCursorInfo())
    EnterCombat()
    Check(not overlay:IsShown(), "edit overlay survived combat entry")
    cursorChanged(GetCursorInfo())
    Check(not overlay:IsShown() and not API.DropOnButton(occupied), "edit mode accepted changes in combat")
    LeaveCombat()
    RunTimers()
    Check(not overlay:IsShown(), "editor re-enabled after combat with no new drag")
    World.cursor = nil
    API.OpenSaved(UIParent)
    local name = AB.Flyouts.Find(id).name
    World.menu[name]["Delete flyout"].callback()
    Check(API.ButtonFlyout(occupied) == id and World.confirmDelete ~= nil, "the saved menu bypassed confirmation")
    World.confirmDelete()
    Check(not API.ButtonFlyout(occupied) and not AB.Flyouts.Find(id), "the saved menu did not delete the flyout")
    Check(API.ButtonFlyout(independent) == independentID, "the saved menu deleted an unrelated flyout")
end

local function GeneratedFoodCase(Suite, S, AB)
    local API = S.ActionBarFlyouts
    Stack(0, 1, 4540, 5)
    World.items[4540] = { class = 0, sub = 5 }
    local id = API.AddPreset("bagFood", "Food preset")
    assert(API.Place(id, 1))
    Click("MSUFSuiteFlyouts", tostring(id))
    local box = AB.Diagnostics.Flyouts.Box(id)
    Check(box.count == 1, "the automatic preset has no generated item")
    Run(box.entries[1], "OnDragStart")
    Check(World.cursor and World.cursor.id == 4540 and box.count == 0, "a generated item returned after pickup")
    local clean = Suite.ActionBarFlyouts.CleanFlyout(AB.Flyouts.Find(id))
    Check(clean.excludedFood and clean.excludedFood[4540], "removing a generated item was not saved")
    AB.FlyoutEdit.CursorChanged(GetCursorInfo())
    AB.FlyoutEdit.DropIn(box)
    Check(box:IsShown() and box.count == 1 and not World.cursor, "an empty flyout did not accept an item")
end

local function MagePresetCases(S, AB, forever)
    local API = S.ActionBarFlyouts
    API.OpenPresets(UIParent)
    assert(not World.menu["Mage portals"] and not API.AddPreset("magePortals"), "a non-mage could create a mage preset")
    World.class = "MAGE"
    World.spellbooks[12] = { name = "Portals", { 10059, 210059, true }, { 11416, 11416, false } }
    World.spellbooks[1] = { name = "Teleports", { 3567, 3567, true }, { 3563, 3563, SECRET } }
    World.spells[10059], World.spells[1308652] = true, forever
    API.OpenPresets(UIParent)
    assert(World.menu["Mage portals"] and World.menu["Mage teleports"], "mage presets missing from the actual menu")
    World.menu["Mage portals"].callback()
    assert(World.cursor and World.cursor.kind == "macro", "the preset click did not pick up its new macro")
    PlaceAction(1)
    local portals = API.List()[1].id
    Click("MSUFSuiteFlyouts", tostring(portals))
    local box = AB.Diagnostics.Flyouts.Box(portals)
    assert(box.count == 1 and box.entries[1].attrs.spell == 10059 and box.entries[1].icon.lastSetTexture[1] == 2210059,
        "unlearned, duplicate or override spells were not resolved like the native flyout")
    World.spellbooks[12][2][3] = true
    Fire("SPELL_FLYOUT_UPDATE")
    RunTimers()
    assert(box.count == 2 and box.entries[2].attrs.spell == 11416, "a recently learned portal did not appear")
    Run(box.entries[1], "OnDragStart")
    assert(box.count == 1 and World.cursor.id == 10059, "dragging out a spell did not exclude it from the generated list")
    ClearCursor()
    local teleports = assert(API.AddPreset("mageTeleports"))
    local shown = AB.Flyouts.Shown(AB.Flyouts.Find(teleports))
    assert(#shown == (forever and 2 or 1) and shown[1].spell == 3567,
        "the teleport book included portals, unknown spells or the wrong faction's book")
    if forever then assert(shown[2].spell == 1308652, "the trainer's Dalaran teleport was missed") end
end

local function SeasonalPresetCases(S, AB)
    local API = S.ActionBarFlyouts
    World.spells[1254400], World.spells[393256] = true, true
    World.spellbooks[246] = { name = "Hero's Path: Midnight", { 1254400, 1254400, true } }
    World.spellbooks[242] = { name = "Hero's Path: TWW Raids", { 100005, 100005, true } }
    API.OpenPresets(UIParent)
    local menu = World.menu
    assert(menu["Dungeon teleports"]["Current season"] and menu["Dungeon teleports"]["Hero's Path: Midnight"])
    assert(menu["Raid teleports"]["Hero's Path: TWW Raids"], "Raid Paths belong in their own menu")
    local older = assert(API.AddPreset("path246"))
    assert(AB.Diagnostics.Flyouts.Box(older).entries[1].attrs.spell == 1254400, "the expansion preset did not use its book")
    local id = assert(API.AddPreset("dungeonSeason"))
    Click("MSUFSuiteFlyouts", tostring(id))
    local box = AB.Diagnostics.Flyouts.Box(id)
    assert(box.count == 0, "an unknown season offered arbitrary learned portals")
    World.season = { 557 }
    Fire("CHALLENGE_MODE_MAPS_UPDATE")
    RunTimers()
    assert(box.count == 1 and box.entries[1].attrs.spell == 1254400, "the native season did not fill the open flyout")
    World.season = { 399 }
    Fire("CHALLENGE_MODE_MAPS_UPDATE")
    RunTimers()
    assert(box.count == 1 and box.entries[1].attrs.spell == 393256, "a changed season left an old portal active")
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(#Listening() == 0, "season notifications remained subscribed with the flyout closed")
end

local function KeyPresetCases(S, AB, forever)
    local API = S.ActionBarFlyouts
    Stack(0, 1, 500, 1)
    Stack(0, 2, 501, 1)
    World.items[500], World.items[501] = { class = 13 }, { class = 15 }
    if forever then
        Stack(-2, 1, 500, 1)
        Stack(-2, 2, 502, 1)
        local id = assert(API.AddPreset("keys"))
        local box = AB.Diagnostics.Flyouts.Box(id)
        assert(box.count == 2 and box.entries[1].attrs.item == "item:502" and box.entries[2].attrs.item == "item:500",
            "the keyring and bag keys were not merged and deduplicated")
        return
    end
    World.bags[0][1].link = "|Hitem:500:0|h[Not a Mythic+ keystone]|h"
    World.bags[0][2].link = "|Hkeystone:501:557:10:0|h[Keystone]|h"
    local id = assert(API.AddPreset("keystone"))
    Click("MSUFSuiteFlyouts", tostring(id))
    local box = AB.Diagnostics.Flyouts.Box(id)
    assert(box.count == 1 and box.entries[1].entry.id == 501 and not box.entries[1].attrs.type)
    local owner, bag = GameTooltip.owner, GameTooltip.bag
    GameTooltip.forbidden = true
    Run(box.entries[1], "OnEnter")
    assert(GameTooltip.owner == owner and GameTooltip.bag == bag, "a forbidden flyout tooltip was populated")
    GameTooltip.forbidden = nil
    Run(box.entries[1], "OnEnter")
    assert(GameTooltip.bag == 0 and GameTooltip.slot == 2, "a keystone tooltip lost its dungeon and level")
    Run(box.entries[1], "OnLeave")
    assert(not GameTooltip:IsShown(), "leaving the keystone kept its tooltip")
    World.bags[0][2].link = "|Hkeystone:501:399:11:0|h[Different keystone]|h"
    Run(box.entries[1], "PostClick", "LeftButton", false)
    assert(not World.cursor, "an outdated keystone button picked up the item that replaced it")
    Fire("BAG_UPDATE_DELAYED")
    RunTimers()
    Run(box.entries[1], "PostClick", "LeftButton", false)
    assert(World.cursor and World.cursor.id == 501, "clicking the current keystone did not pick it up from its bag")
    ClearCursor()
end

local function UtilityPresetCases(S, AB, forever)
    Stack(0, 1, 6948, 1)
    Stack(0, 2, 13446, 1)
    Stack(0, 3, 14530, 1)
    World.items[13446], World.items[14530] = { sub = 1 }, { sub = 7 }
    local API = S.ActionBarFlyouts
    for key, item in pairs({ hearthstones = 6948, potions = 13446, bandages = 14530 }) do
        local box = AB.Diagnostics.Flyouts.Box(assert(API.AddPreset(key)))
        assert(box.count == 1 and box.entries[1].attrs.item == "item:" .. item, key .. " did not show the matching carried item")
    end
    if forever then
        Stack(0, 4, 18984, 1)
    else
        World.toys[18984] = true
    end
    local box = AB.Diagnostics.Flyouts.Box(assert(API.AddPreset("engineering")))
    assert(box.count == 1 and box.entries[1].entry.id == 18984, "the owned engineering teleporter was missed")
    assert(box.entries[1].attrs.type == (forever and "item" or "toy"),
        "the engineering teleporter used the wrong action type for the client")
end

local function FavoriteMountCases(Suite, S, AB)
    local favorites, ids = { [11] = true, [12] = false, [13] = true }, { 11, 12, 13, 14 }
    canaccesstable = function(value) return value ~= SECRET end
    C_MountJournal.GetMountIDs = function() return ids end
    C_MountJournal.GetMountInfoByID = function(id)
        return "Mount " .. id, 1000 + id, 2000 + id, false, true, 1,
            favorites[id] or false, false, nil, id == 13, id ~= 14
    end
    local id = assert(S.ActionBarFlyouts.AddPreset("favoriteMounts"))
    local box = AB.Diagnostics.Flyouts.Box(id)
    assert(box.count == 1 and box.entries[1].attrs.spell == 1011)
    favorites[11], favorites[12], favorites[14] = false, true, true
    AB.Flyouts.Prepare(id)
    assert(box.count == 1 and box.entries[1].attrs.spell == 1012, "favorite mount list did not follow the journal")
    -- Dragging one mount out takes that mount, not the saved source behind all of them.
    local function Mounts()
        local list = {}
        for index = 1, box.count do list[index] = box.entries[index].entry.id end
        return table.concat(list, ",")
    end
    ids, favorites[11], favorites[15] = { 11, 12, 15 }, true, true
    AB.Flyouts.Prepare(id)
    Run(box.entries[2], "OnDragStart")
    assert(World.cursor and World.cursor.id == 12 and Mounts() == "11,15",
        "dragging one favorite mount out left the flyout with: " .. Mounts())
    ClearCursor()
    local clean = Suite.ActionBarFlyouts.CleanFlyout(AB.Flyouts.Find(id))
    assert(#clean.entries == 1 and clean.excludedMounts and clean.excludedMounts[12], "a removed favorite mount was not saved")
    ids, favorites[16] = { 11, 12, 15, 16 }, true
    AB.Flyouts.Prepare(id)
    assert(Mounts() == "11,15,16", "the flyout stopped following the journal after a mount left it: " .. Mounts())
    assert(S.ActionBarFlyouts.AddEntry(id, { kind = "mount", id = 12 }) and Mounts() == "11,15,16,12")
    Run(box.entries[4], "OnDragStart")
    assert(Mounts() == "11,15,16", "dragging a mount added by hand did not remove just that one: " .. Mounts())
    ClearCursor()
end

local function BagWorkCases(AB, API)
    local id = assert(API.Create("Static items"))
    assert(API.SetOwned(id, false))
    assert(API.AddEntry(id, { kind = "item", id = 4540 }))
    assert(API.Place(id, 1))
    local before = World.handlerCalls
    for _ = 1, 50 do Fire("BAG_UPDATE_DELAYED") end
    RunTimers()
    assert(World.handlerCalls - before == 0, "closed static flyout handled " .. (World.handlerCalls - before) .. " bag events")
    Click("MSUFSuiteFlyouts", tostring(id))
    local box = AB.Diagnostics.Flyouts.Box(id)
    local apply, applies = AB.FlyoutFrames.Apply, 0
    AB.FlyoutFrames.Apply = function(...)
        applies = applies + 1
        return apply(...)
    end
    Stack(0, 1, 4540, 12)
    Fire("BAG_UPDATE_DELAYED")
    RunTimers()
    assert(applies == 0 and box.entries[1].count.lastSetText[1] == 12, "an open static count required a full rebuild")
    Click("MSUFSuiteFlyouts", tostring(id))
    local dynamic = assert(API.AddPreset("bagFood", "Dynamic food"))
    assert(API.Place(dynamic, 2))
    applies = 0
    World.items[4540] = { class = 0, sub = 5 }
    before = World.handlerCalls
    Fire("BAG_UPDATE_DELAYED")
    RunTimers()
    assert(World.handlerCalls == before and applies == 0, "closed automatic flyout handled a bag update")
    assert(AB.Diagnostics.Flyouts.Box(dynamic).count == 0, "the closed snapshot refreshed on a bag event")
    Click("MSUFSuiteFlyouts", tostring(dynamic))
    assert(AB.Diagnostics.Flyouts.Box(dynamic).count == 1, "the automatic flyout did not refresh when opened")
    assert(applies == 1, "opening one flyout rebuilt an unrelated static flyout")
    Fire("BAG_UPDATE_DELAYED")
    Click("MSUFSuiteFlyouts", tostring(dynamic))
    RunTimers()
    assert(#Listening() == 0 and applies == 1, "closing left an event or scheduled refresh running")
end

local function AppearanceCases(AB, API)
    local id = assert(API.Create("Appearance"))
    assert(API.SetOwned(id, false))
    assert(API.AddEntry(id, { kind = "item", id = 4540 }))
    assert(API.Place(id, 1))
    local rec = AB.bars[1].buttons[1]
    assert(rec.flyoutMarkerShown, "the default marker is missing")
    AB.Flyouts.SlotMarkers({ rec }, "macro", SECRET)
    assert(rec.flyoutMarkerShown and AB.flyoutMarkerPending, "an unreadable slot hid an existing arrow")
    local config = AB.M.config
    config.flyoutArrow = false
    AB.Flyouts.RefreshMarkerAppearance()
    assert(not rec.flyoutMarkerShown, "the arrow option did not hide the marker")
    config.flyoutArrow, config.flyoutArrowSize = true, 20
    AB.Flyouts.RefreshMarkerAppearance()
    assert(rec.flyoutMarkerShown and rec.flyoutMarker.lastSetSize[1] == 20, "the arrow options did not apply")
    for style, art in ipairs({ "Modern", "Dark", "Forever" }) do
        config.flyoutArrowStyle = style + 1
        AB.Flyouts.RefreshMarkerAppearance()
        assert(rec.flyoutMarker.lastSetTexture[1]:match("FlyoutArrow" .. art .. "$"), "wrong arrow artwork")
    end
    config.flyoutArrowStyle = 1
    AB.Flyouts.RefreshMarkerAppearance()
    assert(rec.flyoutMarker.lastSetAtlas[1] == "ui-hud-actionbar-pageuparrow-up", "Blizzard arrow did not restore")
    config.flyoutButtonScale = 125
    AB.FlyoutFrames.RefreshAppearance()
    assert(#Listening() == 0, "changing the appearance started a closed flyout listener")
    local before = World.handlerCalls
    for _ = 1, 250 do
        Fire("BAG_UPDATE_DELAYED")
        Fire("SPELLS_CHANGED")
        Fire("CURSOR_CHANGED")
    end
    assert(World.handlerCalls == before and #World.timers == 0, "closed flyout handled idle activity")
    Stack(0, 1, 4540, 8)
    Click("MSUFSuiteFlyouts", tostring(id))
    local box = AB.Diagnostics.Flyouts.Box(id)
    local button = box.entries[1]
    assert(button:GetWidth() == 50 and button.count.lastSetText[1] == 8, "the size setting or stack count did not apply on open")
    config.flyoutButtonScale, config.flyoutStackCounts = 100, false
    AB.FlyoutFrames.RefreshAppearance()
    assert(button:GetWidth() == 40 and button.count.lastSetText[1] == "", "open settings did not resize or hide counts")
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(#Listening() == 0, "the appearance left a listener after close")
end

local function IconSkinCases(AB, API)
    local style, config = AB.style, AB.M.config
    local rectangle, circle = { signature = "frame" }, { signature = "circle" }
    style.skin, style.border = rectangle, 0
    local id = assert(API.Create("Skinned"))
    assert(API.SetOwned(id, false))
    assert(API.AddEntry(id, { kind = "item", id = 4540 }))
    assert(API.Place(id, 1))
    local box = AB.Diagnostics.Flyouts.Box(id)
    local button = box.entries[1]
    -- Drawn once out of combat for its launcher, so the first open can come
    -- in combat and write no art there (the region model refuses it).
    assert(button.skinPaints == 1 and button.skinWidth == 40,
        "a new flyout was not drawn for its launcher before its first open")
    EnterCombat()
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(box:IsShown() and button.skinPaints == 1, "the first open in combat drew its entries")
    assert(button.skinLook == rectangle and button.skinWidth == 40 and button.skinHeight == 40,
        "the first open in combat did not use the action-bar icon skin")
    assert(button.edges.width == 0 and button.icon.lastSetPoint[4] == 0,
        "the fallback edge still covered a skinned icon")
    LeaveCombat()

    style.skin, style.shape, style.round = circle, "CIRCLE", true
    AB.styleGen = AB.styleGen + 1
    AB.FlyoutFrames.RefreshStyle()
    assert(button.skinLook == circle and button.appliedShape == "CIRCLE",
        "an open flyout did not pick up a shaped skin")
    -- Both widths round to the same count font size.
    config.flyoutButtonScale = 102
    AB.FlyoutFrames.RefreshAppearance()
    assert(button.skinWidth == 41, "a resize left the previous skin geometry")
    local paints = button.skinPaints
    Click("MSUFSuiteFlyouts", tostring(id))
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(button.skinPaints == paints, "an unchanged reopen repainted its skin")
    style.skin, style.shape, style.round, style.border = nil, "RECTANGLE", false, 2
    AB.styleGen = AB.styleGen + 1
    AB.FlyoutFrames.RefreshStyle()
    assert(button.skinPaints == paints + 1 and not button.skinLook and button.appliedShape == "RECTANGLE",
        "removing an icon skin left its overlay or mask on an open flyout")
    assert(button.edges.width == 2 and button.icon.lastSetPoint[4] == 0 and button.slot.lastSetPoint[4] == -2,
        "removing an icon skin did not restore the configured border")

    style.shape, style.round, style.legacyCircle = "CIRCLE", true, true
    AB.styleGen = AB.styleGen + 1
    AB.FlyoutFrames.RefreshStyle()
    assert(button.edges.width == 0 and button.icon.lastAddMaskTexture and button.frameArt.lastShow,
        "the Suite circle fallback lost its mask or frame art")
    style.shape, style.round, style.legacyCircle = "RECTANGLE", false, false
    AB.styleGen = AB.styleGen + 1
    AB.FlyoutFrames.RefreshStyle()
    assert(button.icon.lastRemoveMaskTexture and button.frameArt.lastHide and button.edges.width == 2,
        "the fallback mask or frame art stayed on a restored square")
    style.mediaBorder, style.border = "SharedMediaBorder", 0
    AB.styleGen = AB.styleGen + 1
    AB.FlyoutFrames.RefreshStyle()
    assert(button.edges.width == 1, "a SharedMedia border removed the flyout's fallback edge")
    AB.M.config.borderArt = AB.ENUM.BORDER_ART.BLIZZARD
    AB.styleGen = AB.styleGen + 1
    AB.FlyoutFrames.RefreshStyle()
    assert(button.edges.width == 1 and button.icon.lastSetPoint[4] == 0, "media fallback with Blizzard art")
    AB.M.config.borderArt = nil
    AB.M.config.borderSize = 0
    AB.styleGen = AB.styleGen + 1
    AB.FlyoutFrames.RefreshStyle()
    assert(button.edges.width == 0 and button.slot.lastSetPoint[4] == 0, "disabled flyout edge")
    AB.M.config.borderSize = 1
    Click("MSUFSuiteFlyouts", tostring(id))
    style.mediaBorder = nil
    style.skin, style.border = rectangle, 0
    AB.styleGen = AB.styleGen + 1
    AB.FlyoutFrames.RefreshStyle()
    -- A skin edit redraws a closed flyout right away (no listener), so the
    -- next combat open draws nothing.
    assert(button.skinPaints == paints + 2 and button.skinLook == rectangle and #Listening() == 0,
        "a skin edit left a closed flyout to draw in combat, or started listening")
    EnterCombat()
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(box:IsShown() and button.skinPaints == paints + 2, "a combat open after a skin edit drew its entries")
    Click("MSUFSuiteFlyouts", tostring(id))
    LeaveCombat()
end

-- A flyout is drawn out of combat for its launcher, a hidden bar's too, and
-- again when that launcher is resized; a combat open keeps the drawn size,
-- also at a launcher of another size, and draws nothing.
local function DrawnSizeCases(AB, API)
    local bar = AB.bars[3]
    bar.header.shown = false
    for _, rec in ipairs(bar.buttons) do rec.button.width = 30 end
    local id = assert(API.Create("Hidden bar"))
    assert(API.SetOwned(id, false))
    assert(API.AddEntry(id, { kind = "item", id = 4540 }))
    local box = AB.Diagnostics.Flyouts.Box(id)
    local button = box.entries[1]
    assert(not box:IsShown() and button.styledWidth == 40,
        "a flyout on no button yet was not drawn at the first visible Suite button")
    assert(API.Place(id, 3))
    assert(button.styledWidth == 30 and box.attrs.drawnSize == 30, "a flyout was not drawn for its hidden-bar launcher")
    bar.header.shown = true
    local holder = bar.buttons[1].button
    EnterCombat()
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(box:IsShown() and box.points[1][2] == holder and box.refs.e1.width == 30,
        "the combat open did not keep the drawn size at its launcher")
    Click("MSUFSuiteFlyouts", tostring(id))
    LeaveCombat()
    -- The action-bar refresh after a bar resize (Controller.lua).
    for _, rec in ipairs(bar.buttons) do rec.button.width = 36 end
    AB.FlyoutFrames.RefreshAppearance()
    assert(not box:IsShown() and button.styledWidth == 36 and box.attrs.drawnSize == 36,
        "a resized launcher left the closed flyout drawn at its old size")
    -- A second launcher of another size under the mouse: in combat the
    -- entries keep the drawn size there; out of combat they take its size.
    World.actions[1] = World.actions[49]
    local other = AB.bars[1].buttons[1].button
    other.width, other.mouse = 44, true
    EnterCombat()
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(box:IsShown() and box.points[1][2] == other and box.refs.e1.width == 36 and button.styledWidth == 36,
        "a combat open at a launcher of another size resized or redrew its entries")
    LeaveCombat()
    AB.Flyouts.Resume()
    assert(box:IsShown() and box.points[1][2] == other and box.refs.e1.width == 44 and button.styledWidth == 44
        and box.attrs.drawnSize == 44,
        "a flyout held open at a second launcher kept the first launcher's size: " .. box.refs.e1.width .. "/" .. button.styledWidth)
    Click("MSUFSuiteFlyouts", tostring(id))
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(box.refs.e1.width == 44 and button.styledWidth == 44 and box.attrs.drawnSize == 44,
        "an open out of combat did not draw its entries at the launcher's size")
    Click("MSUFSuiteFlyouts", tostring(id))
    other.mouse = false
    assert(#Listening() == 0, "a drawn closed flyout left a listener running")
    -- Dropped on a button by hand, it was drawn for another one. Held open past the fight, it takes its launcher's size.
    local loose = assert(API.Create("Loose"))
    assert(API.SetOwned(loose, false) and API.AddEntry(loose, { kind = "item", id = 4540 }) and API.Pickup(loose))
    PlaceAction(50)
    local entry = AB.Diagnostics.Flyouts.Box(loose).refs.e1
    EnterCombat()
    Click("MSUFSuiteFlyouts", tostring(loose))
    assert(entry.width == 44, "the combat open did not keep the size of the first visible button")
    LeaveCombat()
    AB.Flyouts.Resume()
    assert(entry.width == 36 and entry.styledWidth == 36, "a flyout held open past the fight kept another button's size")
    Click("MSUFSuiteFlyouts", tostring(loose))
end

-- A deleted flyout hands its frames to the next new one, which looks and opens as if they were made for it.
local function ReplaceCases(AB, API)
    local function New()
        local id = assert(API.Create("Replaced"))
        assert(API.SetOwned(id, false) and API.AddEntry(id, { kind = "item", id = 4540 }))
        return id
    end
    for _, rec in ipairs(AB.bars[3].buttons) do rec.button.width = 30 end
    local old = New()
    assert(API.Place(old, 2))
    local box, opener = AB.Diagnostics.Flyouts.Box(old), AB.Diagnostics.Flyouts.Opener()
    Click("MSUFSuiteFlyouts", tostring(old))
    assert(box:IsShown() and box.attrs.drawnSize == 40)
    assert(API.Delete(old) and not box:IsShown() and #Listening() == 0, "deleting an open flyout left it open or listening")
    local execute, layouts = SecureHandlerExecute, 0
    SecureHandlerExecute = function(...)
        layouts = layouts + 1
        return execute(...)
    end
    AB.M.config.flyoutButtonScale = 120
    AB.FlyoutFrames.RefreshAppearance()
    SecureHandlerExecute = execute
    assert(layouts == 0, "a deleted flyout was laid out again")

    local id = New()
    assert(id ~= old and AB.Diagnostics.Flyouts.Box(id) == box, "a new flyout did not take over the deleted one's frames")
    assert(box.attrs.drawnSize == 48 and box.entries[1].styledWidth == 48, "a reused flyout kept the deleted one's size or scale")
    assert(API.Place(id, 3) and box.attrs.drawnSize == 36, "a reused flyout was not drawn for its own launcher")
    Click("MSUFSuiteFlyouts", tostring(old))
    assert(not box:IsShown() and not opener.attrs.openid, "a macro of a deleted flyout opened another one")
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(box:IsShown() and box.points[1][2] == AB.bars[3].buttons[1].button and box.entries[1].attrs.item == "item:4540",
        "a reused flyout did not open at its own button")
    local frames = #World.frames
    for _ = 1, 10 do
        assert(API.Delete(id))
        id = New()
        assert(API.Place(id, 3))
    end
    assert(#World.frames == frames, "replacing flyouts kept building frames: " .. #World.frames - frames)
    assert(API.Delete(id))
    World.cursor = { kind = "item", id = 4540 }
    id = assert(API.DropOnButton(AB.bars[3].buttons[2]))
    assert(AB.Diagnostics.Flyouts.Box(id) == box and box.attrs.drawnSize == 36,
        "a reused flyout dropped on a button was drawn for another one")
end

local function MacroIndexCase(Suite, S, AB)
    local API = S.ActionBarFlyouts
    local id = assert(API.Create("Launcher"))
    assert(API.Place(id, 2))
    assert(CreateMacro("Tracked macro", 1234, "/say tracked"))
    assert(API.AddEntry(id, { kind = "macro", id = "Tracked macro" }))
    local box = AB.Diagnostics.Flyouts.Box(id)
    local opener = AB.Diagnostics.Flyouts.Opener()
    local before = GetMacroIndexByName("Launcher")
    AB.M.config.flyoutArrow = false
    AB.Flyouts.RefreshMarkerAppearance()

    AB.SNIPPET, AB.VirtualPaint = { CLICK_MODE = "" }, { SyncEvents = function() end }
    AB.Execute, AB.MarkBar = function() end, function() end
    C_SpecializationInfo = {
        GetActiveSpecGroup = function() return 1 end,
        GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return 1 end,
    }
    local handlers = {}
    local context = { Event = function(_, event, fn) handlers[event] = fn end }
    assert(loadfile(root .. "/MSUF_Suite_ActionBars/VirtualActions.lua"))("MSUF_Suite_ActionBars",
        { NS = Suite, Suite = S, ActionBars = AB })
    AB.Virtual.Start(context)
    -- This handler replaces the dispatcher's entry for the spec event, so it must run that refresh too.
    local spec, refreshed = handlers.PLAYER_SPECIALIZATION_CHANGED, 0
    AB.RefreshSpellAnswers = function() refreshed = refreshed + 1 end
    if spec then
        spec(nil, "PLAYER_SPECIALIZATION_CHANGED", "player")
        spec(nil, "PLAYER_SPECIALIZATION_CHANGED", "party1")
        assert(refreshed == 1, "a spec change did not refresh the bars' spell answers, or another unit's did")
    end
    CreateMacro("A different macro", 1234, "/say other")
    handlers.UPDATE_MACROS()
    local after = GetMacroIndexByName("Launcher")
    assert(before ~= after and opener.attrs["m" .. after] == id and opener.attrs["m" .. before] == nil,
        "the closed flyout did not update its launcher after macro indexes moved with the arrow disabled")
    EnterCombat()
    Click("MSUFSuiteFlyouts", tostring(id))
    assert(box:IsShown() and box.points[1][2] == AB.bars[2].buttons[1].button,
        "the combat flyout no longer anchors to its launcher after macro indexes moved")
    assert(box.entries[1].attrs.macro == "Tracked macro", "the combat entry still depends on a changing macro index")
    Click("MSUFSuiteFlyouts", tostring(id))
    handlers.UPDATE_MACROS()
    LeaveCombat()
    AB.Virtual.Resume()
    assert(#Listening() == 0, "the macro update left a flyout listener running")
end

for _, forever in ipairs({ false, true }) do
    local client = forever and "forever" or "retail"
    local Suite, S, AB = Load(forever)
    World.client = client
    DataCases(Suite, forever)
    NoFlyout(AB, client, forever and "retail" or "forever")
    local id, box = FoodFlyout(S, AB, forever)
    if box then
        OpenCases(AB, box)
        CombatCases(AB, box)
        EditCases(S, AB, id)
        DeleteCases(S, AB, id)
    end
    Suite, S, AB = Load(forever)
    AB.Flyouts.Start()
    AB.BuildStyle()
    ModeCases(S, AB)
    GeneratedFoodCase(Suite, S, AB)
    Suite, S, AB = Load(forever)
    AB.Flyouts.Start()
    AB.BuildStyle()
    BagWorkCases(AB, S.ActionBarFlyouts)
    Suite, S, AB = Load(forever)
    AB.Flyouts.Start()
    AB.BuildStyle()
    AppearanceCases(AB, S.ActionBarFlyouts)
    Suite, S, AB = Load(forever)
    AB.Flyouts.Start()
    AB.BuildStyle()
    IconSkinCases(AB, S.ActionBarFlyouts)
    Suite, S, AB = Load(forever)
    AB.Flyouts.Start()
    AB.BuildStyle()
    DrawnSizeCases(AB, S.ActionBarFlyouts)
    Suite, S, AB = Load(forever)
    AB.Flyouts.Start()
    AB.BuildStyle()
    ReplaceCases(AB, S.ActionBarFlyouts)
    Suite, S, AB = Load(forever)
    AB.Flyouts.Start()
    AB.BuildStyle()
    MacroIndexCase(Suite, S, AB)
    Suite, S, AB = Load(forever)
    AB.Flyouts.Start()
    AB.BuildStyle()
    MagePresetCases(S, AB, forever)
    Suite, S, AB = Load(forever)
    AB.Flyouts.Start()
    AB.BuildStyle()
    UtilityPresetCases(S, AB, forever)
    FavoriteMountCases(Suite, S, AB)
    KeyPresetCases(S, AB, forever)
    if not forever then SeasonalPresetCases(S, AB) end
end

if #failures > 0 then
    io.stderr:write(table.concat(failures, "\n") .. "\n")
    os.exit(1)
end
print("action bar flyouts: ok")
