local _, P = ...
-- The parts list left of the preview: the generic element list
-- (Menu/ElementList.lua) with the nameplate model and its parts options
-- (plan D5). "Whole nameplate" is pinned first; every part with a switch in
-- the registry shows it (a real profile write, the same one as the
-- inspector's switch: NameplatesSettingRows.Presence/SetPresence, both keys
-- of a two-key part and Blizzard's CVars for the skin switches);
-- parts that are off stay in place, dimmed (Inactive: on, but another
-- setting keeps them off); "All | On" filters; groups fold like MSUF's
-- sidebar (remembered per page); the castbar's details indent under it.
-- Pattern v2: no preview squares (noEye): the switch is the one truth of what
-- the preview shows. A row click selects the part (NameplatesNav); the keys
-- (Up/Down, Space, Enter: on to the inspector) follow the list.
-- The list is always docked (NameplatesPreviewLayout.lua places it).
local M, Tr = P.M, P.Tr
local Elements, Layers, List = P.NameplatesElements, P.NameplatesEditorLayers, P.ElementList
local Registry = P.NameplatesRegistry
local ID = "nameplates"
local Panel = {}
P.NameplatesElementPanel = Panel
local TEXTS = {
    title = "Parts",
    rowHelp = "Right-click opens the related setting.",
    presenceTitle = "On the plate",
    presenceHelp = "Turns the part on or off on your nameplates. Its settings are kept.",
    summary = "%d on the plate",
    global = "Whole nameplate",
    globalPresenceHelp = "Off hides this plate type. Choose the Blizzard look to keep its plates visible.",
    globalHelp = "Settings for the whole nameplate: look, size, font and when plates show.",
    filterAll = { "All parts", "Lists every part, including the ones that are off." },
    filterOn = { "Parts that are on", "Lists only the parts that show on your nameplates." },
}

-- The registry's part of a row (nil: the row has none of its own, as the
-- retired Role fill row, and keeps the element model's switch).
local function OwnPart(def)
    local part = def and Registry.Part(def.key)
    return part and part.key == def.key and part or nil
end

local function Kind(ui) return P.NameplatesInspector.Kind(ui) end
local KIND_BITS = { enemy = 1, neutral = 2, friendly = 4, friendlyNpc = 8 }

-- A row shows where its element does and the registry lists its part on this
-- plate kind (the dropped Mythic+, guild, title and threat texts leave the
-- kinds they never appear on).
local function Applies(ui, def)
    if def.key == "castShield" or not Elements.Applies(ui, def) then return false end
    local part, bit = OwnPart(def), KIND_BITS[Kind(ui)]
    return not (part and bit) or not part.checklistParent and part.applies % (bit + bit) >= bit
end

-- The row's switch setting (the first of two), whether it is on, its rule.
local function Presence(ui, def)
    local part = OwnPart(def)
    if not part then return Elements.Presence(ui, def) end
    local keys, on = P.NameplatesSettingRows.Presence(part, Kind(ui))
    local key = keys[1]
    if not key then return nil end
    return key, on == true, P.catalog[ID].rules[key]
end

-- The Castbar home owns visibility. Without homes, the three-way inspector choice stays available.
local function SwitchPresence(ui, def)
    local key, on, rule = Presence(ui, def)
    if ui.mod.spec.homes and (def.key == "cast" or def.key == "aggroBorder" or def.key == "border") then
        return key, on, rule
    end
    local record = key and Registry.Setting(key)
    if rule and rule.choices and #rule.choices > 2 or record and record.editor == "aggroMode" then return nil end
    return key, on, rule
end

-- A multi-state part reports the choice that actually owns it in this scope.
local function PresenceLabel(ui, def)
    local key, on, rule = Presence(ui, def)
    if not key then return nil end
    local record = Registry.Setting(key)
    if record and record.editor == "aggroMode" then
        local override = key:gsub("Aggro$", "AggroOverride")
        if not P.Get(ID, override) then return Tr("Shared") end
    elseif rule and rule.choices then
        local choice = rule.choices[P.Get(ID, key)]
        if choice == "Keep Blizzard setting" or choice == "Keep Blizzard settings" then return Tr("Blizzard") end
        if choice then return Tr(choice) end
    end
    return on and Tr("On") or Tr("Off")
end

-- Why the switch cannot change now, or nil. key, on, rule: Presence's values when the parts list just read them (a
-- nil key reads them here).
local function Locked(ui, def, key, _, rule)
    local part = OwnPart(def)
    if not part then return Elements.Locked(ui, def) end
    if key == nil then key, _, rule = Presence(ui, def) end
    if not key then return nil end
    if P.Combat() then return true end
    local enabled, reason = P.RuleEnabled(ID, rule, nil, true)
    if enabled then return nil end
    return reason or true
