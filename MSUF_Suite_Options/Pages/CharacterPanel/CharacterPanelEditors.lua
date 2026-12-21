local _, P = ...
-- The Character Panel tab's own inspector rows (Suite pattern v2) for settings stored as lists, and the list
-- switches of its parts switched by another store:
--   startTab   "Main tab": a choice of the visible own tabs (homeTab)
--   tabSearch  one switch per own tab with a search field (searchTabs)
--   factionLine the screen reputation bar's tracked faction, read only (reputationBar:factionID)
-- Tab visibility is each tab part's own list switch and custom tabs are made and edited in the preview (+, Add
-- content, Tab actions), so hiddenTabs and customTabs have no row of their own (one control per setting).
--   P.CharacterPanelEditors.For(mod) -> { [editor id] = builder(env, row, spec) } (adapter.Editors)
--   P.CharacterPanelEditors.Presence(adapter) adds PresenceKey / Presence / WritePresence for the screen
--     reputation bar (its catalog module) and the skin engine's character details and stats, and Hover (a list
--     row under the pointer marks its element in the preview, CharacterPreviewHandles:Hover).
-- Performance: rows build once per inspector panel; values are read on the page's refresh.
local Editors = {}
P.CharacterPanelEditors = Editors
local S, Tr = P.S, P.Tr
local ID, PLAYER = "characterPanel", "tab"
local function Header() return S.CharacterHeader end

local function Write(patch)
    if P.Combat() or type(patch) ~= "table" or not next(patch) then return false end
    return P.SetMany(ID, patch) ~= false
end

