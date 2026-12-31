local _, P = ...
-- The nameplate preview's elements: which group lists each one, the profile
-- switch that puts it on the plate (its presence) and how the preview shows
-- it. The element panel and the inspector read this model; the preview layer
-- rules stay in NameplatesEditorLayers.lua. Presence writes go through P.Set,
-- so the menu's history and undo cover them.
local ID = "nameplates"
local Elements = {}
P.NameplatesElements = Elements
local Layers, Registry = P.NameplatesEditorLayers, P.NameplatesRegistry

-- The unit frame's list order (MSUF 8.0 UnitEditorSections): Frame, Bars, Text, Auras, Status icons, Castbar. The
-- ids stay where parts stayed (saved fold state): Bars keeps the health bar's id. Icons and markers has no unit frame
-- counterpart and sits next to Status icons, the same preview layer.
Elements.GROUPS = {
    { id = "frame", title = "Frame" },
    { id = "health", title = "Bars" },
    { id = "text", title = "Text" },
    { id = "auras", title = "Auras" },
    { id = "icons", title = "Icons and markers", layer = "status" },
    { id = "status", title = "Status icons", layer = "status" },
    { id = "cast", title = "Castbar" },
}
Elements.GROUP_TITLE = {}
for _, group in ipairs(Elements.GROUPS) do Elements.GROUP_TITLE[group.id] = group.title end

-- The setting on the plate type of the sample: every plate type has its own keys (Registry.Stored); a setting
-- all types share keeps its name, one the type does not have is nil.
local function Stored(ui, name) return Registry.Stored(ui.scope or ui.sampleKind, name) end

-- Presence kinds. key(ui) names the profile setting; off is its "not on the
-- plate" value (false for a switch); invert stores true for off; can(ui)
-- says whether the setting decides presence in the current setup.
local function Bool(key) return { key = function(ui) return Stored(ui, key) end, off = false } end
local function Side(suffix) return { key = function(ui) return Stored(ui, ui.sampleKind .. suffix) end, off = false } end
local function Decor(key) return { key = function(ui) return Stored(ui, Layers.DecorSetting(ui, key)) end, off = false } end
local function Choice(key, off) return { key = function(ui) return Stored(ui, key) end, off = off } end
local function CastDetail(key)
    return { key = function() return key end, off = false, can = function() return P.Get(ID, "enemyCastDisplay") == 2 end }
end
local function Threat(key)
    return { key = function() return key end, off = false, can = function() return P.Get(ID, "threatSignalMode") == 2 end }
end
local AURA_KINDS = { auras = "Debuffs", buffs = "Buffs", controlAura = "Control" }
-- Enemy plates keep NPC and player auras apart: the switch writes both
-- (twin), so the part is on or off for every enemy plate.
local function AuraTwin(ui, layer)
    if ui.scope ~= "enemy" or ui.sampleKind ~= "enemy" then return nil end
    return P.Suite.NameplateAuraDisplay.NativeSetting(ui.enemyPlayer and "enemyNpc" or "enemyPlayer", AURA_KINDS[layer])
end
local function Aura(layer)
    return { key = function(ui) return Layers.AuraSetting(ui, layer) end,
        twin = function(ui) return AuraTwin(ui, layer) end,
        off = function(ui) return Layers.AuraGroup(ui) == "friendlyNpc" and 3 or false end,
        on = function(ui) return Layers.AuraGroup(ui) == "friendlyNpc" and 2 or true end,
        can = function(ui)
            local group = Layers.AuraGroup(ui)
            return group == "friendlyNpc" or P.Get(ID, group .. "AuraMode") == 2
        end }
end
local TARGET_ARROWS = {
    key = function(ui) return Stored(ui, ui.sampleKind == "friendly" and "friendlyTargetHideFriendly" or "enemyTargetMarker") end,
    off = function(ui) return ui.sampleKind == "friendly" end,
    on = function(ui) return ui.sampleKind ~= "friendly" end,
    can = function(ui) return ui.sampleKind ~= "friendly" or P.Get(ID, Stored(ui, "enemyTargetMarker")) == true end,
}

