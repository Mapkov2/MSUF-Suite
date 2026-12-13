local _, P = ...
local S, Tr = P.S, P.Tr
local PAGE, ID = "suite_buffReminders", "buffReminders"
local ADDON = "MSUF_Suite_BuffReminders"
-- The recommended consumables use Retail's items and equipment rules.
P.Requires.modernEquipment = function() return P.Suite.Client.modernEquipment == true end
P.Requires.foreverEquipment = function() return P.Suite.Client.isForever == true end

-- { catalog section, accordion title } in page order.
local SECTIONS = {
    { "tracking", "General reminders" },
    { "classReminders", "Class reminders" },
    { "demons", "Warlock demon choice" },
    { "recommended", "Recommended consumables", "modernEquipment" },
    { "foreverConsumables", "Consumables", "foreverEquipment" },
    { "visibility", "All reminders" },
    { "readycheck", "Ready check" },
    { "classVisibility", "Class and group reminders" },
    { "personalVisibility", "Personal spell reminders" },
    { "consumableVisibility", "Consumable and weapon reminders" },
    { "appearance", "Icons" },
    { "position", "Position" },
}

-- Class reminders and Warlock demon checks apply to their own class.
P.Gates[ID] = function(rule)
    local expected = rule.foreverClass
    if expected then
        local _, class = UnitClass("player")
        return P.Suite.Client.isForever == true and P.Suite.Public(class) and class == expected
    end
    local only = rule.onlyClass or (rule.section == "demons" and "WARLOCK" or nil)
    if only then
        local _, class = UnitClass("player")
        if P.Suite.Public(class) and type(class) == "string" and class ~= "" and class ~= only then
            return false, "Applies to another class."
        end
    end
    if rule.key == "readyCheckRaidBuffNames" then return P.Suite.Client.modernEquipment == true end
    if rule.key == "campfireBuff" or rule.key == "personalBuffWarningSeconds" then return P.Suite.Client.isForever == true end
    return true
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

-- The card's last button: shown only while the map potion reminder is on.
local function PotionMapButton(ctx)
    return function(_, button, key)
        if key ~= "action.potionMap" then return end
        P.M.AddTooltip(button, Tr("Add this map to the potion maps"),
            Tr("Adds the map you are on to Maps for the potion."), { hook = true })
        P.M.TrackRefresh(ctx, function() button:SetShown(P.Get(ID, "mapPotion") == true) end)
    end
end

local function SkinStatus(ctx)
    return function(body, y, width)
        local height = P.Suite.HostBridge.IconSkinStatusRow(P.M, ctx, body, 16, y - 8, width, P.IconSkinKey(ID))
        return height > 0 and y - 8 - height or y
    end
end

local function PlaySoundChoice(choice)
    if P.PreviewCanvas.Runtime(ADDON, "BuffRemindersPlaySound") then
        return S.BuffRemindersPlaySound(choice, P.Get(ID, "reminderSoundChannel"))
    end
end

local function BindSoundPicker(_, entries)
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

-- Typed item and spell fields: "Choose" opens the Cooldown Manager's picker;
-- a pick writes the ID as typing it would (a spell joins the list).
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

local function BindChoosers(ctx)
    return function(_, entries)
        for _, entry in ipairs(entries or {}) do
            local rule = entry.rule
            if entry.widget and (rule.items or rule.spells) then
                P.ReminderEditor.ChooseButton(ctx, entry.widget, rule.items and "item" or "spell",
                    function() return P.RuleEnabled(ID, rule) end, PickInto(rule))
            end
        end
    end
end

-- X and Y are set in Edit Mode (the "buffs" mover's drag or popup, attached, free or
-- beside the cursor): one line replaces their rows; the section reset still covers them.
local POSITION = { text = "X and Y are set in Edit Mode: drag the reminders or type them in their popup.",
    page = PAGE, id = ID, section = PAGE .. "_position", keys = { "x", "y" } }

local function AnchorGrid(ctx, all)
    return function(body, y, width)
        local rules = {}
        for _, rule in ipairs(all) do
            if rule.key ~= "x" and rule.key ~= "y" then rules[#rules + 1] = rule end
        end
        local section = POSITION.section
        local built = P.RuleRows(PAGE, ID, rules, nil, section)
        for i = #built.strings, 1, -1 do
            local rule = built.strings[i]
            if rule.key == "anchorTarget" then
                table.remove(built.strings, i)
                local row = P.Meta(PAGE, ID, rule.key, "setting", section)
                row.id, row.label, row.kind = rule.key, Tr(rule.label), "dropdown"
                row.get = function() return P.Get(ID, "anchorTarget") end
                row.set = function(value) return P.Set(ID, "anchorTarget", value) end
                row.values = function()
                    local values = P.Suite.HostBridge.EditAnchorChoices("external:msufsuite.buffreminders:buffs")
                    local current, found = P.Get(ID, "anchorTarget"), false
                    for _, value in ipairs(values) do if value.value == current then found = true end end
                    if not found then values[#values + 1] = { value = current, text = Tr("Unavailable") } end
                    return values
                end
                table.insert(built.rows, 1, row)
                table.insert(built.pending, 1, rule)
            end
        end
        local bottom, entries = P.RuleGrid(ctx, body, PAGE, ID, rules, y, width, nil, section, nil, built)
        return P.CDMPage.PositionNote(body, bottom, width, POSITION), entries
    end
end

local function Build(ctx)
    local b, ui = P.MenuWorkspace.Builder(ctx, { page = PAGE, module = ID, title = "Buff Reminders", height = 202,
        tabs = {
            { id = "reminders", label = "What to remind",
                sections = "buffReminders_module composer tracking classReminders demons recommended foreverConsumables readycheck" },
            { id = "visibility", label = "When to show", sections = "visibility classVisibility personalVisibility consumableVisibility" },
            { id = "appearance", label = "Appearance", sections = "appearance position" },
        } })
    P.MenuSamples.Reminders(ui)
    P.ModuleCard(ctx, b, PAGE, ID, {
        P.PlannerAction("preparation"),
        { "Add this map to the potion maps", AddPotionMap, nil, key = "potionMap" },
    }, { prepareControl = PotionMapButton(ctx) })
    P.ReminderEditor.Build(ctx, b)
    local choosers = BindChoosers(ctx)
    for _, section in ipairs(SECTIONS) do
        if not section[3] or P.Requires[section[3]]() then
            if section[1]:match("Visibility$") then
                P.ReminderVisibility.Build(ctx, b, section[1], section[2])
            else
                P.MenuWorkspace.Rules(ctx, b, PAGE, ID, PAGE .. "_" .. section[1], Tr(section[2]),
                    P.SectionRules(ID, section[1]), { open = false,
                        extra = section[1] == "appearance" and SkinStatus(ctx) or nil,
                        onBuilt = section[1] == "appearance" and BindSoundPicker or choosers,
                        grid = section[1] == "position" and AnchorGrid(ctx, P.SectionRules(ID, "position")) or nil })
            end
        end
    end
    P.MenuWorkspace.Finish(ui)
end

P.RegisterPage({ key = PAGE, label = "Buff Reminders", title = "Buff Reminders", build = Build, icon = { 7, 1 },
    nav = "combat", navOrder = 3,
    aliases = { "buffreminders", "buffs", "reminders", "consumables", "poisons", "deadly poison", "instant poison" } })