end

-- On the plate: its switch is on and no other setting (or Blizzard) hides it. key, on: as Locked's.
local function On(ui, def, key, on)
    if key == nil then key, on = Presence(ui, def) end
    if key and not on then return false, key end
    local blocker = Elements.Blocker(ui, def)
    if blocker then return false, type(blocker) == "string" and blocker or nil end
    return true
end

local function Write(ui, def, on)
    local part = OwnPart(def)
    if not part then return Elements.SetPresence(ui, def, on) end
    local key, current = Presence(ui, def)
    if not key or current == on or Locked(ui, def) then return false end
    return P.NameplatesSettingRows.SetPresence(part, Kind(ui), on) ~= false
end

-- Update the switch, the sample, and the number of enabled parts together.
function Panel.SetPresence(ui, def, on)
    if not Write(ui, def, on) then return false end
    if not def.global and M.ShowStatusFeedback then
        local layer = Layers.Def(def.key)
        local label = Tr(layer and layer.label or def.key)
        local text = on and Tr("%s added to the plate"):format(label) or Tr("%s removed from the plate"):format(label)
        M.ShowStatusFeedback(text, "ok", 2.5)
    end
    ui:Paint()
    return true
end

Panel.Fold = List.Fold

function Panel.Scroll(ui, offset)
    List.Scroll(ui.elementPanel, offset)
end

-- A layer's settings, or the setting that keeps it off: the row's
-- right-click. The jumps land in the part's All settings
-- (P.OpenNameplateSetting and its siblings go through NameplatesNav).
local function OpenLayer(ui, key, setting)
    if key == "guides" then return end
    local def = Layers.Def(key)
    if key == "castShield" and ui:CanPickElement() then return Layers.Focus(ui, def.section, key) end
    if not setting and def then setting = Elements.Blocker(ui, def) end
    if type(setting) == "string" and Layers.OpenSetting(setting) then return end
    return Layers.Focus(ui, def and def.section, key)
end

-- The preview handle a part shows as (nil for parts drawn without one).
function Panel.Handle(ui, def)
    local entry = def and (def.handle or def.status)
    if not entry then return nil end
    -- A plate kind's own extra text lines carry the kind, not the side.
    local entries = ui.kit.entries
    local record = entries[(ui.scope or ui.sampleKind) .. "." .. entry] or entries[ui.sampleKind .. "." .. entry]
    return record and record.region
end

-- A row under the pointer outlines its part on the preview.
local function Hover(ui, def, entering)
    local handle = Panel.Handle(ui, def)
    if not handle or not handle:IsVisible() then return end
    P.NameplatesEditorGhosts.Hover(ui, handle, entering)
end

-- A row click and the list's keys select through NameplatesNav: the part's
-- remembered tab, an overlay of another part closes. Before the page
-- attached its navigation (a bare editor), the element model selects.
local function Inspect(ui, def, show)
    local nav = P.NameplatesNav
    if nav and nav.ui == ui and OwnPart(def) then return nav.SelectPart(def.key, { show = show, view = show }) end
    return Elements.Inspect(ui, def, show)
end