-- handle: the preview element selected for the row; context: the Edit
-- context that brings it into the sample; status: the status sample that
-- shows it; highlight: the highlight sample; side: only on that side.
Elements.LIST = {
    { key = "health", group = "health", handle = "Health", context = "anchor", locked = true },
    { key = "name", group = "text", handle = "Name", context = "text", presence = Side("NameVisible") },
    { key = "healthText", group = "text", handle = "HealthText", context = "text", presence = Side("HealthTextVisible") },
    { key = "powerText", group = "text", handle = "PowerText", context = "text", side = "enemy", presence = Bool("enemyPowerTextVisible") },
    { key = "level", group = "text", status = "Level", presence = Side("LevelEnabled") },
    { key = "cast", group = "cast", handle = "Cast", context = "cast", presence = Choice("enemyCastEnabled", 3) },
    { key = "castText", group = "cast", parent = "cast", handle = "CastText", context = "cast", presence = CastDetail("enemyCastSpellName") },
    { key = "castTime", group = "cast", parent = "cast", handle = "CastTime", context = "cast", presence = Side("CastTimeEnabled") },
    { key = "castIcon", group = "cast", parent = "cast", handle = "CastIcon", context = "cast", presence = CastDetail("enemyCastSpellIcon") },
    { key = "castTarget", group = "cast", parent = "cast", handle = "CastTarget", context = "cast", presence = CastDetail("enemyCastSpellTarget") },
    { key = "castShield", group = "cast", parent = "cast", handle = "CastShield", context = "cast" },
    { key = "enemyPower", group = "health", handle = "Power", context = "power", side = "enemy", presence = Bool("enemyPowerEnabled") },
    { key = "auras", group = "auras", handle = "Auras", context = "auras", presence = Aura("auras") },
    { key = "buffs", group = "auras", handle = "Buffs", context = "auras", presence = Aura("buffs"), notFriendlyNpc = true },
    { key = "controlAura", group = "auras", handle = "ControlAura", context = "auras", presence = Aura("controlAura"),
      notFriendlyNpc = true },
    { key = "raidIcon", group = "icons", status = "RaidIcon", presence = Side("RaidIcon") },
    -- Blizzard draws it on enemy-side plates only (NamePlateFriendlyFrameOptions.showClassificationIndicator).
    { key = "classification", group = "icons", status = "Classification", side = "enemy", presence = Choice("enemyRarityIcon", 3) },
    { key = "eliteMarker", group = "icons", status = "elite", presence = Side("EliteMarker") },
    { key = "questMarker", group = "icons", status = "quest", presence = Side("QuestMarker") },
    { key = "target", group = "icons", status = "target", presence = TARGET_ARROWS },
    -- Your class resource pips show on the target's plate, in the target arrows' sample.
    { key = "classResource", group = "icons", handle = "classResource", status = "target", presence = Bool("targetClassResource") },
    { key = "focusMarker", group = "icons", status = "focusMarker", side = "enemy", presence = Bool("enemyFocusMarker") },
    { key = "threshold", group = "icons", status = "Threshold", side = "enemy", presence = Bool("enemyThresholdEnabled") },
    { key = "softTarget", group = "icons", status = "SoftTarget" },
    { key = "backdrop", group = "frame", presence = Side("BackdropEnabled") },
    { key = "border", group = "frame" },
    { key = "outerFrame", group = "frame", presence = Decor("outerFrame") },
    { key = "shadow", group = "frame", presence = Decor("shadow") },
    { key = "glow", group = "frame", presence = Decor("glow") },
    { key = "highlightBorders", group = "frame" },
    { key = "targetBorder", group = "frame", highlight = "target", presence = Bool("enemyHighlightTarget") },
    { key = "focusBorder", group = "frame", highlight = "focus", presence = Bool("enemyHighlightFocus") },
    { key = "mouseoverBorder", group = "frame", highlight = "mouseover", presence = Bool("enemyHighlightMouseover") },
    { key = "mouseoverTexture", group = "frame", highlight = "mouseover", presence = Bool("enemyMouseoverTextureEnabled") },
    { key = "mouseoverGlow", group = "frame", highlight = "mouseover", presence = Bool("enemyMouseoverGlow") },
    { key = "mouseoverPattern", group = "frame", highlight = "mouseover", presence = Decor("mouseoverPattern") },
    { key = "mouseoverExtras", group = "frame", highlight = "mouseover" },
    { key = "mouseoverMarker", group = "frame", highlight = "mouseover", presence = Bool("enemyMouseoverMarkerEnabled") },
    { key = "aggroBorder", group = "frame", highlight = "aggro", side = "enemy" },
    { key = "threatFlash", group = "frame", side = "enemy", status = "Aggro", presence = Threat("threatFlash") },
    { key = "threatHighlight", group = "frame", side = "enemy", status = "Aggro", presence = Threat("threatHighlight") },
    { key = "targetScale", group = "frame" },
    -- The whole plate's Visibility and Opacity: no element of their own, the view shows the whole plate (Fit).
    { key = "visibility", group = "frame", wholePlate = true },
    { key = "opacity", group = "frame", wholePlate = true },
}

