local _, P = ...
-- The Skinning editor's rows (pattern v2) for settings without a catalog rule:
-- a skin key's row is its page row declaration (SkinningStore), built with
-- MSUF's own settings grid (its search identity msufsuite.skin.<path> stays);
-- a Battle.net toast key is the bnetToast catalog rule (its gates apply).
-- Number settings (line thickness) are number fields, never sliders; sizes
-- with a preview frame are grips there; screen offsets use exact fields below the preview. Also the Micro Bar's preset editor, the custom
-- font path, the addon windows overlay, the Basics rows and the old page
-- actions as link rows under the Basics (per tab: Style, Blizzard windows, Addon skins).
local M, W, T, Tr = P.M, P.W, P.T, P.Tr
local Kit, Store = P.SkinPageKit, P.SkinningStore
local Editors = {}
P.SkinningEditors = Editors
local PAGE, TOAST = "suite_skin", "bnetToast"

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

------------------------------------------------------------------ skin rows
-- HostRow of the Skinning editor: a skin key's own row (nil engine or a key
-- this client has no row for: nothing).
function Editors.SkinRow(mod, env, row, spec)
    local data = Store.Row(spec.keys[1])
    -- A color has no row (owner rule 1): the inspector's ::: is its entry.
    if not data or data.kind == "color" then return 0 end
    if data.kind == "textinput" then return FontPath(env, row, data) end
    if spec.number then
        return mod.rows.NumberField(env, row, { label = data.label, get = data.get, set = data.set, min = data.min,
            max = data.max, step = data.step or 1, enabled = Enabled(data) })
    end
    local y = mod.rows.PlainRows(env, row, { Store.Placed(data, env.sectionId) }, spec.keys)
    local widget = row.widgets[#row.widgets]
    Decorate(env.ctx, widget, data)
    -- A checklist row (a window, a category, an addon) names the window the sample shows.
    if env.part and env.part.row.checklist and widget and widget.HookScript then
        widget:HookScript("OnClick", function()
            local preview = env.ui and env.ui.skinPreview
            if preview then preview.SetSubject(data.subject and Tr(data.subject) or data.label) end
        end)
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
    end), nil, P.Meta(mod.page, "skin", "micro.reset", "action", env.sectionId))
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

------------------------------------------------------------------ basics
-- A basics row of a setting without a catalog rule (EditorInspector's
-- adapter.BasicsRow): skin rows and toast rules; number fields and text
-- inputs stay in All settings (the Basics grid has no number field).
function Editors.BasicsRow(mod, key, record)
    if record.number or record.editor or record.control then return nil end
    local part, group = mod.registry.PartOf(key)
    local section = part and group and mod.registry.SectionId(part, group)
    local rule, name = Store.ToastRule(key)
    if rule then return name and P.RuleRow(mod.page, TOAST, rule, nil, section) or nil end
    local data = Store.Row(key)
    if not data or data.kind == "textinput" or data.kind == "color" then return nil end
    return Store.Placed(data, section)
end

------------------------------------------------------------------ actions
local function Restore(skin)
    local look = skin.Defaults.theme.look
    local label = Tr("Reset style")
    local question = string.format(Tr("Reset the style to %s? Your color, shape and surface changes are replaced."),
        Tr(skin.LookPresets[look].label))
    return label, AskReset("style", question, function()
        Kit.Change(skin, label, "look.default", function() return skin.Theme.ApplyLook(look) end)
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
        return { { label, "look.default", run },
            { "Save setup as…", "maintenance.saveSetup", function() return P.SaveSetupAs() end, true },
            { "Restore chat colors", "maintenance.restoreChatColors", function() return P.RestoreChatColors() end, true },
            { "Refresh Blizzard skins", "maintenance.refresh", function()
                skin.Adapters.ApplyAll()
                skin.Typography.ApplyConfigured()
                skin.Registry.RefreshAll()
            end } }
    elseif partKey == "skin" and scope == "windows" then
        local label = "Reset Blizzard window positions and sizes"
        return { { "Character Panel", "characterPanel.open", function()
            P.EditorRegistry.Module("characterPanel").nav.Reveal("skin:character.view", { kind = "own" })
        end, true }, { label, "windowControls.layout", AskReset("windows",
            Tr("Reset every Blizzard window you moved or resized? They go back to Blizzard's place and size."), function()
            Kit.Change(skin, label, "windowControls.layout", skin.WindowControls.ResetLayout)
        end) } }
    elseif partKey == "titleButtons" then
        return { { "Reset window buttons", "icons.windowActions.reset", AskReset("buttons",
            Tr("Reset the window buttons? Their styles, glyph sizes and the resize grip go back to the default."), function()
            Kit.Change(skin, "Reset window buttons", "icons.windowActions.reset", function() return Kit.ResetWindowButtons(skin) end)
        end) } }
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

-- Link rows under a part's Basics (adapter.BasicsLinks); the buttons keep
-- their old action identities, so search hits and favourites still land.
function Editors.BasicsLinks(mod, ui, panel, part, scope, y, width)
    local skin = Store.Loaded()
    local actions = skin and Actions(part.key, scope, skin, ui.skinPreview)
    if not actions then return y end
    local section = Editors.LinkSection(mod, part, scope)
    for _, action in ipairs(actions) do
        local meta = P.Meta(PAGE, "skin", action[2], "action", section)
        meta.suiteAlways = action[4]
        P.Button(ui.ctx, panel, action[1], 16, y - 6, math.min(width, 300), action[3],
            function() return not P.Combat() end, meta)
        y = y - 32
    end
    return y - 4
end
