-- Suite profiles for equipment sets, clicked through the character window's set manager on Retail and Forever.
-- The Suite core, the shared runtime, the panel with its view and MSUF 8.0 are the real files. That matters: the
-- panel's NS.Suite is the module controller, the profile tables live on the core (NS.Host), and a stand-in that puts
-- both on one table hides a read from the wrong one.
local root = assert(arg[1], "Suite root required"):gsub("\\", "/"):gsub("/$", "")
local host = os.getenv("MSUF_SUITE_TEST_HOST") or root .. "/../MidnightSimpleUnitFrames-8.0"
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")
local World = assert(loadfile(host .. "/tools/tests/client_world.lua"))()
local function Noop() end

-- One entry of Blizzard's context menu: the generator describes the entries, a pick calls back with the entry's data.
-- The menu closes after a pick only if the callback returns nothing.
local function Item(text, pick, data, selected)
    local item = { text = text, items = {}, CreateTitle = Noop, CreateDivider = Noop, SetEnabled = Noop }
    local function Add(child) item.items[#item.items + 1] = child return child end
    function item:CreateButton(label, callback, value) return Add(Item(label, callback, value)) end
    function item:CreateRadio(label, isSelected, callback, value) return Add(Item(label, callback, value, isSelected)) end
    function item:Pick() assert(pick(data) == nil, "the menu stays open after the choice " .. text) end
    function item:Chosen() return selected(data) == true end
    return item
end

local function Find(item, ...)
    for _, text in ipairs({ ... }) do
        local found
        for _, child in ipairs(item.items) do if child.text == text then found = child end end
        item = assert(found, "the equipment set's menu does not offer " .. text)
    end
    return item
end

local function Texts(item)
    local texts = {}
    for i, child in ipairs(item.items) do texts[i] = child.text end
    return table.concat(texts, "|")
end

-- A logged-in character with the profiles Default (active) and Healer, whose frames know two variants. The character
-- wears the set "Raid" (0 is a valid set ID) and has a second one, "Travel".
local function Login(flavor)
    local world = World.New(host, flavor)
    rawset(world.env, "MAX_BOSS_FRAMES", 5) -- Blizzard's constant, read when a profile switch applies MSUF's frames
    assert(loadfile(host .. "/tools/tests/menu_core_world.lua"))().InstallNativeUnitInputs(world)
    world:Boot()
    assert(not world:FirstFailure(), "MSUF did not boot")
    local env, loaded, spaces = world.env, { MidnightSimpleUnitFrames = true }, {}
    local function Load(addon)
        if loaded[addon] then return true end
        loaded[addon], spaces[addon] = true, {}
        for _, file in ipairs(Support.TocFiles(root, addon)) do
            file = file:gsub(" %[.*$", "")
            if file:find("%.lua$") then
                local ok, why = world:LoadFile(root .. "/" .. addon .. "/" .. file, addon, spaces[addon])
                assert(ok, addon .. "/" .. file .. ": " .. tostring(why))
            end
        end
        return true
    end
    env.C_AddOns = {
        GetAddOnMetadata = Noop, GetAddOnEnableState = function() return 2 end, GetNumAddOns = function() return 0 end,
        IsAddOnLoaded = function(name) return loaded[name] == true, loaded[name] == true end,
        DoesAddOnExist = function() return false end, LoadAddOn = Load,
    }
    -- Native widget methods the host's client world omits.
    local methods = getmetatable(env.UIParent).__index
    function methods:SetScrollChild(child) self.scrollChild = child end
    function methods:SetVerticalScroll(offset) self.scrollOffset = offset end
    function methods:GetVerticalScroll() return self.scrollOffset or 0 end
    function methods:GetVerticalScrollRange() return 0 end
    for _, name in ipairs({ "SetNormalAtlas", "SetHighlightAtlas", "SetPushedAtlas", "SetAutoFocus", "SetMaxLetters",
        "SetTextInsets", "SetFocus", "ClearFocus", "HighlightText" }) do methods[name] = Noop end
    env.TotemFrame = env.CreateFrame("Frame", "TotemFrame", env.UIParent)
    env.C_NamePlate = { GetNamePlates = function() return {} end, GetNamePlateForUnit = Noop }
    env.UnitGUID = function(unit) return unit == "player" and "Player-1-00000001" or nil end
    Load("MSUF_Suite")
    local core = env.MSUFSuite
    assert(core.Database.Initialize(nil))
    for _, id in ipairs(core.Suite.order) do core.Suite.Config(id).enabled = false end
    core.Suite.Start()
    Load("MSUF_Suite_Modules")
    local sets = { [0] = { name = "Raid", worn = true }, [3] = { name = "Travel" } }
    env.C_EquipmentSet = {
        CanUseEquipmentSets = function() return true end,
        GetEquipmentSetIDs = function() return { 0, 3 } end,
        GetEquipmentSetID = function(name) for id, set in pairs(sets) do if set.name == name then return id end end end,
        GetEquipmentSetInfo = function(id)
            local set = sets[id]
            if set then return set.name, 132626, id, set.worn == true, 16, 16, 0, 0, 0 end
        end,
        ModifyEquipmentSet = function(id, name) sets[id].name = name end,
        -- The swap itself: the client reports its end with the ID of the set that is worn now.
        EquipmentSetContainsLockedItems = function() return false end,
        UseEquipmentSet = function(id)
            for other, set in pairs(sets) do set.worn = other == id end
            world.widgets:FireEvent("EQUIPMENT_SWAP_FINISHED", true, id)
            return true
        end,
        GetEquipmentSetAssignedSpec = Noop, GetIgnoredSlots = function() return {} end,
        IsSlotIgnoredForSave = function() return false end,
    }
    env.UnitCastingInfo = Noop
    env.GetInventoryItemTexture, env.GetNumSpecializations = Noop, function() return 0 end
    env.GetNumSpecGroups = function() return 1 end
    local function Variant(name, context, size)
        return { name = name, enabled = true, conditions = { context = context },
            patch = { { path = { "auras3", "shared", "iconSize" }, value = size } } }
    end
    env.MSUF_GlobalDB.profiles = { Default = env.MSUF_DB,
        Healer = { profileVariants = { version = 1, entries = { Variant("Party", "party", 31), Variant("Arena", "arena", 49) } } } }
    core.RootDB.profiles.Healer = core.RootDB.profiles.Default
    Load("MSUF_Suite_CharacterPanel")
    return world, core, spaces.MSUF_Suite_CharacterPanel, sets
end

-- The Equipment tab as Runtime.lua paints it, with the real view.
local function OpenManager(env, panel)
    local native = env.CreateFrame("Frame", nil, env.UIParent)
    native.CloseButton = env.CreateFrame("Button", nil, native)
    local view = panel.View.New({}, nil, native, panel.View.NativeLayout({ left = {}, right = {}, weapons = {} }))
    view.unit, view.frame.shown = "player", true
    local module = { kind = "character", tab = "gear", view = view, gear = { rows = {} }, wantsSetManager = true }
    panel.GearActions.Sync(module)
    local function Paint()
        panel.GearActions.Present(module, false)
        view:ShowRailGroups({ { title = "Attributes", rows = {} } }, false, false)
    end
    Paint()
    return view.setPane, module, Paint
end

local function Client(flavor)
    local world, core, panel, sets = Login(flavor)
    local env = world.env
    local menu
    env.MenuUtil = { CreateContextMenu = function(owner, generator, ...)
        menu = Item()
        generator(owner, menu, ...)
    end }
    local pane, module, Paint = OpenManager(env, panel)
    -- The client sends no click to a disabled button.
    local function Click(button, mouse)
        if button:IsEnabled() then button:GetScript("OnClick")(button, mouse) end
        world.widgets:RunTimers()
    end
    local function ClickSet(name, mouse)
        menu = nil
        for _, row in ipairs(pane.list.buttons) do if row.set and row.set.name == name then Click(row, mouse) end end
        return menu
    end
    local function Choices(name)
        return Find(assert(ClickSet(name, "LeftButton"), "a left click on the set " .. name .. " opened no menu"), "Assign profile")
    end
    local function State()
        local auras = env.MSUF_DB.auras3
        return core.SuiteProfiles.Active(), auras and auras.shared and auras.shared.iconSize
    end
    -- Every Suite profile is offered, one whose frames know variants with those below it.
    local choices = Choices("Raid")
    assert(Texts(choices) == "None|Default|Healer" and Texts(Find(choices, "Healer")) == "Automatic|Arena|Party",
        "the menu does not offer the profiles and their variants: " .. Texts(choices))
    assert(Find(choices, "None"):Chosen() and not Find(choices, "Default"):Chosen()
        and not Find(choices, "Healer", "Automatic"):Chosen(), "a set without a profile does not show None as its choice")
    assert(not pane.equip:IsEnabled(), "Equip is offered for a worn set without a profile, where it does nothing")
    -- Equip follows the choice at once: no game event and no other click comes in between.
    Find(choices, "Healer", "Arena"):Pick()
    assert(pane.equip:IsEnabled(), "Equip stays off although the worn set has a profile to apply")
    Find(Choices("Raid"), "None"):Pick()
    assert(not pane.equip:IsEnabled(), "Equip stays on although the worn set has no profile any more")
    Find(Choices("Raid"), "Healer", "Arena"):Pick()
    choices = Choices("Raid")
    assert(Find(choices, "Healer", "Arena"):Chosen() and not Find(choices, "Healer", "Automatic"):Chosen()
        and not Find(choices, "None"):Chosen(), "the menu does not show the profile that was assigned")
    assert(Find(Choices("Travel"), "None"):Chosen(), "the profile of one set also shows on another set")

    -- The details of a slot take the place of the sets while the menu is open: the choice counts, Equip shows it later.
    choices = Choices("Raid")
    module.view.detailSlot = 1
    Paint()
    Find(choices, "None"):Pick()
    module.view.detailSlot = nil
    Paint()
    assert(not pane.equip:IsEnabled() and Find(Choices("Raid"), "None"):Chosen(), "a choice made over the slot details got lost")
    Find(choices, "Healer", "Arena"):Pick()

    -- The worn set has a profile now, so Equip has something to do: it applies the profile.
    assert(State() == "Default", "assigning a profile already switched to it")
    Click(pane.equip)
    local profile, size = State()
    assert(profile == "Healer" and size == 49, "Equip did not apply the worn set's profile and variant")

    -- A set that is put on brings its own profile.
    Find(Choices("Travel"), "Default"):Pick()
    ClickSet("Travel", "RightButton")
    Click(pane.equip)
    assert(sets[3].worn and State() == "Default", "putting on a set did not activate its profile")

    -- Renaming a set in its editor keeps the profile.
    ClickSet("Raid", "RightButton")
    Click(pane.edit)
    pane.editor.input:SetText("Mythic")
    Click(pane.editor.accept)
    assert(sets[0].name == "Mythic", "the editor did not rename the set")
    panel.GearActions.Refresh(module)
    Paint()
    choices = Choices("Mythic")
    assert(Find(choices, "Healer", "Arena"):Chosen(), "renaming a set lost its profile")

    -- None takes the profile off again.
    Find(choices, "None"):Pick()
    choices = Choices("Mythic")
    assert(Find(choices, "None"):Chosen() and not Find(choices, "Healer", "Arena"):Chosen(), "None did not remove the set's profile")
    ClickSet("Mythic", "RightButton")
    Click(pane.equip)
    assert(sets[0].worn and State() == "Default", "a set without a profile switched the profile")

    -- A choice in a menu that outlived its set manager changes nothing.
    choices = Choices("Mythic")
    panel.GearActions.CloseManager(module)
    Paint()
    Find(choices, "Healer", "Arena"):Pick()
    assert(not core.EquipmentProfiles.Get(0, "Mythic"), "a closed set manager still assigned a profile")
    assert(#world.reported == 0, tostring(world.reported[1]))
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do Client(flavor) end
print("suite_character_set_profiles_contract OK")