-- The rest of each plate kind's Status icons section (status texts and icons,
-- the extra text lines) and the custom aura groups: rows like the ones above,
-- inside their parent preview layer. Their switch is the kind's own setting.
local Style, Auras, X = P.Suite.NameplateStyle, P.Suite.NameplateAuraDisplay, P.Suite.NameplateExtensions
local function StatusItem(ui, element) return P.NameplatesStatus.Item(ui.scope or ui.sampleKind, element) end
local function AddStatus(element, label, nameOnly, group)
    Layers.AddChild(element, "status", label, nameOnly)
    Elements.LIST[#Elements.LIST + 1] = { key = element, group = group or "status", status = element, label = label, statusItem = true,
        presence = {
            key = function(ui) local item = StatusItem(ui, element) return item and (item.toggle or item.mode) end,
            off = function(ui) local item = StatusItem(ui, element) return item and not item.toggle and 1 or false end,
        } }
end
for _, item in ipairs(Style.Status or {}) do AddStatus(item.key, item.label, item.key == "StatusGroup") end
AddStatus("identity", "Player identity icons", true)
Layers.AddChild("classResource", "target", "Class resource")
Layers.AddChild("powerText", "enemyPower", "Power text")
local texts = X.TextIndicators or {}
Elements.NPC_TITLE = X.NPCTitleSource and texts[X.NPCTitleSource].element
-- The extra text lines are listed under Text (still children of the status layer).
for source = X.FirstTextSource or 1, X.LastTextSource or 0 do
    local text = texts[source]
    AddStatus(text.element, text.label, text.element == Elements.NPC_TITLE, "text")
end
for _, container in ipairs(Auras and Auras.Containers or {}) do
    Layers.AddChild(container.element, "auras", container.label)
    Elements.LIST[#Elements.LIST + 1] = { key = container.element, group = "auras", handle = container.element,
        context = "auras", label = container.label, auraContainer = container,
        presence = { off = false,
            key = function(ui) return Stored(ui, Auras.Prefix(Auras.Scope(ui.sampleKind), container) .. "Visible") end } }
end
-- The aura text placement the custom groups share, shown on the first one.
local SHARED_TEXT = {}
for _, text in ipairs({ { "auraCountdown", "Time", "Aura countdown position" }, { "auraStacks", "Stack", "Aura stack position" } }) do
    local key, part, label = unpack(text)
    Layers.AddChild(key, "auras", label)
    SHARED_TEXT["CustomOne" .. part] = key
    Elements.LIST[#Elements.LIST + 1] = { key = key, group = "auras", context = "auras", textHandle = "CustomOne" .. part,
        sharedText = part, label = label, presence = Bool("enemyAura" .. part .. "Text") }
