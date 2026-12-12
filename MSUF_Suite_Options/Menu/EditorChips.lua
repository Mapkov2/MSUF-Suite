local _, P = ...
-- The shortcut chips in an editor inspector's header (pattern v2 item 4: the
-- old page's Colors, Frame Outline and Layer shortcuts), as MSUF draws them on
-- every card: the color shortcut (three dots, :::) with MSUF's outline gear left
-- of it, then the Layer chip. Shown only when the selected part has something
-- for them; what a part offers is worked out once per part and scope and kept.
-- Colors have no rows of their own in the editor: the ::: is their one entry.
--   Colors   one picker with the part's color settings (P.OpenRuleColors);
--            adapter.Colors(part, scope) -> rules, isRelevant, extraTargets
--            replaces the default (Chips.DefaultColors: every color rule of
--            the part on the scope, and its host colors, registry flag color,
--            whose targets adapter.HostColor(key, record) gives). Its tooltip
--            adds adapter.ColorsNote(part, scope): why the colors are not used.
--   Outline  MSUF's Frame Outline overview focused on adapter.Outline(part,
--            scope) -> setting key (P.OutlineFocus maps it), else the first
--            setting of the part that has an outline focus; hosts without
--            the overview show no gear.
--   Layer    the part's layer settings: adapter.Layer(part, scope) -> keys
--            (default: its preview-edited layer keys). The two stacked
--            squares, everywhere the Suite links to a layer: MSUF's own
--            layer button (HM.LayerShortcut) on a host that has it. The click
--            selects the part's element in the preview, then MSUF's layer
--            overview opens with that element selected (adapter.LayerOptions(ui)
--            -> Menu/PreviewLayerMenu.lua opts). An older host gets the Suite's
--            chip and its own layer menu (adapter.OpenLayer(ui, anchor)); a
--            key without a preview element opens that setting (EditorNav.Reveal).
--   Actions  the module's own actions of the part, left of the shared chips:
--            adapter.Actions(part, scope) -> { { id, label | icon, tooltip =
--            { title, text }, click(button), enabled() | bool, meta = "<action
--            id>" (its search identity on the part's section) }, ... }. Asked
--            on every paint and after every write (an action comes and goes
--            with the data); one pooled chip per action id.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Chips = {}
P.EditorChips = Chips
local SIZE, GAP, TOP = T.controlHeights.buttonMini, T.spacing.xs, -36 -- every chip is one mini button high
Chips.SIZE, Chips.TOP = SIZE, TOP -- the inspector's "Applies to" pill stands on the chips' line
local GEAR = "Interface\\Buttons\\UI-OptionsButton"
-- MSUF's color shortcut dots (Menu2 ContextColors COLOR_SHORTCUT_DOTS).
local PALETTE = { { 1.000, 0.384, 0.373 }, { 0.380, 0.839, 0.514 }, { 0.353, 0.655, 1.000 } }
local TIPS = {
    colors = { "Colors", "Open the colors used in this area." },
    layer = { "Layer", "Front-to-back order; change it on the element selected in the preview." },
}
-- MSUF's own layer button text (its layer sliders carry the same).
local OVERVIEW_TIP = "Shows every configurable MSUF layer on the unified 0-30 scale."

local function Square(button, layer, x, y, size, color, alpha)
    local texture = PixelLayoutRegion(button:CreateTexture(nil, layer))
    texture:SetSize(size, size)
    texture:SetPoint("CENTER", button, "CENTER", x, y)
    texture:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return texture
end

local function Chip(inspector, id, text)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, inspector))
    button:SetSize(SIZE, SIZE)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(button)
    hover:SetColorTexture(1, 1, 1, 0.10)
    HM.SkipHistoryCheckpoint(button)
    HM.ExcludeFromSearch(button, inspector)
    local tip = TIPS[id]
    if tip then M.AddTooltip(button, tip[1], text or tip[2], { hook = true }) end
    button:Hide()
    return button
