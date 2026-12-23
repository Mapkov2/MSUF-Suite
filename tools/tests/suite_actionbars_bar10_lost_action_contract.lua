local root = assert(arg[1], "Suite root")
-- Bar 10 keeps an action until the client has put it on the cursor. The client puts only what the player still has there, so
-- an action that is gone must leave its button without that. One that is only out of reach for now must stay.
local PET, OTHER_PET = "BattlePet-0-00000B1A2C3D", "BattlePet-0-00000B1A2C3E"
local SPELL, KNOWN, ITEM, FLYOUT, MOUNT = 4001, 4005, 5512, 9, 71
local PLAYER_BANK, FLYOUT_ITEM = 0, 3

local function Run(isForever)
    local held, has, journalLoaded, mountFilter, cancelled
    local function Reset()
        held, journalLoaded, mountFilter, cancelled = nil, true, nil, nil
        has = { battlepet = { [PET] = true, [OTHER_PET] = true }, spell = { [SPELL] = true, [KNOWN] = true },
            item = { [ITEM] = 5 }, flyout = { [FLYOUT] = true }, mount = { [MOUNT] = true } }
    end
    -- An unknown action leaves the cursor as it is, and a cancelled pickup empties it.
    local function Take(kind, id)
        if cancelled then held = nil elseif has[kind][id] then held = { kind, id } end
    end
    ClearCursor = function() held = nil end
    GetCursorInfo = function()
        if not held then return end
        if held[1] == "spell" then return "spell", 1, "spell", held[2] end
        if held[1] == "flyout" then return "flyout", 1, "icon", 1 end
        return held[1], held[2]
    end
    IsModifiedClick = function(action) return action == "PICKUPACTION" end
    PlayerHasToy = function() return false end
    SLASH_SUMMON_BATTLE_PET1 = "/summonpet"
    SecureHandlerWrapScript = function() end
    IsAnyIconSelectorPopupFrameShown = function() return false end
    EventRegistry = { TriggerEvent = function() end }
    Enum = { SpellBookSpellBank = { Player = PLAYER_BANK }, SpellBookItemType = { Flyout = FLYOUT_ITEM } }
    C_SpecializationInfo = { GetActiveSpecGroup = function() return 1 end, GetSpecialization = function() return 1 end,
        GetSpecializationInfo = function() return 102 end }
    C_Spell = { PickupSpell = function(id) Take("spell", id) end }
    C_Item = { PickupItem = function(id) Take("item", id) end, GetItemCount = function(id) return has.item[id] or 0 end }
    C_PetJournal = {
        PickupPet = function(id) if journalLoaded then Take("battlepet", id) end end,
        GetPetInfoByPetID = function(id) if journalLoaded and has.battlepet[id] then return 39, nil, 25 end end,
        GetNumPets = function()
            local owned = 0
            for _ in pairs(has.battlepet) do owned = owned + 1 end
            return 0, journalLoaded and owned or 0
        end,
    }
    C_MountJournal = {
        GetMountInfoByID = function(id) return "Mount", 9000 + id end,
        GetNumDisplayedMounts = function() return mountFilter and 0 or 1 end,
        GetDisplayedMountInfo = function() return "Mount", 9071, 1, false, true, 1, false, false, nil, false, true, MOUNT end,
        Pickup = function() Take("mount", MOUNT) end,
    }
    -- The flyout stands in the first row of the spell book, while the player knows it.
    GetFlyoutInfo = function(id) return "Flyout", "", 2, has.flyout[id] == true end
    C_SpellBook = {
        IsSpellKnownOrInSpellBook = function(id) return has.spell[id] == true end,
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = has.flyout[FLYOUT] and 1 or 0 } end,
        GetSpellBookItemInfo = function() return { itemType = FLYOUT_ITEM, actionID = FLYOUT } end,
        PickupSpellBookItem = function() Take("flyout", FLYOUT) end,
    }

    local function Noop() end
    local records = {}
    local bar = { buttons = {} }
    local AB = {
        ENUM = { BAR = { INDEPENDENT = 10 } }, BUTTONS = 12, SNIPPET = { CLICK_MODE = "" }, M = { active = true },
        grid = { GetAttribute = function() return nil end }, records = records, bars = { [10] = bar },
        Execute = Noop, MarkBar = Noop, RefreshSpellAnswers = Noop, VirtualPaint = { SyncEvents = Noop },
    }
    local S = {
        Public = function() return true end,
        Finite = function(value) return type(value) == "number" end,
        Dispatch = function(fn, ...) return fn(...) end,
    }
    local NS = { Client = { isForever = isForever }, InCombat = function() return false end }
    assert(loadfile(root .. "/MSUF_Suite_ActionBars/VirtualActions.lua"))("MSUF_Suite_ActionBars",
        { NS = NS, Suite = S, ActionBars = AB })
    local button = { attrs = {}, scripts = {} }
    function button:GetAttribute(key) return self.attrs[key] end
    function button:SetAttribute(key, value) self.attrs[key] = value end
    function button:SetScript(name, fn) self.scripts[name] = fn end
    local rec = { bar = bar, index = 1, button = button }
    bar.buttons[1], records[button] = rec, rec
    AB.Virtual.Setup(rec)
    local context = { Event = Noop, RemoveEvent = Noop }

    local function Relog()
        AB.Virtual.Stop(context)
        AB.Virtual.Start(context)
    end
    local function Start(kind, id)
        MSUFSuiteIndependentBar = { [isForever and 1 or 102] = { { kind = kind, id = id } } }
        Reset()
        Relog()
    end
    local function Drag() button.scripts.OnDragStart(button) end
    local function Drop() button.scripts.OnReceiveDrag(button) end
    local function Click()
        button.scripts.PreClick(button, "LeftButton", false)
        button.scripts.PostClick(button)
    end
    local function Expect(kind, id, cursorKind, cursorID, message)
        local saved = MSUFSuiteIndependentBar[isForever and 1 or 102][1]
        local shown = rec.virtualAction
        local client = isForever and "Forever: " or "Retail: "
        assert((saved and saved.kind) == kind and (saved and saved.id) == id, client .. message .. " (saved)")
        assert((shown and shown.kind) == kind and (shown and shown.id) == id, client .. message .. " (button)")
        assert(button.attrs.independentfilled == (kind ~= nil), client .. message .. " (filled)")
        assert((held and held[1]) == cursorKind and (held and held[2]) == cursorID, client .. message .. " (cursor)")
    end

    for _, case in ipairs({ { "battlepet", PET }, { "spell", SPELL }, { "item", ITEM }, { "flyout", FLYOUT } }) do
        local kind, id = case[1], case[2]
        -- What the player still has goes to the cursor, as on Blizzard's bars.
        Start(kind, id)
        Drag()
        Expect(nil, nil, kind, id, "an owned " .. kind .. " could not be dragged off")
        Start(kind, id)
        held = { "spell", KNOWN }
        Drop()
        Expect("spell", KNOWN, kind, id, "a drop did not exchange an owned " .. kind)
        -- What is gone stays on the button until the player removes or replaces it.
        Start(kind, id)
        has[kind][id] = nil
        Relog()
        Expect(kind, id, nil, nil, "a login removed a lost " .. kind)
        Drag()
        Expect(nil, nil, nil, nil, "a lost " .. kind .. " could not be dragged off")
        Start(kind, id)
        has[kind][id], held = nil, { "spell", KNOWN }
        Drop()
        Expect("spell", KNOWN, nil, nil, "a lost " .. kind .. " blocked a drop")
        Start(kind, id)
        has[kind][id], held = nil, { "spell", KNOWN }
        Click()
        Expect("spell", KNOWN, nil, nil, "a lost " .. kind .. " blocked a click with an action on the cursor")
        -- The client can cancel the pickup of an action the player has.
        Start(kind, id)
        cancelled = true
        Drag()
        Expect(kind, id, nil, nil, "a cancelled pickup removed an owned " .. kind)
    end

    -- The journal's filter hides a mount, and the pets arrive only after the login: both are still the player's.
    local function Kept(kind, id, unreachable, message)
        Start(kind, id)
        unreachable()
        Drag()
        Expect(kind, id, nil, nil, "dragging removed " .. message)
        held = { "spell", KNOWN }
        Drop()
        Expect(kind, id, "spell", KNOWN, "a drop replaced " .. message)
    end
    Kept("mount", MOUNT, function() mountFilter = true end, "a mount hidden by the journal's filter")
    Kept("battlepet", PET, function() journalLoaded = false end, "a pet before the journal had loaded")
end

Run(false)
Run(true)
print("OK: bar 10 releases actions the player lost and keeps those out of reach, on both clients")