end
-- The shared text shows on the custom aura groups only: with none of them on,
-- it is not on the plate, and the first group's switch puts one there.
local function NoAuraGroup(ui)
    local first
    for _, container in ipairs(Auras and Auras.Containers or {}) do
        local key = Stored(ui, Auras.Prefix(Auras.Scope(ui.sampleKind), container) .. "Visible")
        if key and P.Get(ID, key) == true then return nil end
        first = first or key
    end
    return first
end
Elements.BY_KEY = {}
for _, def in ipairs(Elements.LIST) do Elements.BY_KEY[def.key] = def end

-- Preview handles (the part after "enemy." or "friendly.") and their element.
-- The PvP marker belongs to the identity icons' part (its registry group).
local HANDLE_ELEMENT = { elite = "eliteMarker", quest = "questMarker",
    target = "target", targetRight = "target", targetPair = "target", pvpMarker = "identity" }
for _, def in ipairs(Elements.LIST) do
    if def.handle then HANDLE_ELEMENT[def.handle] = def.key end
    -- A custom aura group's duration bar handle belongs to its group.
    if def.auraContainer then HANDLE_ELEMENT[def.handle .. "DurationBar"] = def.key end
    if def.status and not def.handle and not HANDLE_ELEMENT[def.status] then HANDLE_ELEMENT[def.status] = def.key end
end

-- A registry part's extra handles (a custom aura group's countdown and stack
-- texts), collected once on first use.
local partHandles
local function PartHandle(element)
    if not partHandles then
        partHandles = {}
        for _, part in ipairs(P.NameplatesRegistry.Parts()) do
            for _, handle in ipairs(part.handles or {}) do partHandles[handle] = partHandles[handle] or part.key end
        end
    end
    return partHandles[element]
end

function Elements.ForHandle(handle)
    local id = handle and handle._key
    local element = id and id:match("^%a+%.(%a+)$")
    local shared = element and handle.previewUI and handle.previewUI.sharedAuraText and SHARED_TEXT[element]
    return element and Elements.BY_KEY[shared or HANDLE_ELEMENT[element] or PartHandle(element)] or nil
end

function Elements.Current(ui)
    local handle = ui.body._selectedHandle
    if handle then return Elements.ForHandle(handle), handle end
    return ui.inspectedKey and Elements.BY_KEY[ui.inspectedKey], nil
end

-- One name per part everywhere (list, inspector, preview): the registry's,
-- then the preview layer's for preview-only handles.
function Elements.Label(def, handle)
    local key = def and def.key
    local part = key and P.NameplatesRegistry.Part(key)
    if part and part.key == key and part.label then
        local scope = P.EditorRegistry.Scope(P.EditorRegistry.Module("nameplates"))
        return P.NameplatesRegistry.CustomName(part, scope) or part.label
    end
    local layer = key and Layers.Def(key)
    return layer and layer.label or def and def.label or handle and handle._label or ""
end

-- Whether the row belongs to the sample shown (side and plate kind).
local NPC_ONLY = { eliteMarker = true, questMarker = true }
function Elements.Applies(ui, def)
    if def.side and def.side ~= ui.sampleKind then return false end
    if def.notFriendlyNpc and ui.scope == "friendlyNpc" then return false end
    -- Players are never elite, rare or quest mobs: these markers are NPC plates' only.
    if NPC_ONLY[def.key] and ui.sampleKind == "friendly" and not ui.friendlyElite then
        return false
    end
    if def.statusItem then
        local scope = ui.scope or ui.sampleKind
        local item = StatusItem(ui, def.key)
        if not item or item.player and (scope == "neutral" or scope == "friendlyNpc")
            or def.key == Elements.NPC_TITLE and scope == "friendly" then return false end
        local style = Style.StatusByKey[def.key]
        if style and not Style.StatusSupported(style, ui.sampleKind) then return false end
    end
    return not Layers.NPCWorldNames(ui) or def.key == "name"
