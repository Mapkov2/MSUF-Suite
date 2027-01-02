local _, P = ...
-- The rows of the Nameplates inspector's All settings and of its overlays:
-- the shared editor rows (Menu/EditorSettingRows.lua: one row per setting or
-- shared control with its real control and catalog identity, the changed
-- marker, the reset, the hint, the geometry row and the number fields) with
-- the nameplate rules below: the skin switches (friendly kinds through
-- Blizzard's visibility CVars; a kind turned on while the module is off skins
-- only that kind), "Keep Blizzard setting" switches that follow Blizzard, the
-- font settings that turn on themselves, the text sizes the shared font keeps
-- in their overrides, and the names of host settings and overlays.
local ID = "nameplates"
local mod = P.EditorShell.Module(ID)
local Rows = P.EditorSettingRows.New(mod)
P.NameplatesSettingRows = Rows
local A = mod.adapter
local Text = P.Suite.NameplateText

Rows.OVERLAY_TITLES = {
    visibilityRules = "Visibility rules", stackingDistance = "Stacking and distance",
    clickAndRange = "Click area and range", spellList = "Find aura by name or ID",
    spellEmphasis = "Spell emphasis", personalDisplay = "Personal resource display",
    dotColors = "DoT health colors", allPlates = "For all nameplates",
}
-- Host settings without a catalog rule: their row label.
A.LinkLabels = {
    ["nameplates.fontColorR"] = "Default font color", ["nameplates.nameColorMode"] = "Player name color",
    ["nameplates.nameColorR"] = "Custom player name color",
    ["nameplates.shortenNames"] = (P.T.nameShorteningIcon or "") .. P.Tr("Shorten names"),
    ["colors.npc.color.friendly"] = "Friendly NPC color", ["general.kickReadyShowNameplates"] = "Interrupt ready glow",
}

-- Fonts sections use MSUF's selected frame scope. Opening one from here selects Nameplates.
function A.OpenHostLink(page, section, key)
    if page == "opt_fonts" and P.NameplateFonts.HasLinks() then
        return P.Suite.HostBridge.OpenNameplateFonts(P.M, section, key)
    end
end

-- Whether the Suite's own text settings show instead of MSUF's shared font.
function A.SuiteFont() return not P.NameplateFonts.UsesSharedFont() end

-- Inline colors on this page; Bars and font settings turn their override on
-- themselves (rule.autoOverride), font switches that need no override too.
-- An aura row's label without the plate type and part the inspector already names (rule.short).
function A.Proxy(proxy, rule)
    if P.NameplateFonts.TurnsOnItself(rule.key) then proxy.enableKey = false end
    -- Pick the list and its type before enabling a row. A blank flow list otherwise shows every matching aura.
    if rule.key:match("^aura%a+Custom%dType$") then proxy.enableKey = false end
    if rule.short then proxy.label = rule.short end
    if rule.key == "nativeSize" then proxy.label = "Blizzard base size" end
    if rule.key:match("MinibossColor$") then proxy.label = "Miniboss" end
end

------------------------------------------------------------------ presence
-- List and picker switches include inherited groups.
local AURA = { auras = "Debuffs", buffs = "Buffs", controlAura = "Control" }
local StandardPresence = Rows.Presence
function Rows.Presence(part, scope)
    local kind = AURA[part.key]
    if not kind or scope == "friendlyNpc" then return StandardPresence(part, scope) end
    local display, view = P.Suite.NameplateAuraDisplay, P.NameplatesPreviewState.View(scope)
    local shown, differ = nil, false
    for _, group in ipairs(display.NativeGroups[scope]) do
        local on = display.NativeShown(view, group, kind)
        if shown ~= nil and shown ~= on then differ = true end
        shown = shown or on
    end
    return mod.registry.PresenceFor(part, scope), shown, differ
end

local function SkinScope(key)
    for scope, skin in pairs(P.Suite.NameplateExtensions.SkinKeys or {}) do
        if skin == key then return scope end
    end
end

-- A faction-only badge is independent of the class switch.
function Rows.ClassOn(key)
    local mode = P.Get(ID, key)
    return mode == 2 or mode >= 4
end

function Rows.ClassValue(key, on)
    local mode = P.Get(ID, key)
    if mode == 3 or mode == 4 then return on and 4 or 3 end
    if Rows.ClassOn(key) == on then return mode end
    return Rows.SwitchValue(key, on)
end

function A.PresenceOn(key, record)
    if key == "friendlyIdentityIcons" or key == "enemyIdentityIcons" then return Rows.ClassOn(key) end
    if key == "friendlyTargetMarker" or key == "friendlyNpcTargetMarker" then
        local hide = P.Suite.NameplateKinds.Key(P.Suite.NameplateKinds.KindOf(key), "enemyTargetHideFriendly")
        return P.Get(ID, key) and not P.Get(ID, hide)
    end
    local target = key:match("^(%a+)HighlightTarget$")
    if target then
        local view = P.NameplatesPreviewState.View(target)
        return view.highlightTarget or not view.hideTargetBorder and view.selectionBorder ~= 3
            and not P.Suite.NameplateStyle.ClassicNativePlate(P.Get(ID, "nativeStyle"))
    end
    local kind = key:match("^(%a+)HighlightAggro$")
    if kind then return P.Suite.NameplateStyle.AggroHighlightEnabled(P.NameplatesPreviewState.View(kind)) end
    local scope = SkinScope(key)
    if scope == "friendly" or scope == "friendlyNpc" then return P.Suite.FriendlyNameplateShown(scope) == true end
    if scope and not P.Get(ID, "enabled") then return false end
    if P.Get(ID, key) == P.EditorSettingRows.OffValue(record) then return false end
    -- "Keep Blizzard setting": on while Blizzard's own setting is.
    local inherited = P.NameplatesElements.Inherited(key, Rows.Rule(key))
    return inherited ~= false
end

-- A skin switch: friendly kinds through Blizzard's visibility CVars, and
-- turning a kind on while the module is off skins only that kind.
local function SetSkin(scope, key, on)
    local values
    if on and not P.Get(ID, "enabled") then
        values = { enabled = true }
        for _, skin in pairs(P.Suite.NameplateExtensions.SkinKeys) do values[skin] = skin == key end
    end
    if scope == "friendly" or scope == "friendlyNpc" then return P.SetFriendlyNameplateVisibility(scope, on, values) end
    return P.SetMany(ID, values or { [key] = on })
end

function A.WritePresence(part, scope, on, keys)
    if AURA[part.key] and scope ~= "friendlyNpc" then return P.SetNameplateAuraFlags(keys, on) end
    if #keys ~= 1 then return nil end
    if part.key == "identity" then return P.Set(ID, keys[1], Rows.ClassValue(keys[1], on)) end
    if keys[1] == "friendlyTargetMarker" or keys[1] == "friendlyNpcTargetMarker" then
        local values = { [keys[1]] = on }
        if on then values[P.Suite.NameplateKinds.Key(P.Suite.NameplateKinds.KindOf(keys[1]), "enemyTargetHideFriendly")] = false end
        return P.SetMany(ID, values)
    end
    if part.key == "targetBorder" then
        return P.SetMany(ID, { [keys[1]] = on, [scope .. "HideTargetBorder"] = not on })
    end
    local kind = keys[1]:match("^(%a+)HighlightAggro$")
    if kind then return P.SetMany(ID, { [keys[1]] = on, [kind .. "HighlightAggroOverride"] = true }) end
    local scope = SkinScope(keys[1])
    if scope then return SetSkin(scope, keys[1], on) end
end

