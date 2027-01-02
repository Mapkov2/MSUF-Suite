local _, P = ...
-- The Buff Reminders adapter for the shared editor shell (Menu/EditorShell.lua lists every hook).
-- BuffRemindersRegistry.lua hands it to P.EditorShell.Register at load; BuffReminders.lua adds the tab and
-- preview hooks on page build. The editors below host the page's own builders (spell picker, sound picker,
-- composer, anchor choices) as rows of the settings column.
local S, M, Tr = P.S, P.M, P.Tr
local ID, PAGE, ADDON = "buffReminders", "suite_buffReminders", "MSUF_Suite_BuffReminders"
local A = { Editors = {} }
P.BuffRemindersAdapter = A

local function Mod() return P.EditorRegistry.Module(ID) end

-- The Border effect menu already names the reminder. Keep the full label in the search catalog.
function A.Proxy(proxy, rule)
    if rule.label == "Reminder highlight color" then proxy.label = "Highlight color" end
end

-- The catalog row of one setting, with its entries (rows.CatalogRow keeps none); `built` = a hidden rule's own row.
local function Grid(env, row, key, built, top)
    local mod = Mod()
    local rule = mod.rows.Rule(key)
    if not rule then return top or 0, {} end
    local proxy = mod.rows.Proxy(rule)
    local y, entries = P.RuleGrid(env.ctx, row.frame, mod.page, ID, { proxy }, top or 0, env.controlWidth, mod.adapter.KeyFn,
        env.sectionId, 1, built and built(proxy))
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    return y, entries or {}
end

------------------------------------------------------------------ item and spell fields
-- Typed item and spell fields: "Choose" opens the Cooldown Manager's picker; a pick writes the ID as typing it
-- would (a spell joins the list).
local function PickInto(rule)
    return function(id)
        local ok, reason = false, nil
        if P.RuleEnabled(ID, rule) then
            if rule.spells then ok, reason = P.ReminderEditor.Add("spell", tostring(id))
            else ok, reason = P.Set(ID, rule.key, tostring(id)) end
        end
        P.Refresh()
        if not ok then return reason or "That did not work." end
    end
end

local function BindChoosers(ctx, entries)
    for _, entry in ipairs(entries or {}) do
        local rule = entry.rule
        if entry.widget and (rule.items or rule.spells) then
            P.ReminderEditor.ChooseButton(ctx, entry.widget, rule.items and "item" or "spell",
                function() return P.RuleEnabled(ID, rule) end, PickInto(rule))
        end
    end
end

function A.Editors.idField(env, row, spec)
    local y, entries = Grid(env, row, spec.keys[1])
    BindChoosers(env.ctx, entries)
    return y
end

------------------------------------------------------------------ sound
local function PlaySoundChoice(choice)
    if P.PreviewCanvas.Runtime(ADDON, "BuffRemindersPlaySound") then
        return S.BuffRemindersPlaySound(choice, P.Get(ID, "reminderSoundChannel"))
    end
end

local function BindSoundPicker(entries)
    for _, entry in ipairs(entries or {}) do
        local widget, rule = entry.widget, entry.rule
        if widget and rule.key == "reminderSound" then
            widget:SetScript("OnClick", function(anchor)
                if not P.RuleEnabled(ID, rule) then return end
                P.OpenSoundChoicePicker(anchor, P.Get(ID, rule.key), rule.choices,
                    function(value)
                        if P.RuleEnabled(ID, rule) then P.Set(ID, rule.key, value) end
                    end, PlaySoundChoice)
            end)
            widget:HookScript("OnHide", P.CloseSoundChoicePicker)
            return
        end
    end
end

function A.Editors.soundChoice(env, row, spec)
    local y, entries = Grid(env, row, spec.keys[1])
    BindSoundPicker(entries)
    return y
end

------------------------------------------------------------------ icon skin, anchor, potion maps, own list
-- The skin's status line (which skin the icons wear, and the way to its settings).
function A.Editors.iconSkin(env, row)
    local height = P.Suite.HostBridge.IconSkinStatusRow(M, env.ctx, row.frame, 16, 0, env.controlWidth, P.IconSkinKey(ID))
    return height > 0 and -height or 0
end