end

local function Value(spec, field, ui)
    local value = spec[field]
    if type(value) == "function" then return value(ui) end
    return value
end

-- "Keep Blizzard setting" (choice 1) shows the element only while Blizzard's
-- own setting does: the same reading as the setting's switch row
-- (NameplatesDirectSettings), cached per key.
local INHERIT = 1
local inheritedReads = {}
local function Inherits(rule)
    local first = rule.choices and rule.choices[INHERIT]
    return first == "Keep Blizzard setting" or first == "Keep Blizzard settings"
end
local function InheritedOn(key, rule)
    local read = inheritedReads[key]
    if read == nil then
        local row = P.RuleRow("suite_nameplates", ID, rule)
        read = row and row.kind == "toggle" and row.get or false
        inheritedReads[key] = read
    end
    if read then return read() == true end
end

-- Whether a switch set to "Keep Blizzard setting" is on now (Blizzard's own
-- setting); nil for another value or rule. The registry's switches
-- (NameplatesSettingRows.Presence) read it too.
function Elements.Inherited(key, rule)
    if not rule or P.Get(ID, key) ~= INHERIT or not Inherits(rule) then return nil end
    return InheritedOn(key, rule)
end

-- The presence setting and whether the element is on the plate. Nil key: the
-- element has no switch of its own here (it follows Blizzard or a sample).
function Elements.Presence(ui, def)
    local spec = def.presence
    if not spec or (spec.can and not spec.can(ui)) then return nil end
    local key = spec.key(ui)
    local rule = key and P.catalog[ID].rules[key]
    if not rule then return nil end
    local on = P.Get(ID, key) ~= Value(spec, "off", ui)
    if on then
        local inherited = Elements.Inherited(key, rule)
        if inherited ~= nil then on = inherited end
    end
    return key, on, rule
end

-- Whether the element shows on these nameplates: its switch is on and no
-- other setting (or Blizzard) hides it (NameplatesEditorLayers.Blocked).
-- The second result names the setting that hides it, when one does.
-- What hides the element apart from its own switch: a setting key, true
-- (no single setting), or nil.
function Elements.Blocker(ui, def)
    if def.sharedText then
        local group = NoAuraGroup(ui)
        if group then return group end
    end
    -- Blizzard's NPC world names are exactly the name these plates show.
    if def.key == "name" and Layers.NPCWorldNames(ui) then return nil end
    local blocked = Layers.Blocked(ui, def.key)
    if blocked then return blocked end
end

function Elements.On(ui, def)
    local key, on = Elements.Presence(ui, def)
    if key and not on then return false, key end
    local blocker = Elements.Blocker(ui, def)
    if blocker then return false, type(blocker) == "string" and blocker or nil end
    return true
end

-- The reason shown on an element another setting keeps off (a blocker from
-- Elements.Blocker / Elements.On).
function Elements.ReasonText(blocker)
    local rule = type(blocker) == "string" and P.catalog[ID].rules[blocker]
    if rule then return P.Tr("Off because: %s"):format(P.Tr(rule.label or blocker)) end
    return P.Tr("Not available on these nameplates.")
end

-- Extra words the element search matches (English; labels match translated).
Elements.WORDS = {
    health = "hp health bar life fill", name = "unit name text", healthText = "hp text percent value numbers",
    level = "lvl", cast = "castbar cast bar spell casting", castText = "spell name", castTime = "timer duration",
    castIcon = "spell icon", castTarget = "target name", castShield = "interrupt kick uninterruptible lock",
    enemyPower = "mana energy rage resource bar power", powerText = "mana energy rage resource power text value percent",
    auras = "debuffs dots", controlAura = "cc crowd control stun",
    raidIcon = "skull marker raid target icon", classification = "elite rare dragon", eliteMarker = "boss rare elite",
    questMarker = "quest objective", target = "arrows target indicator", threshold = "execute line",
    classResource = "combo points holy power chi runes pips",
    softTarget = "interact", backdrop = "background", border = "outline", roleFill = "type colors role colors npc colors",
    highlightBorders = "highlight glow thickness size order priority", threatFlash = "aggro threat",
    threatHighlight = "aggro threat glow", targetScale = "target size scale enlarge focus casting",
    CustomOne = "aura group custom 1 row", CustomTwo = "aura group custom 2 row", CustomThree = "aura group custom 3 row",
    Tracked = "dots aura group dots on target", auraCountdown = "timer duration cooldown text", auraStacks = "stacks count",
}