local function StartTab(mod, env, row, spec)
    local function Shown()
        local values = {}
        for _, tab in ipairs(Header().Order(S.Config(ID), PLAYER)) do values[#values + 1] = { value = tab.id, text = Tr(tab.label) } end
        return values
    end
    local data = { kind = "dropdown", id = "homeTab", label = Tr("Main tab"), values = Shown,
        previewModule = ID, previewKey = function() return "homeTab" end,
        get = function() return Header().HomeTab(S.Config(ID), PLAYER) end,
        set = function(id) return Write(Header().SetHomeTab(S.Config(ID), id)) end }
    return mod.rows.PlainRows(env, row, { data }, spec.keys)
end

local function CustomNames()
    local names = {}
    for _, tab in ipairs(Header().Order(S.Config(ID), PLAYER)) do
        if tab.custom then names[#names + 1] = tab.id .. "=" .. tab.label end
    end
    return table.concat(names, ",")
end
-- Reputation has its own search and Currency its own setting (currencySearch); every other own tab opts in.
local function TabSearch(mod, env, row, spec)
    -- Hidden stock tabs keep their row; a custom tab that is made, renamed or deleted builds the rows again.
    local config, tabs, custom = S.Config(ID), {}, CustomNames()
    for _, tab in ipairs(Header().Order(config, PLAYER)) do tabs[#tabs + 1] = tab end
    for _, tab in ipairs(Header().HiddenTabs(config, PLAYER)) do tabs[#tabs + 1] = tab end
    P.M.TrackRefresh(env.ctx, function()
        if not custom or custom == CustomNames() or P.Combat() then return end
        custom = nil
        mod.allSettings.Discard(env.ui)
        mod.inspector.Refresh(env.ui, true)
    end)
    local rows = {}
    for _, tab in ipairs(tabs) do
        local id = tab.id
        if id ~= "reputation" and id ~= "currency" then
            rows[#rows + 1] = { kind = "toggle", id = "searchTabs." .. id, label = Tr(tab.label),
                get = function() return Header().TabSearchEnabled(S.Config(ID), id) end,
                set = function(on)
                    if P.Combat() then return false end
                    if id == "currency" then return P.Set(ID, "currencySearch", on == true) end
                    return P.Set(ID, "searchTabs", Header().SearchTabs(S.Config(ID), id, on == true))
                end }
        end
    end
    return mod.rows.PlainRows(env, row, rows, spec.keys)
end

local function FactionName(id)
    if not id or id <= 0 then return nil end
    local data = C_Reputation.GetFactionDataByID(id)
    if type(data) == "table" and data.name then return data.name end
    local info = _G.GetFactionInfoByID
    return info and info(id) or nil
end

local function FactionLine(_, env, row)
    local label = P.Text(row.frame, "", 16, -4, env.controlWidth)
    row.label = label
    P.M.TrackRefresh(env.ctx, function()
        local name = FactionName(tonumber(P.Get("reputationBar", "factionID")))
        P.SetTranslatedText(label, Tr("Reputation") .. ": " .. (name or Tr("None")))
    end)
    local name = FactionName(tonumber(P.Get("reputationBar", "factionID")))
    P.SetTranslatedText(label, Tr("Reputation") .. ": " .. (name or Tr("None")))
    return -24
end

local BUILDERS = { startTab = StartTab, tabSearch = TabSearch, factionLine = FactionLine }

function Editors.For(mod)
    local list = {}
    for id, build in pairs(BUILDERS) do list[id] = function(env, row, spec) return build(mod, env, row, spec) end end
    return list
end

------------------------------------------------------------------ list switches of other stores
local FOREIGN = { reputationBar = "reputationBar:enabled", characterDetails = "skin:characterDetails.enabled",
    characterStats = "skin:characterStats.enabled" }
local skinRows = {}

-- key, rule (nil for the skin store), get, set of a part switched by another store; nil when unavailable.
local function Foreign(part)
    local key = part and FOREIGN[part.key]
    if not key then return nil end
    local store, name = key:match("^(%a+):(.+)$")
    if store == "skin" then
        local kit = P.SkinPageKit
        local data = skinRows[name] or kit and kit.CharacterRow and kit.CharacterRow(name)
        skinRows[name] = data
        if not data or data.unavailable and data.unavailable() then return nil end
        return key, nil, data.get, data.set
    end
    local rule = P.catalog[store] and P.catalog[store].rules[name]
    if not rule then return nil end
    return key, rule, function() return P.Get(store, name) == true end, function(on) return P.Set(store, name, on) end
end

function Editors.Presence(adapter)
    local function TabMember(part)
        if part.key == "attributes" or part.key == "gear" then return part.key end
        return type(part.presenceKey) == "table" and part.presenceKey.member or nil
    end
    local function Kind(scope) return scope == "inspect" and "inspectTab" or PLAYER end
    adapter.PresenceKey = function(part)
        if type(part.presenceKey) == "table" and TabMember(part) then return "tabVisible." .. part.key end
        local key, rule = Foreign(part)
        return key, rule
    end
    adapter.Presence = function(part, scope)
        local member = TabMember(part)
        if member then return Header().TabVisible(S.Config(ID), Kind(scope), member) end
        local key, _, get = Foreign(part)
        if key then return get() == true end
    end
    adapter.WritePresence = function(part, scope, on)
        local member = TabMember(part)
        if member then return Write(Header().SetTabVisible(S.Config(ID), Kind(scope), member, on == true)) end
        local key, _, _, set = Foreign(part)
        if not key then return nil end
        if P.Combat() then return false end
        set(on == true)
        return true
    end
    -- A list row under the pointer marks its part's element in the shown HUD page's preview (the tab's own
    -- answer: set here, after the HUD adapter's shared Hover).
    adapter.Hover = function(_, partKey, entering)
        local menu = P.HUDMenu.ui
        local handles = menu and P.CharacterPreviewHandles.Of(menu.characterPreview)
        if handles then handles:Hover(partKey, entering) end
    end
end

-- The packed visibility setting's label is available to search before the editor opens.
local mod = P.EditorRegistry.Modules()[ID]
mod.adapter.HostLabels = setmetatable(mod.adapter.HostLabels or {}, {
    __index = function(labels, key)
        local member = key:match("^tabVisible%.(.+)$")
        local part = member and mod.registry.Part(member)
        if part and type(part.presenceKey) == "table" then
            labels[key] = part.label
            return part.label
        end
    end,
})