local function SelectGlobal(ui)
    local nav = P.NameplatesNav
    if nav and nav.ui == ui then return nav.SelectPart("plate", { view = true }) end
    return Elements.SelectGlobal(ui)
end

-- Enter in the list moves on to the inspector's first value box.
local function Enter(ui) P.NameplatesInspector.Focus(ui) end

-- Which rows carry a switch or a lock: what the registry says of the part.
local function Control(def)
    local part = OwnPart(def)
    if not part then return def.locked and "lock" or def.presence and "switch" or nil end
    if part.locked then return "lock" end
    for _, group in ipairs(part.groups) do
        for _, record in ipairs(group.records) do
            if record.presence then return "switch" end
        end
    end
end

-- The Power Text position menu opens from the preview's element picker: its button sits under Bars while the
-- resource bar is selected.
local GROUP_BUTTONS = {
    health = { label = "Power Text",
        open = function(ui, button) ui:OpenElementPositions(button, "power") end,
        available = function(ui)
            local def = Elements.Current(ui)
            return def ~= nil and def.key == "enemyPower" and ui:CanPickElement()
        end },
}

local Model = {
    GROUPS = Elements.GROUPS, LIST = Elements.LIST, GLOBAL = Elements.GLOBAL,
    OPTIONS = { switches = true, global = true, dimOff = true, filter = true, indent = true, keyboard = true,
        fold = true, noEye = true },
    FOLD_STATE = "MSUF_Suite_NameplatesParts",
    GROUP_BUTTONS = GROUP_BUTTONS,
    Applies = Applies, Presence = SwitchPresence, On = On, Blocker = Elements.Blocker, RightClickDiffers = Layers.RightClickDiffers,
    Locked = Locked, Current = Elements.Current, Inspect = Inspect, Control = Control, PresenceLabel = PresenceLabel,
    SetPresence = Panel.SetPresence, ReasonText = Elements.ReasonText, SelectGlobal = SelectGlobal,
    Hover = Hover, Enter = Enter,
    Label = function(def) return Elements.Label(def) end,
    Layer = Layers.Def, OpenLayer = OpenLayer, Register = Layers.Register,
}
Panel.Model = Model
local byKey = {}
for _, def in ipairs(Elements.LIST) do byKey[def.key] = def end
P.PreviewGroup.List(Model, function(ui, partKey)
    local def = byKey[partKey]
    local entry = def and (def.handle or def.status)
    local handle = entry and ui.kit and ui.kit.entries[ui.sampleKind .. "." .. entry]
    return ui.kit, handle and handle.region or nil
end)

function Panel.Build(ui)
    -- The search field under the heading: the registry's search (NameplatesSearch.lua loads after this file).
    Model.SEARCH = P.EditorShell.Module(ID).search.List()
    local state = P.Suite.HostBridge.GetPersistentMenuState(M, Model.FOLD_STATE)
    local firstVisit = state.closed == nil
    local homes = P.EditorHomes.Of(P.EditorShell.Module(ID))
    local panel = List.Build(ui.body, ui, homes and homes.ListModel(Model) or Model, TEXTS)
    function ui:LayoutElements()
        if not self.elementPanel:IsShown() then return end
        if firstVisit and not homes then
            firstVisit = false
            local present, active = {}, {}
            for _, def in ipairs(Elements.LIST) do
                if Applies(self, def) then
                    present[def.group] = true
                    if not active[def.group] and On(self, def) then active[def.group] = true end
                end
            end
            for group in pairs(present) do
                if not active[group] then panel.foldClosed[group] = true end
            end
        end
        if homes then
            local friendly = Kind(self) == "friendly"
            for _, row in ipairs(panel.rows) do
                if row.def.key == "name" and (row.sub or row.detail) then
                    local sub = friendly and "Color, font, realm" or row.def.home.sub
                    if row.def.sub ~= sub then
                        row.def.sub, row.subText, row._placeW = sub, Tr(sub), nil
                        if row.detail then row.detail = row.subText end
                    end
                end
            end
        end
        List.Layout(self.elementPanel)
    end
    return panel
end