-- The anchor choices come from the Edit Mode host (the "buffs" mover); a value the host lacks reads Unavailable.
function A.Editors.anchorTarget(env, row, spec)
    local key = spec.keys[1]
    return (Grid(env, row, key, function(proxy)
        local data = P.Meta(PAGE, ID, key, "setting", env.sectionId)
        data.id, data.label, data.kind = key, Tr(proxy.label), "dropdown"
        data.get = function() return P.Get(ID, key) end
        data.set = function(value) return P.Set(ID, key, value) end
        data.values = function()
            local values = P.Suite.HostBridge.EditAnchorChoices("external:msufsuite.buffreminders:buffs")
            local current, found = P.Get(ID, key), false
            for _, value in ipairs(values) do if value.value == current then found = true end end
            if not found then values[#values + 1] = { value = current, text = Tr("Unavailable") } end
            return values
        end
        return { rows = { data }, pending = { proxy }, strings = {} }
    end))
end

-- The map the player stands on joins the map potion's list once.
local function AddPotionMap()
    local map = C_Map.GetBestMapForUnit("player")
    if not P.Suite.Public(map) or type(map) ~= "number" or map <= 0 then return end
    local value = P.Get(ID, "mapPotionMaps")
    for token in value:gmatch("%d+") do
        if tonumber(token) == map then return end
    end
    P.Set(ID, "mapPotionMaps", value == "" and tostring(map) or value .. "," .. map)
end

function A.Editors.potionMaps(env, row, spec)
    local y = Grid(env, row, spec.keys[1])
    local button = P.Button(env.ctx, row.frame, "Add this map to the potion maps", 16, y - 4, env.controlWidth, AddPotionMap,
        function() return P.Get(ID, "mapPotion") == true and not P.Combat() end,
        P.Meta(PAGE, ID, "action.potionMap", "action", env.sectionId))
    M.AddTooltip(button, Tr("Add this map to the potion maps"),
        Tr("Adds the map you are on to Maps for the potion."), { hook = true })
    row.widgets[#row.widgets + 1] = button
    return y - 34
end

function A.Editors.ownList(env, row)
    return -P.ReminderEditor.Content(env.ctx, row.frame, env.controlWidth, env.sectionId)
end

-- The two lists the composer writes (spell IDs, item:aura pairs) as typed text: a list the composer cannot show in full
-- (more than twelve entries, typed by hand) stays readable and editable.
function A.Editors.typedLists(env, row)
    local bottom = 0
    for _, key in ipairs({ "spellIDs", "items" }) do
        local entries
        bottom, entries = Grid(env, row, key, nil, bottom)
        BindChoosers(env.ctx, entries)
    end
    return bottom
end

------------------------------------------------------------------ the tiles of the tab Reminders
A.PickerRow = P.BuffRemindersTiles.PickerRow

------------------------------------------------------------------ where a kind of reminder shows
-- The areas of one kind (class, personal or consumable): the switches, and one button that gives the kind back
-- the areas of All reminders (every area on).
function A.Editors.kindAreas(env, row, spec)
    local mod = Mod()
    local section = spec.keys[1]:match("^(%a+)_show") .. "Visibility"
    local inherit = P.Button(env.ctx, row.frame, "Same as All reminders", 16, -4, env.controlWidth, function()
        P.ReminderVisibility.Inherit(section)
        P.Refresh()
    end, function() return not P.Combat() and not P.ReminderVisibility.UsesGlobal(section) end,
        P.Meta(PAGE, ID, section .. ".inherit", "ephemeral", env.sectionId))
    row.widgets[#row.widgets + 1] = inherit
    local rules = {}
    for _, key in ipairs(spec.keys) do rules[#rules + 1] = mod.rows.Proxy(mod.rows.Rule(key)) end
    local bottom, entries = P.RuleGrid(env.ctx, row.frame, mod.page, ID, rules, -34, env.controlWidth, mod.adapter.KeyFn,
        env.sectionId, 1)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    return bottom
end

------------------------------------------------------------------ search and reasons
A.Words = {
    classBuff = "raid buff class buff self buff shout fortitude intellect",
    groupBuff = "group buffs cast party raid",
    otherClassBuffs = "raid overview coverage buffs from other classes",
    autoFood = "food well fed eat", autoFlask = "flask phial", autoRune = "augment rune", autoWeapon = "oil weapon stone",
    recuperate = "recuperate heal recovery health regenerate gesundung erholen erholung",
    autoRoguePoisons = "poison deadly instant", petPassiveWarning = "pet passive hunter warlock",
    foreverPetHappiness = "hunter unhappy happiness feed pet",
    demonChoiceWarning = "warlock demon imp voidwalker felhunter felguard", mapPotion = "potion map dungeon raid",
    ownReminders = "own spell item custom composer add", readyCheckIssues = "ready check preparation",
    icons = "icon size shape border skin spacing columns", count = "count stack number font",
    alerts = "glow sound alert", place = "position anchor cursor x y", hide = "mounted resting dungeon only range",
    areas = "world dungeon raid mythic scenario timewalking pvp arena battleground bg", timing = "warning time minutes keystone",
}

-- The actions and fields the old page offered by control id: each lands on the row that builds it.
local CONTROL_ROWS = { ["action.potionMap"] = "mapPotionMaps", ["composer.kind"] = "items", ["composer.spell"] = "items",
    ["composer.item"] = "items", ["action.addReminder"] = "items" }
function A.TargetKey(target)
    local id = type(target.controlId) == "string" and target.controlId:match("^menu2%." .. PAGE .. "%." .. ID .. "%.(.+)$")
    return id and CONTROL_ROWS[id] or nil
end

function A.ReasonText(reason)
    local rule = type(reason) == "string" and P.catalog[ID].rules[reason]
    return rule and Tr("Off because: %s"):format(Tr(rule.label)) or nil
end

------------------------------------------------------------------ preview
-- The preview selects the tile of an icon (BuffRemindersPreview sets A.preview on page build).
function A.Select(_, part)
    local preview = A.preview
    if preview then preview:Select(part.key) end
end

-- A size or a place (search, a link): the part is selected and its fields stand under the preview; the shell
-- then focuses the field of the key (EditorNav.SelectInPreview).
function A.SelectInPreview() return true end
