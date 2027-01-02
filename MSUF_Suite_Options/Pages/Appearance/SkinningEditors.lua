local _, P = ...
-- Skinning uses the engine's settings and color editors, the catalog's toast controls,
-- the font path editor, Micro Bar presets and the addon windows overlay.
local M, W, T, Tr, HM = P.M, P.W, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Kit, Store = P.SkinPageKit, P.SkinningStore
local Editors = {}
P.SkinningEditors = Editors
local PAGE, TOAST = "suite_skin", "bnetToast"
local GEAR_ICON = "Interface\\Buttons\\UI-OptionsButton"
local SOLID_SCOPES = {
    { "windows", "Blizzard windows" },
    { "options", "Options and Edit Mode" },
    { "mapQuests", "World Map and Quests" },
    { "popups", "Popups and menus" },
    { "addons", "Addon skins" },
}

------------------------------------------------------------------ gates
-- A row with `unavailable() -> reason` stays visible but inert while it
-- answers a reason (Kit's GateRows), its tooltip and outline overview kept.
local function Decorate(ctx, widget, data)
    if not widget then return end
    local unavailable = data.unavailable
    if unavailable then
        if W.SetControlDisabledReason then
            W.SetControlDisabledReason(widget, function()
                local reason = unavailable()
                return reason and Tr(reason)
            end)
        end
        M.TrackRefresh(ctx, function() W.SetControlEnabled(widget, unavailable() == nil) end)
    end
    if data.outlineOverview then
        P.Suite.HostBridge.AttachOutlineOverview(M, widget, function() return data.outlineOverview end)
    end
    if data.tooltip and M.AddTooltip then
        M.AddTooltip(widget, data.label, data.tooltip, { hook = true,
            enabled = function() return not unavailable or unavailable() == nil end })
    end
end

local function Enabled(data)
    return function() return not P.Combat() and (not data.unavailable or data.unavailable() == nil) end
end

------------------------------------------------------------------ text field
-- The custom font path: MSUF's text input and the font status line under it (FIELD_STEP: the title's line of
-- 24 units, the field, then the gap the line had under the lower field).
local FIELD_STEP = 24 + T.controlHeights.input + T.spacing.sm
local function FontPath(env, row, data)
    local skin = Store.Loaded()
    local meta = Store.Placed(data, env.sectionId)
    local input = M.BindTextInputAt(env.ctx, row.frame, data.label, 16, 0, env.controlWidth, data.get, data.set, true, meta)
    input:SetHeight(T.controlHeights.input)
    P.SetTextPlaceholder(input, "Interface\\AddOns\\MyMedia\\Fonts\\MyFont.ttf")
    row.widgets[#row.widgets + 1] = input
    if not skin then return -FIELD_STEP end
    return Kit.FontStatusLine(env.ctx, row.frame, skin, -FIELD_STEP, env.controlWidth)
end

------------------------------------------------------------------ placement
function Editors.ToastAnchor(mod, env, row, spec)
    local values = { { value = 0, text = Tr("Blizzard position") } }
    for i, label in ipairs(P.Suite.AnchorLabels) do values[#values + 1] = { value = i, text = Tr(label) } end
    local data = { kind = "dropdown", label = Tr("Anchor on screen"), values = values,
        get = function() return P.Get(TOAST, "moved") and P.Get(TOAST, "point") or 0 end,
        set = function(value)
            if value == 0 then return P.Set(TOAST, "moved", false) end
            return P.SetMany(TOAST, { point = value, moved = true })
        end }
    for key, value in pairs(P.Meta(mod.page, TOAST, "point", "setting", env.sectionId)) do data[key] = value end
    return mod.rows.PlainRows(env, row, { data }, spec.keys)
end

------------------------------------------------------------------ Style list preview
-- The profile a style makes: the live one with that look installed. Theme.StyleProfile writes the theme, the
-- geometry and the Micro Bar's look, so only those are copies. Nil for no style (Custom).
local function StyleProbe(skin, name)
    local db, copy = skin.DB, P.Suite.CopyValue
    local icons = setmetatable({ microMenu = copy(db.icons.microMenu) }, { __index = db.icons })
    local probe = setmetatable({ theme = copy(db.theme), geometry = copy(db.geometry), icons = icons }, { __index = db })
    return skin.Theme.StyleProfile(probe, name) and probe or nil
end

-- Only copy the branch read by this sample. Nested icon settings are a
-- separate branch so a hover cannot edit a live action or Micro Bar.
local function OptionProbe(skin, key, value)
    if not key or key == "theme.look" then return StyleProbe(skin, value) end
    local branch, field = key:match("^(.+)%.([^%.]+)$")
    local db = skin.DB
    local probe = setmetatable({}, { __index = db })
    local child = branch and branch:match("^icons%.(.+)$")
    if child then
        probe.icons = setmetatable({ [child] = P.Suite.CopyValue(db.icons[child]) }, { __index = db.icons })
        probe.icons[child][field] = value
    elseif branch == "theme" or branch == "geometry" or branch == "windowControls" then
        probe[branch] = P.Suite.CopyValue(db[branch])
        if key == "theme.preset" then
            local look = skin.LookPresets[db.theme.look] or skin.LookPresets[skin.Defaults.theme.look]
            skin.Theme.PaletteProfile(probe, value == "style" and look.palette or value)
        else
            probe[branch][field] = value
        end
    else return nil end
    return probe
end

-- The preview painted in a style without saving it: the engine reads the probe for this one paint, every surface
-- repaints past its cached paint before and after, and an error in the paint still brings the live profile back.
function Editors.PaintStyle(skin, preview, name, key)
    if key == "font.face" then
        preview.sampleFont = name
        P.Suite.Dispatch(preview.Paint)
        preview.sampleFont = nil
        return
    end
    local menuKey = key and key:match("^theme%.(dropdown%w+)$")
    if menuKey and skin.DropdownOptions[menuKey] and preview.menu then
        -- Only this sample uses the override. Keep the palette, artwork, and
        -- other surfaces' paint generations intact while browsing choices.
        if name == nil then return skin.Surface.Refresh(preview.menu) end
        local live, visible = skin.DB, preview.menu:IsVisible()
        local theme = setmetatable({ [menuKey] = name }, { __index = live.theme })
        skin.DB = setmetatable({ theme = theme }, { __index = live })
        if visible then
            P.Suite.Dispatch(skin.Surface.Refresh, preview.menu)
        else
            preview.menuOpen, preview.demo = true, "dropdown"
            P.Suite.Dispatch(preview.Paint)
        end
        skin.DB = live
        return
    end
    local motion = key == "theme.windowAnimations" and skin.ContentMotion
    if motion then motion.StopOwner(preview, preview.shell) end
    if key == "theme.hoverStyle" then
        if name or preview.hoverLocked then preview.hoverSample:LockHighlight()
        else preview.hoverSample:UnlockHighlight() end
    end
    local probe = name ~= nil and OptionProbe(skin, key, name)
    if not probe then return preview.Paint() end
    local live = skin.DB
    skin.DB = probe
    skin.Surface.Invalidate()
    P.Suite.Dispatch(preview.Paint)
    if motion then P.Suite.Dispatch(motion.Play, preview.shell, preview, {}, true) end
    skin.DB = live
    skin.Surface.Invalidate()
end

-- The Style list: the row under the pointer or the keyboard shows its style in the preview, after the host's 40 ms
-- so a sweep over the rows paints once; the list closing (a pick too) shows the saved style again.
function Editors.PreviewStyles(widget, skin, ui)
    local task, pending
    local function Paint()
        task = nil
        local preview = ui.skinPreview
        if preview then Editors.PaintStyle(skin, preview, pending) end
    end
    P.HM.SetDropdownFocus(widget, function(item, leaving)
        if task then task:Cancel() end
        pending = item and item.value
        if item or leaving then task = P.MenuTimer.After(0.04, Paint) else Paint() end
    end)
end

local function CountSolidScopes(skin)
    local scopes = skin and skin.DB and skin.DB.theme and skin.DB.theme.solidSurfaceScopes
    local enabled, total = 0, #SOLID_SCOPES
    for index = 1, total do
        if type(scopes) ~= "table" or scopes[SOLID_SCOPES[index][1]] ~= false then
            enabled = enabled + 1
        end
    end
    return enabled, total
end

local function OpenSolidScopesMenu(button, skin)
    if P.Combat() or not skin then return end
    P.AnchoredContextMenu(button, function(_, menu)
        -- A single toggle or an all/none choice changes the count exactly when it changes the selection.
        local tracked = { path = "theme.solidSurfaces", get = function() return CountSolidScopes(skin) end }
        local function SetScope(label, scope, enabled)
            Kit.Change(skin, label, tracked.path, function()
                return skin.Theme.SetSolidSurfaceScope(scope, enabled)
            end, tracked)
        end
        menu:CreateTitle(Tr("Solid background areas"))
        for _, entry in ipairs(SOLID_SCOPES) do
            local scope, label = entry[1], entry[2]
            menu:CreateCheckbox(Tr(label), function()
                local scopes = skin.DB.theme.solidSurfaceScopes
                return type(scopes) ~= "table" or scopes[scope] ~= false
            end, function()
                if P.Combat() then return end
                local scopes = skin.DB.theme.solidSurfaceScopes
                local nextOn = type(scopes) == "table" and scopes[scope] == false
                SetScope(label, scope, nextOn)
            end)
        end
        menu:CreateDivider()
        menu:CreateButton(Tr("Select all"), function()
            if P.Combat() then return end
            SetScope("Solid backgrounds", "all", true)
        end)
        menu:CreateButton(Tr("Clear all"), function()
            if P.Combat() then return end
            SetScope("Solid backgrounds", "all", false)
        end)
    end, true)
end

local function AttachSolidScopesGear(env, row)
    local skin = Store.Loaded()
    if not (skin and skin.Theme and skin.Theme.SetSolidSurfaceScope) then return end
    local gear = PixelLayoutRegion(CreateFrame("Button", nil, row.frame))
    gear:SetSize(20, 20)
    gear:SetPoint("TOPRIGHT", row.frame, "TOPRIGHT", -26, -2)
    local icon = PixelLayoutRegion(gear:CreateTexture(nil, "ARTWORK"))
    icon:SetSize(14, 14)
    icon:SetPoint("CENTER", gear, "CENTER", 0, 0)
    icon:SetTexture(GEAR_ICON)
    icon:SetDesaturated(true)
    local hover = gear:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(gear)
    hover:SetColorTexture(1, 1, 1, 0.10)
    HM.SkipHistoryCheckpoint(gear)
    HM.ExcludeFromSearch(gear, row.frame)
    local hovered = false
    local function PaintGear()
        local enabled, total = CountSolidScopes(skin)
        local custom = skin.DB and skin.DB.theme and skin.DB.theme.solidSurfaces == true and enabled < total
        local c = hovered and (T.colors.text or T.colors.accent)
            or custom and (T.colors.accent or T.colors.text)
            or (T.colors.muted or T.colors.text)
        icon:SetVertexColor(c[1], c[2], c[3], hovered and 1 or custom and 0.95 or 0.78)
    end
    gear:SetScript("OnEnter", function()
        hovered = true
        PaintGear()
    end)
    gear:SetScript("OnLeave", function()
        hovered = false
        PaintGear()
    end)
    gear:SetScript("OnClick", function(self) OpenSolidScopesMenu(self, skin) end)
    if M.AddTooltip then
        M.AddTooltip(gear, Tr("Solid background areas"), function()
            local enabled, total = CountSolidScopes(skin)
            local base = Tr("Choose which areas use solid backgrounds.")
            if enabled < total then
                return base .. "\n" .. string.format(Tr("%d of %d areas selected."), enabled, total)
            end
            return base
        end, { hook = true })
    end
    PaintGear()
    M.TrackRefresh(env.ctx, PaintGear)
    if row.refreshers then row.refreshers[#row.refreshers + 1] = PaintGear end
    row.solidScopesGear = gear
end

------------------------------------------------------------------ skin rows
-- HostRow of the Skinning editor: a skin key's own row (nil engine or a key
-- this client has no row for: nothing).
function Editors.SkinRow(mod, env, row, spec)
    local data = Store.Row(spec.keys[1])
    if not data or data.kind == "color" then return 0 end
    if data.kind == "textinput" then return FontPath(env, row, data) end
    if spec.number then
        return mod.rows.NumberField(env, row, { label = data.label, get = data.get, set = data.set, min = data.min,
            max = data.max, step = data.step or 1, enabled = Enabled(data) })
    end
    local placed = Store.Placed(data, env.sectionId)
    if placed.kind == "dropdown" and env.ui and P.supportsDropdownPreview then
        placed.previewSample = function(value)
            local preview = env.ui.skinPreview
            if preview and not P.Combat() then Editors.PaintStyle(Store.Loaded(), preview, value, data.id) end
        end
    end
    local y = mod.rows.PlainRows(env, row, { placed }, spec.keys)
    local widget = row.widgets[#row.widgets]
    Decorate(env.ctx, widget, data)
    if widget and env.ui and spec.keys[1] == "skin:theme.look" then
        P.SkinningLooks.dropdown = row.frame
        if not P.supportsDropdownPreview then Editors.PreviewStyles(widget, Store.Loaded(), env.ui) end
    end
    if spec.keys[1] == "skin:theme.solidSurfaces" then AttachSolidScopesGear(env, row) end
    -- A checklist row (a window, a category, an addon) names the window the sample shows.
    if env.part and env.part.row.checklist and widget and widget.HookScript then
        widget:HookScript("OnClick", function()
            local preview = env.ui and env.ui.skinPreview
            if preview then preview.SetSubject(data.subject and Tr(data.subject) or data.label) end
        end)
    end
    local actions = Editors.ActionRows[env.part.key]
    if actions and actions[env.scope] == spec.keys[1] then
        return Editors.Links(mod, env.ui, row.frame, env.part, env.scope, y, env.controlWidth)
    end
    return y
end

-- CatalogRow of the Skinning editor: a Battle.net toast rule (its catalog row).
function Editors.ToastRow(mod, env, row, spec)
    local rule = Store.ToastRule(spec.keys[1])
    if not rule then return 0 end
    local y, entries = P.RuleGrid(env.ctx, row.frame, mod.page, TOAST, { rule }, 0, env.controlWidth, nil,
        env.sectionId, 1)
    for _, entry in ipairs(entries or {}) do
        if entry.widget then row.widgets[#row.widgets + 1] = entry.widget end
    end
    return y
end

------------------------------------------------------------------ resets
-- N10: a page button that resets more than one setting asks first and names what goes back.
local function AskReset(id, question, run)
    return function() P.Confirm("skin-reset-" .. id, question, run, Tr("Reset"), Tr("Cancel")) end
end

------------------------------------------------------------------ Micro Bar presets
-- The four looks, the selected look's note, the Data Texts button preset and
-- the Micro Bar reset; Move is on the preview toolbar.
function Editors.MicroPresets(mod, env, row)
    local skin = Store.Loaded()
    if not skin then return 0 end
    local prepare = function() return true end
    local y = Kit.MicroPresetExtra(env.ctx, skin)(row.frame, 0, env.controlWidth, prepare)
    local question = Tr("Reset the Micro Bar? Its style, size, position and when it shows go back to this client's default.")
    local reset = P.Button(env.ctx, row.frame, "Reset Micro Bar", 16, y, env.controlWidth, AskReset("micro", question, function()
        Kit.Change(skin, "Reset Micro Bar", "micro.reset", skin.MicroMenuSkin.ResetRecommended)
    end), nil, P.Meta(mod.page, "skin", "micro.reset", "action", env.sectionId), { role = "danger" })
    row.widgets[#row.widgets + 1] = reset
    return y - 40
end

------------------------------------------------------------------ overlays
-- Addon windows: the status report and the scan for open addon windows
-- (their discovered list and look choices live in those menus).
function Editors.AddonWindows(ui, holder, _, y, width)
    local text = P.Text(holder.frame, "Addon windows found by the scan get the skin; choose a look per window.", 16, y - 4,
        width, T.colors.muted)
    text:SetWordWrap(true)
    y = y - 12 - math.ceil(text:GetStringHeight() or 14)
    return Kit.AddonActions(ui.ctx, holder.frame, y, width)
end

------------------------------------------------------------------ actions
local function Restore(skin)
    local look = skin.Defaults.theme.look
    local label = Tr("Reset style")
    local question = string.format(Tr("Reset the style to %s? Your color, shape and surface changes are replaced."),
        Tr(skin.LookPresets[look].label))
    return label, AskReset("style", question, function()
        Kit.Change(skin, label, "look.default", function() return P.SkinningLooks.Apply(skin, look, true) end)
    end)
end

Editors.Restore = Restore

-- The old page's buttons, per part and tab: { label, action id, run, always }; the
-- preview's replays (its old footer) on the window and the menus. One reset per tab:
-- Style resets to the look, Blizzard windows to their layout; Window buttons keeps its
-- own (it also resets the grip) and the Micro Bar its client default.
local function Actions(partKey, scope, skin, preview)
    if (partKey == "window" or partKey == "menus") and preview then
        local replay = partKey == "window" and preview.ReplayWindow or preview.ReplayMenu
        return { { "Replay opening", "replay." .. (partKey == "window" and "window" or "menu"), function() replay() end } }
    elseif partKey == "skin" and scope == "style" then
        local label, run = Restore(skin)
        return { { "Save setup as…", "maintenance.saveSetup", function() return P.SaveSetupAs() end, true },
            { "Restore chat colors", "maintenance.restoreChatColors", function() return P.RestoreChatColors() end, true },
            { "Refresh Blizzard skins", "maintenance.refresh", function()
                skin.Adapters.ApplyAll()
                skin.Typography.ApplyConfigured()
                skin.Registry.RefreshAll()
            end },
            { label, "look.default", run, nil, "danger" } }
    elseif partKey == "skin" and scope == "windows" then
        local label = "Reset Blizzard window positions and sizes"
        return { { "Character Panel", "characterPanel.open", function()
            P.EditorRegistry.Module("characterPanel").nav.Reveal("skin:character.view", { kind = "own" })
        end, true }, { label, "windowControls.layout", AskReset("windows",
            Tr("Reset every Blizzard window you moved or resized? They go back to Blizzard's place and size."), function()
            Kit.Change(skin, label, "windowControls.layout", skin.WindowControls.ResetLayout)
        end), nil, "danger" } }
    elseif partKey == "titleButtons" then
        return { { "Reset window buttons", "icons.windowActions.reset", AskReset("buttons",
            Tr("Reset the window buttons? Their styles, glyph sizes and the resize grip go back to the default."), function()
            Kit.Change(skin, "Reset window buttons", "icons.windowActions.reset", function() return Kit.ResetWindowButtons(skin) end)
        end), nil, "danger" } }
    end
end

-- The section of a part's link rows on a tab: its Look group, else its last group there
-- (the group only that tab has: the section id alone does not name a tab, a search hit on
-- the section opens the first setting of the group on the tab that has it).
function Editors.LinkSection(mod, part, scope)
    local groups = mod.registry.GroupsFor(part, scope)
    local group = groups[#groups]
    for _, candidate in ipairs(groups) do
        if candidate.id == "look" then group = candidate end
    end
    return mod.registry.SectionId(part, group and group.id or "look")
end

-- Attach each action group to one permanent row in the open section.
Editors.ActionRows = {
    skin = { style = "skin:theme.reduceMotion", windows = "skin:windowControls.enabled" },
    window = { style = "skin:geometry.windowRadius" },
    titleButtons = { style = "skin:icons.windowActions.opacity" },
    menus = { style = "skin:theme.dropdownStyle" },
}

function Editors.Links(mod, ui, panel, part, scope, y, width)
    local skin = Store.Loaded()
    local actions = skin and Actions(part.key, scope, skin, ui.skinPreview)
    if not actions then return y end
    local section = Editors.LinkSection(mod, part, scope)
    for index, action in ipairs(actions) do
        if action[5] == "danger" and index > 1 then y = y - 6 end
        local meta = P.Meta(PAGE, "skin", action[2], "action", section)
        meta.suiteAlways = action[4]
        P.Button(ui.ctx, panel, action[1], 16, y - 6, math.min(width, 300), action[3],
            function() return not P.Combat() end, meta, action[5] and { role = action[5] } or nil)
        y = y - 32
    end
    return y - 4
end
