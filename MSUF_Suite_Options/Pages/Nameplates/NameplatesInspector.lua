local _, P = ...
-- The inspector of the Nameplates editor: the shared editor inspector
-- (Menu/EditorInspector.lua: breadcrumb, switch, "Applies to", shortcut chips,
-- status line, Basics | All settings) on the plate kind the top bar shows.
-- NameplatesPreviewLayout.lua places the column at every page width (EditorShell.Columns:
-- WIDTH, NARROW_WIDTH or 360 in narrow windows). The nameplate parts: the selected element
-- of the preview, MSUF's nameplate font rows in Basics, and the setting that
-- keeps a part off while its switch is on.
local ID = "nameplates"
local mod = P.EditorShell.Module(ID)
local Inspector = P.EditorInspector.New(mod)
P.NameplatesInspector = Inspector
Inspector.WIDTH, Inspector.NARROW_WIDTH = 432, 400
local A = mod.adapter

-- The plate kind the inspector and the parts list's switches show.
function A.InspectorScope(ui)
    local workspace = P.NameplatesWorkspace
    if workspace and workspace.ui then return workspace.Kind() end
    return ui.scope or ui.sampleKind or "enemy"
end

-- Homes that are off while only the name shows (EditorHomesList): all but the whole plate and the name, listed under
-- that line; the key names the setting that turns the bars back on.
local NAME_ONLY = { enemy = "enemyPlateNameOnly", neutral = "neutralPlateNameOnly", friendlyNpc = "friendlyNPCs" }
A.HomesDimmed = { title = "Off while only the name shows", Key = function(_, home, scope)
    if home.key == "plate" or home.key == "name" or P.Get(ID, "enabled") == false then return nil end
    if scope == "friendly" then
        local mode = P.Get(ID, "friendlyNamesOnly")
        local native = mode == 1 and P.Suite.NameplateStyle.NativeToggle("nameplateShowOnlyNameForFriendlyPlayerUnits", false)
        return (mode == 2 or mode == 3 or native) and "friendlyNamesOnly" or nil
    end
    return P.Suite.NameplateExtensions.CustomNameOnly(P.S.Config(ID), scope, true) and NAME_ONLY[scope] or nil
end }

-- The selected element's part (nil: a part picked without an element row,
-- ui.inspectedKey, or the whole nameplate).
function A.CurrentPart(ui)
    local def, handle = P.NameplatesElements.Current(ui)
    if def and def.key == "castShield" then return "cast", handle end
    return def and def.key, handle
end

-- The bar look of the plate type shown (NameplatesSettingEditors.lua Rows.BarLook) as the Basics row.
local function BarLookRows()
    local Rows, registry = P.NameplatesSettingRows, P.NameplatesRegistry
    local scope = P.NameplatesWorkspace.Kind()
    local fillKey = registry.Stored(scope, "enemyNativeHealthFillTexture")
    local overrideKey = registry.Stored(scope, "enemyBarsOverride")
    local fill, override = Rows.Rule(fillKey), Rows.Rule(overrideKey)
    if not (fill and override) then return nil end
    local data, overrideRow = P.RuleRow(Rows.PAGE, ID, Rows.Proxy(fill)), P.RuleRow(Rows.PAGE, ID, Rows.Proxy(override))
    if not (data and overrideRow) then return nil end
    Rows.BarLook(data, overrideRow, overrideKey)
    return { data }
end

-- MSUF's nameplate font face and outline stand for the shared font in Basics.
A.BasicsRows = { hostNameplateFont = function() return P.NameplateFonts.HostRows() end, barLook = BarLookRows }

