local _, P = ...
-- The tiles of the tab "Reminders": every reminder is a tile with its real icon and a tick (the part's switch);
-- a click picks it and its settings stand under the grid (the picker home's sections). The groups are the registry's
-- list groups; a reminder of another class waits in "Other classes", muted but still reachable. The adapter hands
-- PickerRow to the picker home instead of the generic text tiles (EditorHomes: adapter.PickerRow).
local M, T, Tr = P.M, P.T, P.Tr
local List = P.ElementList
local ID = "buffReminders"
local TILE_H, TILE_GAP, ICON, HEAD_H, INFO_H = 50, 6, 32, 24, 50
local OTHER = "other"
local UNKNOWN = 134400
local SHOW_H = 34
local Tiles = {}
P.BuffRemindersTiles = Tiles

-- A spell ({ spell = id }) or an item ({ item = id }) whose icon stands for the tile; the question mark when the
-- client does not know it.
local ICONS = {
    classBuff = { spell = 6673 }, groupBuff = { spell = 21562 }, otherClassBuffs = { spell = 1126 },
    classReminders = { spell = 465 }, autoFood = { spell = 433 }, autoFlask = { item = 171276 },
    autoRune = { item = 190384 }, autoWeapon = { item = 171285 }, autoRoguePoisons = { spell = 2823 },
    recuperate = { spell = 1231411 },
    restockNotice = { item = 5512 }, petPassiveWarning = { spell = 883 }, demonChoiceWarning = { spell = 688 },
    foreverTankThorns = { spell = 467 }, foreverManaGem = { item = 8008 },
    foreverPetHappiness = { spell = 6991, item = 117 },
    healthstoneFromWarlock = { item = 5512 }, soulstoneOnAlly = { spell = 20707 }, beaconOnAlly = { spell = 53563 },
    campfireBuff = { spell = 818 }, mapPotion = { item = 171270 }, ownReminders = { spell = 1459 },
    readyCheckIssues = { spell = 59752 }, readyCheckRaidBuffNames = { spell = 6673 }, readyCheckMana = { spell = 5405 },
    foreverRaidFlask = { item = 13512 }, foreverRaidElixirs = { item = 13452 },
    foreverWellFed = { spell = 433 }, foreverSleepingBag = { item = 211527 },
    foreverMagicalAwareness = { spell = 1297774, item = 275730 },
    foreverWeaponItems = { item = 20749 }, foreverWeaponImbues = { spell = 2823 },
    -- Representative aura/item pairs from the Forever consumable rules.
    foreverIntellect = { spell = 11396, item = 9179 }, foreverStrength = { spell = 11405, item = 9206 },
    foreverAgility = { spell = 17538, item = 13452 }, foreverStamina = { spell = 12178, item = 10307 },
    foreverSpirit = { spell = 12177, item = 10306 }, foreverHealth = { spell = 3593, item = 3825 },
    foreverArmor = { spell = 11348, item = 13445 }, classDemonicSacrifice = { spell = 18788 },
    foreverGatherTracking = { spell = 2383 }, foreverFindTreasure = { spell = 2481 },
}

-- The first spell of a class reminder's plan on this client: the icon its sample shows (the module's own rule,
-- Preview.lua SampleSpell).
local function PlanSpell(def)
    local plan = P.Suite.Client.isForever and def.forever or def.retail
    if not plan then return nil end
    if plan.kind == "imbue" then
        local imbue = plan.imbues and plan.imbues[1]
        return imbue and (imbue.spell or imbue.spells and imbue.spells[1])
    end
    return plan.casts and plan.casts[1]
end

-- The class reminder (its tile's part key) whose plan casts `spell` on this client: a fixed icon of a class sample
-- (Preview.lua) names no switch. Built on the first ask (the definitions are fixed for the session).
local byCast
function Tiles.ClassReminderOf(spell)
    if not byCast then
        byCast = {}
        for _, def in ipairs(P.Suite.BuffReminderClassReminders) do
            local plan = P.Suite.Client.isForever and def.forever or def.retail
            for _, cast in ipairs(plan and plan.casts or {}) do byCast[cast] = byCast[cast] or def.key end
            for _, imbue in ipairs(plan and plan.imbues or {}) do
                if imbue.spell then byCast[imbue.spell] = byCast[imbue.spell] or def.key end
            end
        end
    end
    return byCast[spell]
end

local function RealIcon(texture)
    return P.Suite.Public(texture) and type(texture) == "number" and texture > 0 and texture ~= UNKNOWN and texture
end

local function Icon(part, def)
    local entry = ICONS[part.key]
    local spell = entry and entry.spell or def and def.key == part.key and PlanSpell(def)
    local texture = spell and RealIcon(C_Spell.GetSpellTexture(spell))
    if not texture and entry and entry.item then texture = RealIcon(C_Item.GetItemIconByID(entry.item)) end
    return texture or UNKNOWN
end

-- Whether the reminder is one of another class than the player's (the rule's own class gate).
function Tiles.OtherClass(part)
    local rule = part.presenceKey and P.catalog[ID].rules[part.presenceKey]
    local expected = rule and (rule.foreverClass or rule.onlyClass or rule.section == "demons" and "WARLOCK" or nil)
    if not expected then return false end
    local _, class = UnitClass("player")
    return P.Suite.Public(class) and type(class) == "string" and class ~= "" and class ~= expected
end

-- The class reminder definition of a part (nil for any other tile).
local function Def(part)
    for _, def in ipairs(P.Suite.BuffReminderClassReminders) do
        if def.key == part.key then return def end
    end
end

-- One sentence of what a tile does: the switch rule's tooltip.
function Tiles.Sentence(part)
    local rule = part.presenceKey and P.catalog[ID].rules[part.presenceKey]
    local text = rule and rule.tooltip
    return Tr(type(text) == "string" and text or "Shows an icon while this is missing.")
end

-- The part (on the tab When shown) whose areas decide where a tile's reminders show: the kind of reminder the runtime
-- files it under (class, personal or consumable), the module-wide areas for the ready check; nil where one tile
-- feeds two kinds (own spells are personal, own items consumable).
local PERSONAL = { autoRoguePoisons = true, campfireBuff = true, foreverGatherTracking = true, foreverFindTreasure = true }
local GROUP_KIND = { buffs = "kindClass", classes = "kindClass", helpers = "kindClass", consumables = "kindConsumable",
    ready = "areas" }
function Tiles.ShownIn(part)
    -- Own spells and items feed two kinds; the raid buff names are asked in any area (Preparation.lua ReadyCheckActions).
    if part.key == "ownReminders" or part.key == "readyCheckRaidBuffNames" then return nil end
    if part.key == "mapPotion" then return "kindConsumable" end
    return PERSONAL[part.key] and "kindPersonal" or GROUP_KIND[part.listGroup]
end

-- What "Show only in dungeons and raids" keeps off (Controller.lua).
local OUTSIDE = { showWorld = true, showScenarios = true, showBattleground = true, showArena = true }

-- Where the tile's reminders show now, in words: every area is on for All reminders and for the kind, or some are.
function Tiles.ShownText(kind)
    local data, rules, inside = P.BuffRemindersRegistryData, P.catalog[ID].rules, P.Get(ID, "instancesOnly")
    local prefix, on, total = kind == "areas" and "" or kind:sub(5):lower() .. "_", 0, 0
    for _, areas in ipairs({ data.AREAS, data.PVP_AREAS }) do
        for _, area in ipairs(areas) do
            if not rules[area].hidden then
                total = total + 1
                local shown = P.Get(ID, area) ~= false and P.Get(ID, prefix .. area) ~= false
                if shown and not (inside and OUTSIDE[area]) then on = on + 1 end
            end
        end
    end
    if on == total then return Tr("Everywhere") end
    if on == 0 then return Tr("Nowhere") end
    return Tr("In %d of %d areas"):format(on, total)
end

local function Groups(mod, parts)
    local order, byId = {}, {}
    for _, group in ipairs(mod.spec.listGroups or {}) do
        if group.id ~= "global" and group.id ~= "icons" and group.id ~= "shown" then
            byId[group.id] = { id = group.id, title = Tr(group.title), parts = {} }
            order[#order + 1] = byId[group.id]
        end
    end
    local other = { id = OTHER, title = Tr("Other classes"), parts = {} }
    for _, part in ipairs(parts) do
        local group = part.key ~= "demonChoiceWarning" and Tiles.OtherClass(part) and other or byId[part.listGroup]
        if group then group.parts[#group.parts + 1] = part end
    end
    for index, group in ipairs(order) do
        if group.id == "classes" then
            table.remove(order, index)
            order[#order + 1] = group
            break
        end
    end
    order[#order + 1] = other
    return order
end

-- Whether the tile's switch can be written now: out of combat, a reminder of the player's class, and its rule open
-- (a class reminder waits for the master switch of the class reminders; the standalone Forever ones do not).
local function Writable(mod, tile, scope, keys)
    if P.Combat() then return false, P.StatusLine("combat") end
    if tile.otherClass then return false, Tr("This reminder belongs to another class.") end
    keys = keys or mod.rows.Presence(tile.part, scope)
    local rule = keys and keys[1] and mod.rows.Rule(keys[1])
    if not rule then return false, Tr("This reminder is unavailable.") end
    local enabled, reason, key = P.RuleEnabled(ID, rule, nil, true)
    if key == "classReminders" then reason = Tr("Turn on Class and specialization buffs first.") end
    return enabled == true, reason
end

-- Flat tile borders have no hover suppression. Inset the sides so translucent corners draw once.
local function PaintBorder(tile, color, alpha)
    local lines = tile._suiteTileEdges or P.PreviewInteraction.CreateEdges(tile, "_suiteTileEdges", 1, 1, "BORDER")
    local r, g, b = color[1], color[2], color[3]
    if lines.r == r and lines.g == g and lines.b == b and lines.a == alpha then return end
    lines.r, lines.g, lines.b, lines.a = r, g, b, alpha
    for i = 1, 4 do lines[i]:SetColorTexture(r, g, b, alpha) end
end

local function Paint(mod, tile, focus, scope)
    local accent = T.colors.accent or T.colors.text
    local part = tile.part
    local keys, on = mod.rows.Presence(part, scope)
    local enabled, reason = Writable(mod, tile, scope, keys)
    local dim = on ~= true or (tile.tick ~= nil and not enabled)
    local selected = part == focus
    if tile.dim ~= dim then
        tile.dim = dim
        tile.icon:SetDesaturated(dim)
        tile.icon:SetAlpha(dim and 0.5 or 1)
    end
    if tile.selected ~= selected or tile.accentR ~= accent[1] or tile.accentG ~= accent[2] or tile.accentB ~= accent[3] then
        tile.selected, tile.accentR, tile.accentG, tile.accentB = selected, accent[1], accent[2], accent[3]
        tile.fill:SetColorTexture(accent[1], accent[2], accent[3], selected and 0.22 or 0)
    end
    local color = part == focus and T.colors.text or dim and T.colors.muted or T.colors.text
    if tile.text then tile.text:SetTextColor(color[1], color[2], color[3]) end
    if tile.tick then
        tile.tick.reason = reason
        if tile.tick.enabled ~= enabled then tile.tick.knob:SetDesaturated(not enabled) end
        List.PaintSwitch(tile.tick, on, enabled)
    end
    local edge = selected and accent or T.colors.border or T.colors.muted
    PaintBorder(tile, edge, selected and 1 or 0.6)
end

local function Tile(mod, env, row, part, width)
    local scope = env.scope
    -- Keep hover art inside the scrolling row, including while the pointer stands still.
    local tile = CreateFrame("Button", nil, row.frame)
    tile:SetSize(width, TILE_H)
    tile.localHighlight = tile:CreateTexture(nil, "HIGHLIGHT")
    tile.localHighlight:SetAllPoints(tile)
    tile.localHighlight:SetColorTexture(1, 1, 1, 0.08)
    tile.part, tile.otherClass = part, Tiles.OtherClass(part)
    tile.fill = tile:CreateTexture(nil, "BACKGROUND", nil, 2)
    tile.fill:SetAllPoints(tile)
    tile.icon = P.Suite.PrepareIconTexture(tile:CreateTexture(nil, "ARTWORK"), true)
    tile.icon:SetSize(ICON, ICON)
    tile.icon:SetPoint("LEFT", tile, "LEFT", 6, 0)
    tile.icon:SetTexture(Icon(part, Def(part)))
    tile.text = T.Font(tile, "GameFontHighlightSmall", "", T.colors.text, "control")
    local has = mod.registry.HasAnyPresence(part)
    if tile.text then
        tile.text:ClearAllPoints()
        tile.text:SetPoint("LEFT", tile.icon, "RIGHT", 6, 0)
        tile.text:SetWidth(width - ICON - 12 - (has and 30 or 6))
        tile.text:SetJustifyH("LEFT")
        tile.text:SetWordWrap(true)
        tile.text:SetMaxLines(0)
        tile.text:SetHeight(0)
        P.SetTranslatedText(tile.text, Tr(mod.registry.Label(part, scope) or part.label))
    end
    tile:SetScript("OnClick", function()
        if not P.Combat() then mod.nav.SelectPart(part.key, { view = true }) end
    end)
    if has then
        local holder = { texts = { presenceTitle = "On", presenceHelp = "Turning it off keeps its settings." }, ui = env.ui,
            model = { Presence = function() return true, select(2, mod.rows.Presence(part, scope)) == true end,
                Locked = function() return not Writable(mod, tile, scope) or nil end,
                SetPresence = function(_, _, on) return mod.rows.SetPresence(part, scope, on) end } }
        tile.tick = List.Switch(holder, tile, part, true)
        tile.tick:SetMotionScriptsWhileDisabled(true)
    end
    return tile
end

-- The picker row (editor id homePicker): the groups with their tiles, then the picked tile's name and sentence.
function Tiles.PickerRow(mod, env, row, spec)
    local parts = {}
    for _, part in ipairs(mod.homes.PartsOn(spec.home, env.scope)) do
        if mod.homes.HomeOf(part) == spec.home then parts[#parts + 1] = part end
    end
    local columns = math.max(1, math.min(3, math.floor((env.controlWidth + TILE_GAP) / 166)))
    local width = math.floor((env.controlWidth - TILE_GAP * (columns - 1)) / columns)
    row.caption = P.Text(row.frame, "Choose which reminders to show.", 16, 0, env.controlWidth, T.colors.muted)
    row.widgets[#row.widgets + 1] = row.caption
    local tiles, y, details = {}, -math.max(24, row.caption:GetStringHeight() + 6)
    for _, group in ipairs(Groups(mod, parts)) do
        if #group.parts > 0 then
            if not details and (group.id == "ready" or group.id == "classes" or group.id == OTHER) then
                details, y = y, y - INFO_H - 2 * SHOW_H - TILE_GAP
            end
            local heading = P.Text(row.frame, group.title, 16, y - 4, env.controlWidth, T.colors.text, "editorLabel")
            row.widgets[#row.widgets + 1] = heading
            y = y - math.max(HEAD_H, math.ceil(heading:GetStringHeight() or 0) + 6)
            local first, height = #tiles, TILE_H
            for _, part in ipairs(group.parts) do
                local tile = Tile(mod, env, row, part, width)
                tiles[#tiles + 1], row.widgets[#row.widgets + 1] = tile, tile
                if tile.text then height = math.max(height, math.ceil(tile.text:GetStringHeight()) + 10) end
            end
            for index = 1, #group.parts do
                local tile = tiles[first + index]
                tile:SetHeight(height)
                local column, line = (index - 1) % columns, math.floor((index - 1) / columns)
                tile:SetPoint("TOPLEFT", row.frame, "TOPLEFT", 16 + column * (width + TILE_GAP), y - line * (height + TILE_GAP))
            end
            y = y - math.ceil(#group.parts / columns) * (height + TILE_GAP)
        end
    end
    local bottom = details and y or y - INFO_H - 2 * SHOW_H
    y = details or y
    local name = P.Text(row.frame, "", 16, y - 8, env.controlWidth, T.colors.text)
    local sentence = P.Text(row.frame, "", 16, y - 28, env.controlWidth, T.colors.muted)
    local warning = P.Button(env.ctx, row.frame, "Remind me before it runs out", 16, y - INFO_H, env.controlWidth, function()
        if not P.Combat() then mod.nav.Reveal("remindBeforeMinutes") end
    end, nil, P.Meta(mod.page, ID, "action.warningTime", "ephemeral", env.sectionId))
    row.widgets[#row.widgets + 1] = warning
    -- "Show in": the areas of the tile's kind of reminder (no setting of its own); a click opens them on When shown.
    local showIn = P.Button(env.ctx, row.frame, "Show in", 16, y - INFO_H - SHOW_H, env.controlWidth, function()
        mod.nav.SelectPart(row.showKind, { view = true })
    end, nil, P.Meta(mod.page, ID, "action.showIn", "ephemeral", env.sectionId))
    row.widgets[#row.widgets + 1] = showIn
    local function Refresh()
        local focus = env.ui and mod.inspector.Part(env.ui)
        local inHome = focus and mod.homes.HomeOf(focus) == spec.home and focus or nil
        for _, tile in ipairs(tiles) do Paint(mod, tile, inHome, env.scope) end
        name:SetText(inHome and (mod.registry.Label(inHome, env.scope) or inHome.label) or "")
        sentence:SetText(inHome and Tiles.Sentence(inHome) or "")
        row.showKind = inHome and Tiles.ShownIn(inHome) or nil
        warning:SetShown(row.showKind ~= nil and row.showKind ~= "areas")
        P.SetButtonText(warning, Tr("Remind me before it runs out") .. "   " .. Tr("%d min"):format(P.Get(ID, "remindBeforeMinutes")))
        showIn:SetShown(row.showKind ~= nil)
        if row.showKind then P.SetButtonText(showIn, ("%s: %s  ›"):format(Tr("Show in"), Tiles.ShownText(row.showKind))) end
    end
    Refresh()
    M.TrackRefresh(env.ctx, Refresh)
    -- The settings column repaints a row on every layout: a pick moves the highlight and the Show in row at once.
    row.repaint = Refresh
    return bottom
end