-- Why the switch cannot change now, or nil.
function Elements.Locked(ui, def)
    local key, _, rule = Elements.Presence(ui, def)
    if not key then return nil end
    if P.Combat() then return true end
    local enabled, reason = P.RuleEnabled(ID, rule, nil, true)
    if enabled then return nil end
    return reason or true
end

-- The second presence key a switch writes with its own (enemy NPC and enemy
-- player auras), or nil. The inspector can show a hint while the two differ.
function Elements.PresenceTwin(ui, def)
    local spec = def and def.presence
    local twin = spec and spec.twin and spec.twin(ui)
    return twin and P.catalog[ID].rules[twin] and twin or nil
end

-- The whole nameplate (the global part): pinned first in the list. It is
-- what the inspector shows while nothing is selected (Elements.Current is nil).
Elements.GLOBAL = { key = "plate", label = "Whole nameplate", global = true }

function Elements.SelectGlobal(ui)
    if P.Combat() then return end
    ui.inspectedKey, ui.suspendedSelection = nil, nil
    ui:Select(nil)
    ui:RefreshSelection()
end

-- Choice settings remember their last "on" value for the session, so taking
-- an element off and back on keeps its mode.
local restore = setmetatable({}, { __mode = "k" })
function Elements.SetPresence(ui, def, on)
    local key, current, rule = Elements.Presence(ui, def)
    if not key or current == on or Elements.Locked(ui, def) then return false end
    local spec = def.presence
    local off = Value(spec, "off", ui)
    local value = off
    local profile = P.Suite.DB
    local remembered = restore[profile]
    if on then
        value = Value(spec, "on", ui)
        if value == nil then
            if off == false then value = true
            else value = remembered and remembered[key] or (rule.default ~= off and rule.default) or 2 end
        end
        -- Blizzard keeps it off: only an explicit "Show" (choice 2) puts it on the plate.
        if value == INHERIT and Inherits(rule) then value = 2 end
    end
    local before = not on and type(off) == "number" and P.Get(ID, key)
    local twin = Elements.PresenceTwin(ui, def)
    if twin then
        if P.SetMany(ID, { [key] = value, [twin] = value }) == false then return false end
    elseif P.Set(ID, key, value) == false then return false end
    if before then
        remembered = remembered or {}
        remembered[key] = before
        restore[profile] = remembered
    end
    return true
end

-- Brings the element into the sample and selects it where it has a handle.
function Elements.Show(ui, def)
    if P.Combat() then return end
    if def.highlight then return ui:SampleHighlight(def.highlight) end
    if def.status then return P.PreviewNameplateStatus(def.status) end
    if def.context then return ui:Edit(def.context, def.handle or def.textHandle, false, def.sharedText ~= nil) end
end

function Elements.Inspect(ui, def, show)
    if P.Combat() then return end
    if show and Elements.On(ui, def) then
        Layers.SetShown(ui, def.key, true)
        local handle = P.NameplatesElementPanel.Handle(ui, def)
        if handle and ui:CanMoveHandle(handle) then
            ui:Select(handle)
        elseif not Layers.Blocked(ui, def.key) then
            Elements.Show(ui, def)
        end
        ui:Paint()
    end
    if Elements.ForHandle(ui.body._selectedHandle) ~= def then
        ui:Select(nil)
        ui.inspectedKey = def.key
    end
    ui:RefreshSelection()
end

Elements.AURA_KINDS = AURA_KINDS