------------------------------------------------------------------ header chips
-- The old page's shortcuts (DECISIONS.md "Shortcuts"): Colors on every part
-- with colors (the whole nameplate shows the old Style palette: the frame
-- colors and every color of the plate type and, on enemy and neutral plates, the
-- quest and cast-health colors, plus the aura DoT colors on enemy plates), Outline on
-- the frame parts, Layer where a part has one (the castbar's foreground switch too).
-- Every plate type has its own keys (kind .. "BorderSize"); the enemy keys name the setting on any type.
local SIDES = { enemy = "enemy", neutral = "enemy", friendly = "friendly", friendlyNpc = "friendly" }
local ENEMY_EXTRA_COLORS = { "enemyQuestNeutralColor", "enemyQuestHostileColor", "enemyCastHealthInterruptible",
    "enemyCastHealthLocked" }
-- Shadow and Glow have no row of their own in MSUF's Frame Outline overview:
-- it opens on their plate type's border (DECISIONS.md, kind .. "BorderSize").
local OUTLINE = { border = "BorderSize", outerFrame = "OuterFrameSize", shadow = "BorderSize", glow = "BorderSize",
    cast = "CastOutlineSize", castIcon = "CastIconBorderSize", enemyPower = "PowerBorderSize" }
local HIGHLIGHT_PARTS = { highlightBorders = true, targetBorder = true, focusBorder = true, mouseoverBorder = true,
    aggroBorder = true }

local function SkipsPalette(rule)
    local section = rule.section or ""
    return P.NameplateFonts.OwnsColor(rule) or section == "plateExtraText" or section == "plateExtras" or section == "plateTextDisplay"
        or section == "nameText" or rule.key:match("^aura") ~= nil
end

local function StylePalette(scope)
    local rules, seen, catalog, registry = {}, {}, P.catalog[ID], P.NameplatesRegistry
    local function Add(rule)
        if rule and rule.color and not rule.hidden and not seen[rule.key] then rules[#rules + 1], seen[rule.key] = rule, true end
    end
    for _, suffix in ipairs({ "BorderColor", "BackdropColor", "OuterFrameColor", "GlowColor" }) do Add(catalog.rules[scope .. suffix]) end
    for _, rule in ipairs(catalog.controls or {}) do
        if rule.color and not SkipsPalette(rule) then
            local owner = registry.ScopeOf(rule.key) or rule.section == "combatExtensions" and "enemy"
            if not owner or owner == scope then Add(rule) end
        end
    end
    if SIDES[scope] == "enemy" then
        for _, name in ipairs(ENEMY_EXTRA_COLORS) do Add(catalog.rules[registry.Stored(scope, name)]) end
    end
    return rules
end

-- MSUF's own colors a part holds (registry flag color, by their editor): no
-- row of their own, the part's ::: palette lists them (EditorChips asks for
-- their targets when the picker opens).
local HOST_COLORS = {
    defaultFontColor = function() return not P.NameplatesSettingRows.SuiteFont() and P.NameplateFonts.DefaultColorTarget() end,
    friendlyNpcColor = function() return P.NameplateFonts.FriendlyNPCColorTarget() end,
    playerCustomColor = function() return P.NameplateFonts.NameColorTarget() end,
}
function A.HostColor(_, record)
    local target = HOST_COLORS[record.editor]
    if target then return target() end
end

-- The enemy Whole nameplate's palette also holds the aura DoT colors.
local function WithDots(hosts)
    return function()
        local targets = P.NameplatesAuraUI.ColorTargets()
        for _, target in ipairs(hosts and hosts() or {}) do targets[#targets + 1] = target end
        return targets
    end
end

-- The whole nameplate shows the old Style palette; every other part its own
-- colors (EditorChips' default: catalog colors and host colors).
function A.Colors(part, kind)
    local rules, relevant, hosts = P.EditorChips.DefaultColors(mod, part, kind)
    -- Keep the text shortcut in the legacy bar palette. Homes use their own section palettes.
    if part.key == "enemyPower" and rules and not mod.spec.homes then
        local text = mod.rows.Rule(P.NameplatesRegistry.Stored(kind, "enemyPowerTextColor"))
        if text and not text.hidden then rules[#rules + 1] = text end
    end
    if part.key == "name" then return rules, relevant, hosts, true end
    if part.key == "healthText" or part.key == "castText" or part.key == "castTarget" or part.key == "castTime" then
        return rules or {}, relevant, function()
            local targets = hosts and hosts() or {}
            local color = P.NameplateFonts.UsesSharedFont(kind) and P.NameplateFonts.DefaultColorTarget()
            if color then targets[#targets + 1] = color end
            return targets
        end
    end
    if part.key ~= "plate" then return rules, relevant, hosts end
    local scope = kind or "enemy"
    return StylePalette(scope), nil, scope == "enemy" and WithDots(hosts) or hosts
end

function A.Outline(part, kind)
    local scope = kind or "enemy"
    if part.key == "mouseoverBorder" then return scope .. "MouseoverBorderSize" end
    if HIGHLIGHT_PARTS[part.key] then return scope .. "HighlightBorderSize" end
    local field = OUTLINE[part.key]
    return field and scope .. field or nil
end

-- The Layer chip (two stacked squares) selected the part's element in the
-- preview: MSUF's layer overview opens for it (Menu/PreviewLayerMenu.lua); an
-- older host gets the Suite's own layer menu at the chip.
function A.LayerOptions(ui) return P.NameplatesEditorGeometry.LayerOptions(ui) end
function A.OpenLayer(ui, anchor) return P.NameplatesEditorGeometry.OpenLayer(ui, anchor) end

function A.Layer(part, kind)
    if part.key == "cast" then return { (kind or "enemy") .. "CastForeground" } end
    local keys, registry = {}, P.NameplatesRegistry
    for _, group in ipairs(registry.GroupsFor(part, kind)) do
        for _, key in ipairs(registry.SettingsFor(part, group, kind)) do
            if registry.GeometryKind(registry.Setting(key), key) == "layer" then keys[#keys + 1] = key end
        end
    end
    return #keys > 0 and keys or nil
end