end

-- The ::: tooltip, and why the part's colors are not used now (adapter.ColorsNote).
local function ColorsTip(mod, inspector)
    local text, hook = Tr(TIPS.colors[2]), mod.adapter.ColorsNote
    local note = hook and inspector.part and hook(inspector.part, inspector.kind)
    return note and text .. "\n\n" .. Tr(note) or text
end

-- MSUF's color shortcut (:::): the colors of the part in one picker. Same
-- button, dots, size and quiet alpha as Menu2's card shortcut.
local function ColorsChip(mod, inspector)
    local shared = P.W._Shared
    local add = shared and shared.AddThreeDotShortcutTextures
    local tip = function() return ColorsTip(mod, inspector) end
    local button = add and T.Button(inspector, "", 34, SIZE, { noSearch = true, history = false }) or Chip(inspector, "colors", tip)
    if add then
        HM.SkipHistoryCheckpoint(button)
        HM.ExcludeFromSearch(button, inspector)
        add(button, PALETTE)
        button:SetAlpha(0.58)
        button:HookScript("OnEnter", function(self) self:SetAlpha(0.96) end)
        button:HookScript("OnLeave", function(self) self:SetAlpha(0.58) end)
        M.AddTooltip(button, TIPS.colors[1], tip, { hook = true })
        button:Hide()
    else
        for index, color in ipairs(PALETTE) do Square(button, "ARTWORK", (index - 2) * 5, 0, 4, color) end
    end
    return button
end

-- Two stacked squares: front-to-back order. The layer symbol of an older host (MSUF's own button draws it
-- on a host that has the layer overview).
local function LayerSquares(button)
    local muted, accent = T.colors.muted or T.colors.text, T.colors.accent or T.colors.text
    Square(button, "BORDER", -2, 2, 9, muted, 0.9)
    Square(button, "ARTWORK", 2, -2, 9, accent, 1)
end

-- The layer options of the part's element on the page (adapter.LayerOptions); nil while it has none.
local function LayerOptions(mod, ui)
    local hook = mod.adapter.LayerOptions
    return hook and hook(ui) or nil
end

-- The layer button of a preview toolbar or tool row. On a host with MSUF's layer overview it is MSUF's own
-- button: a click opens the overview with the element layerOptions() names selected. An older host gets the
-- chip's look and the Suite's own menu. tip: the tooltip text (a function of the button) or nil. Without
-- layerOptions the button is the chip alone: the caller sets what a click does.
function Chips.LayerIcon(parent, tip, layerOptions)
    local focus = HM.LayerShortcut and layerOptions and P.PreviewLayerMenu.Focus(layerOptions)
    if focus then
        local reason = function(self) return self.toolbarReason or OVERVIEW_TIP end
        return HM.LayerShortcut(parent, focus, { width = SIZE + 2, height = SIZE, tooltip = tip or reason })
    end
    local button = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    button:SetSize(SIZE + 2, SIZE)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(button)
    hover:SetColorTexture(1, 1, 1, 0.10)
    LayerSquares(button)
    HM.SkipHistoryCheckpoint(button)
    M.AddTooltip(button, TIPS.layer[1], tip or "Front-to-back order of the selected element.", { hook = true })
    if layerOptions then
        button:SetScript("OnClick", function(self)
            local opts = layerOptions()
            if opts and not P.Combat() then P.PreviewLayerMenu.Open(self, opts) end
        end)
    end
    return button
end

-- MSUF's own outline gear on a slot (the host's overview opens from it).
local function OutlineChip(inspector)
    local attach = M.AttachOutlineOverview
    if type(attach) ~= "function" then return nil end
    local slot = PixelLayoutRegion(CreateFrame("Frame", nil, inspector))
    slot:SetSize(SIZE, SIZE)
    local gear = attach(slot, function() return inspector.chipOutline end, { anchor = slot, offsetX = 0 })
    if not gear then return nil end
    gear:ClearAllPoints()
    gear:SetAllPoints(slot)
    slot.gear = gear
    slot:Hide()
    return slot
end

------------------------------------------------------------------ what a part offers
-- The picker's targets of host colors (registry flag color), one per control,
-- from adapter.HostColor(key, record) when the picker opens.
local function HostTargets(mod, keys)
    return function()
        local targets, hook = {}, mod.adapter.HostColor
        for _, key in ipairs(hook and keys or {}) do
            local target = hook(key, mod.registry.Setting(key))
            if target then targets[#targets + 1] = target end
        end
        return targets
    end
end

-- The part's colors: its catalog color rules and its host colors (an extra
-- targets function). nil when it has none.
function Chips.DefaultColors(mod, part, scope)
    local rules, hosts, seen, registry = {}, {}, {}, mod.registry
    for _, group in ipairs(registry.GroupsFor(part, scope)) do
        for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
            local record, rule = registry.Setting(key), mod.rows.Rule(key)
            local id = record.color and not registry.Dropped(key) and (record.control or key)
            if rule and rule.color and not rule.hidden and not registry.Dropped(key) then
                rules[#rules + 1] = rule
            elseif id and not seen[id] then
                seen[id], hosts[#hosts + 1] = true, key
            end
        end
    end
    if #rules == 0 and #hosts == 0 then return nil end
    return rules, nil, #hosts > 0 and HostTargets(mod, hosts) or nil
end

local function ColorRules(mod, part, scope)
    local hook = mod.adapter.Colors
    if hook then return hook(part, scope) end
    return Chips.DefaultColors(mod, part, scope)
end

local function LayerKeys(mod, part, scope)
    local hook = mod.adapter.Layer
    if hook then return hook(part, scope) end
    local keys, registry = {}, mod.registry
    for _, group in ipairs(registry.GroupsFor(part, scope)) do
        for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
            if registry.GeometryKind(registry.Setting(key), key) == "layer" and mod.rows.Rule(key) then keys[#keys + 1] = key end
        end
    end
    return #keys > 0 and keys or nil
end

-- The outline focus of a part: the adapter's key, else its first setting
-- with one (a border color or thickness), as MSUF's card shortcut finds it.
local function OutlineOf(mod, part, scope)
    local hook = mod.adapter.Outline
    if hook then
        local key = hook(part, scope)
        return key and P.OutlineFocus(mod.id, key) or nil
    end
    local registry = mod.registry
    for _, group in ipairs(registry.GroupsFor(part, scope)) do
        for _, key in ipairs(registry.SettingsFor(part, group, scope)) do
            local focus = not registry.Dropped(key) and P.OutlineFocus(mod.id, key)
            if focus then return focus end
        end
    end
end

local function Offer(mod, inspector, part, scope)
    local cacheKey = part.key .. ":" .. tostring(scope)
    local offer = inspector.chipOffers[cacheKey]
    if offer then return offer end
    -- The outline overview exists only on hosts that build the gear.
    offer = { colors = ColorRules(mod, part, scope) ~= nil, layer = LayerKeys(mod, part, scope),
        outline = inspector.chips.outline and OutlineOf(mod, part, scope) or nil }
    inspector.chipOffers[cacheKey] = offer
    return offer
end

------------------------------------------------------------------ actions
local function OpenColors(mod, inspector)
    if P.Combat() or not inspector.part then return end
    local rules, relevant, extra, activate = ColorRules(mod, inspector.part, inspector.kind)
    if rules then P.OpenRuleColors(inspector.chips.colors, "Colors", mod.id, rules, relevant, extra, activate) end
end

-- The Suite's own layer menu (an older host) for the part's element, whether or not the preview edits the
-- key itself.
local function OpenLayer(mod, ui, inspector)
    local part = inspector.part
    local keys = part and LayerKeys(mod, part, inspector.kind)
    local key = keys and keys[1]
    if not key or P.Combat() then return end
    local open = mod.adapter.OpenLayer
    if open then
        mod.nav.SelectInPreview(part, key)
        return open(ui, inspector.chips.layer)
    end
    if mod.registry.PreviewEdited(mod.registry.Setting(key)) then return mod.nav.SelectInPreview(part, key) end
    return mod.nav.Reveal(key, { kind = inspector.kind })
end

-- The inspector's Layer chip: MSUF's own layer button on a host that has it (a click first selects the part's
-- element in the preview, then the overview follows that selection), else the Suite's chip and menu.
local function LayerChip(mod, ui, inspector)
    local focus = HM.LayerShortcut and P.PreviewLayerMenu.Focus(function() return LayerOptions(mod, ui) end)
    if not focus then
        local button = Chip(inspector, "layer")
        LayerSquares(button)
        button:SetScript("OnClick", function() OpenLayer(mod, ui, inspector) end)
        return button
    end
    local button = HM.LayerShortcut(inspector, focus, { width = SIZE + 2, height = SIZE, tooltip = OVERVIEW_TIP })
    button:HookScript("PreClick", function()
        local part = inspector.part
        local keys = part and LayerKeys(mod, part, inspector.kind)
        if keys and not P.Combat() then mod.nav.SelectInPreview(part, keys[1]) end
    end)
    button:Hide()
    return button
end

------------------------------------------------------------------ action chips
local function Enabled(action)
    local enabled = action.enabled
    if type(enabled) == "function" then return enabled() == true end
    return enabled ~= false
end

-- One chip per action id: an icon, or a short text on the chip's fill.
local function ActionChip(inspector, action)
    local button = PixelLayoutRegion(CreateFrame("Button", nil, inspector))
    button:SetSize(SIZE, SIZE)
    if action.icon then
        button.icon = button:CreateTexture(nil, "ARTWORK")
        button.icon:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.icon:SetSize(SIZE - 4, SIZE - 4)
    else
        local fill, accent = button:CreateTexture(nil, "BACKGROUND"), T.colors.accent or T.colors.text
        fill:SetAllPoints(button)
        fill:SetColorTexture(accent[1], accent[2], accent[3], 0.16)
        button.text = T.Font(button, "GameFontHighlightSmall", "", T.colors.text)
        button.text:SetPoint("CENTER", button, "CENTER", 0, 0)
    end
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints(button)
    hover:SetColorTexture(1, 1, 1, 0.10)
    HM.SkipHistoryCheckpoint(button)
    if not action.meta then HM.ExcludeFromSearch(button, inspector) end
    M.AddTooltip(button, function() local tip = button.action.tooltip return Tr(tip and tip[1] or button.action.label or "") end,
        function() local tip = button.action.tooltip return tip and tip[2] and Tr(tip[2]) or "" end, { hook = true })
    button:SetScript("OnClick", function(self)
        if P.Combat() or not Enabled(self.action) then return end
        self.action.click(self)
    end)
    button:Hide()
    return button
end

local function BindAction(mod, inspector, chip, action, part)
    chip.action = action
    if chip.icon then
        chip.icon:SetTexture(action.icon)
    elseif chip.label ~= action.label then
        chip.label = action.label
        P.SetTranslatedText(chip.text, Tr(action.label or ""))
        chip:SetWidth(math.max(SIZE, math.ceil(chip.text:GetStringWidth() or 40) + 12))
    end
    local section = mod.prefix .. part.key
    local identity = action.meta and action.meta .. "\031" .. section
    if identity and chip.identity ~= identity and M.RegisterControlMetadata then
        chip.identity = identity
        local tip = action.tooltip
        M.RegisterControlMetadata(chip, P.Meta(mod.page, mod.id, action.meta, "action", section),
            tip and tip[1] or action.label, "button")
    end
    local enabled = Enabled(action)
    if chip.icon then chip.icon:SetDesaturated(not enabled) end
    chip:SetAlpha(enabled and 0.9 or 0.35)
end

-- The part's actions, packed leftwards from x; returns the next x.
local function PaintActions(mod, inspector, part, scope, x)
    local hook, pool = mod.adapter.Actions, inspector.actionChips
    local actions = hook and hook(part, scope) or {}
    local used = {}
    for _, action in ipairs(actions) do
        local chip = pool[action.id] or ActionChip(inspector, action)
        pool[action.id], used[action.id] = chip, true
        BindAction(mod, inspector, chip, action, part)
        if chip.x ~= x or not chip:IsShown() then
            chip.x = x
            chip:ClearAllPoints()
            chip:SetPoint("TOPRIGHT", inspector, "TOPRIGHT", x, TOP)
            chip:Show()
        end
        x = x - (chip:GetWidth() or SIZE) - GAP
    end
    for id, chip in pairs(pool) do
        if not used[id] and chip:IsShown() then chip:Hide() end
    end
    return x
end

-- Builds the chips once per inspector (EditorInspector's header).
function Chips.Attach(mod, ui, inspector)
    inspector.chipOffers, inspector.actionChips = {}, {}
    local chips = { colors = ColorsChip(mod, inspector), outline = OutlineChip(inspector), layer = LayerChip(mod, ui, inspector) }
    chips.colors:SetScript("OnClick", function() OpenColors(mod, inspector) end)
    inspector.chips = chips
    return chips
end

-- Shows the chips the part has, packed from the right edge; the module's
-- action chips follow on the left. inspector.chipsWidth: the room they take.
function Chips.Paint(mod, inspector, part, scope)
    local chips = inspector.chips
    if not chips or not part then return end
    local offer = Offer(mod, inspector, part, scope)
    -- The shared chips are placed again only when the part (its offer) changes.
    if inspector.chipsOffer ~= offer then
        inspector.chipsOffer, inspector.chipOutline = offer, offer.outline
        -- From the right: :::, the gear left of it (as on MSUF's cards), then Layer.
        local x = -16
        for _, id in ipairs({ "colors", "outline", "layer" }) do
            local chip = chips[id]
            if chip then
                local shown = offer[id] ~= nil and offer[id] ~= false
                chip:SetShown(shown)
                if shown then
                    chip:ClearAllPoints()
                    chip:SetPoint("TOPRIGHT", inspector, "TOPRIGHT", x, TOP)
                    x = x - (chip:GetWidth() or SIZE) - GAP
                end
            end
        end
        inspector.sharedChipsX = x
    end
    local x = PaintActions(mod, inspector, part, scope, inspector.sharedChipsX)
    inspector.chipsWidth = -x - 16
end

-- A search hit on a layer setting (EditorNav.Reveal, after the hit selected the part's element in the
-- preview): MSUF's layer overview opens for that element, including on repeated hits from the same inspector.
function Chips.RevealLayer(mod, ui)
    if not HM.FocusLayers or P.Combat() then return false end
    HM.FocusLayers(ui.inspector, P.PreviewLayerMenu.Focus(function() return LayerOptions(mod, ui) end))
    return true
end

-- A short pulse on a widget the navigation landed on (a chip, a top-bar control).
function Chips.FlashWidget(widget)
    if not (widget and widget:IsVisible()) then return false end
    if T.PlayNeonFlash then T.PlayNeonFlash(widget, "success") end
    return true
end

-- Flashes a chip: where a search hit on a color setting lands (EditorNav).
function Chips.Flash(inspector, id)
    local chip = inspector and inspector.chips and inspector.chips[id]
    if not (chip and chip:IsShown()) then return false end
    return Chips.FlashWidget(chip)
end

-- What the chips of a part offer (contracts): { colors, outline, layer }.
function Chips.Offer(mod, inspector, part, scope) return Offer(mod, inspector, part, scope) end
