local _, P = ...
-- Cache the selected part's outline, color and layer shortcuts by part and scope.
-- In pattern v2 the ::: shortcut is the editor's only entry point for colors.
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
--   Actions  adapter.Actions(part, scope) supplies id, label or icon, tooltip, click, enabled and search meta.
--            Refresh after each write and reuse one chip per id. The page handles actions marked inMore.
local M, T, Tr, HM = P.M, P.T, P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local Chips = {}
P.EditorChips = Chips
local SIZE, GAP, TOP = T.controlHeights.buttonMini, T.spacing.xs, -8 -- every chip shares the header's top row
Chips.SIZE, Chips.TOP = SIZE, TOP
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
    if inspector.colorDots and inspector.colorDots.greyed then return inspector.colorDots.reason end
    local text, hook = Tr(TIPS.colors[2]), mod.adapter.ColorsNote
    local note = hook and inspector.part and hook(inspector.part, inspector.kind)
    return note and text .. "\n\n" .. Tr(note) or text
end

-- MSUF's color shortcut (:::) on `parent` (the inspector's header, a homes section's heading): same button, dots,
-- size and quiet alpha as Menu2's card shortcut (W.StyleColorActionButton where the host has it). tip: its text.
function Chips.Dots(parent, tip)
    local shared = P.W._Shared
    local add = P.W.StyleColorActionButton or shared and shared.AddThreeDotShortcutTextures
    local button = add and T.Button(parent, "", 34, SIZE, { noSearch = true, history = false }) or Chip(parent, "colors", tip)
    if add then
        HM.SkipHistoryCheckpoint(button)
        HM.ExcludeFromSearch(button, parent)
        add(button, PALETTE)
        -- greyed (EditorHomesList.PaintColors): no color behind the button can change now.
        button:SetAlpha(0.88)
        button:HookScript("OnEnter", function(self) self:SetAlpha(self.greyed and 0.38 or 1) end)
        button:HookScript("OnLeave", function(self) self:SetAlpha(self.greyed and 0.38 or 0.88) end)
        M.AddTooltip(button, TIPS.colors[1], tip, { hook = true })
        button:Hide()
    else
        for index, color in ipairs(PALETTE) do Square(button, "ARTWORK", (index - 2) * 5, 0, 4, color) end
    end
    return button
end
local function ColorsChip(mod, inspector) return Chips.Dots(inspector, function() return ColorsTip(mod, inspector) end) end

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
Chips.HostTargets = HostTargets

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
    -- Homes choose the color section by the displayed home, independently of the focused part.
    offer = { colors = not P.EditorHomes.Of(mod) and ColorRules(mod, part, scope) ~= nil, layer = LayerKeys(mod, part, scope),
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
        button:SetScript("OnClick", function()
            HM.PlayMenuClickSound()
            OpenLayer(mod, ui, inspector)
        end)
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
        HM.PlayMenuClickSound()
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
    local section = action.sectionId or mod.prefix .. part.key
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
        if not action.inMore then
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

-- Shows the chips the part has, packed leftwards from startX on the top row;
-- the module's action chips follow on the left. inspector.chipsWidth: room taken.
function Chips.Paint(mod, inspector, part, scope, startX)
    local chips = inspector.chips
    if not chips or not part then return end
    startX = startX or -16
    local offer = Offer(mod, inspector, part, scope)
    local resetWidth = mod.homes and P.EditorHomesList.InspectorColors(mod, inspector, part, scope)
    if inspector.chipsOffer ~= offer or inspector.chipsStartX ~= startX or inspector.paletteWidth ~= resetWidth then
        inspector.paletteWidth = resetWidth
        inspector.chipsOffer, inspector.chipsStartX, inspector.chipOutline = offer, startX, offer.outline
        -- From the right: :::, the gear left of it (as on MSUF's cards), then Layer.
        local x = startX
        for _, id in ipairs({ "colors", "outline", "layer" }) do
            local chip = chips[id]
            if chip then
                local shown = offer[id] ~= nil and offer[id] ~= false or id == "colors" and resetWidth ~= nil
                chip:SetShown(shown)
                if shown then
                    chip:ClearAllPoints()
                    chip:SetPoint("TOPRIGHT", inspector, "TOPRIGHT", x, TOP)
                    x = x - (chip:GetWidth() or SIZE) - GAP
                    if id == "colors" and resetWidth then x = x - resetWidth end
                end
            end
        end
        inspector.sharedChipsX = x
    end
    local x = PaintActions(mod, inspector, part, scope, inspector.sharedChipsX)
    local span = startX - x
    inspector.chipsWidth = span > 0 and (span - GAP) or 0
end

------------------------------------------------------------------ off-part lock
local function FlashLeftSwitch(ui, offKey, global)
    local list = ui and ui.elementPanel
    if not list then return end
    if global and global.key == offKey then
        P.ElementList.Scroll(list, 0)
    end
    local switch = P.ElementList.RevealSwitch(list, offKey, global)
    local row = (global and global.key == offKey and list.globalRow) or (list.rowByKey and list.rowByKey[offKey])
    if T.PlayNeonFlash then
        if row and row:IsVisible() then T.PlayNeonFlash(row, "warning", { beacon = true }) end
        if switch and switch:IsVisible() then T.PlayNeonFlash(switch, "warning", { beacon = true }) end
    end
end

local function NotifyPartOff(inspector)
    HM.PlayMenuClickSound()
    local reason = inspector.reason
    if reason and reason:IsShown() and T.PlayNeonFlash then
        T.PlayNeonFlash(reason, "warning", { beacon = true })
    end
    local model = Chips.PartsModel(inspector.ui)
    if inspector.offKey then FlashLeftSwitch(inspector.ui, inspector.offKey, model and model.GLOBAL) end
end

local function ApplyChipsLock(inspector, off)
    local chips = inspector.chips
    if chips then
        for id, chip in pairs(chips) do
            if chip then
                local alpha = id == "colors" and (chip.greyed and 0.38 or 0.88) or 1
                chip:SetAlpha(off and 0.35 or alpha)
            end
        end
    end
    if inspector.colorReset then inspector.colorReset:SetAlpha(off and 0.35 or 1) end
    for _, chip in pairs(inspector.actionChips or {}) do
        if chip and chip:IsShown() and off then chip:SetAlpha(0.35) end
    end
    local cover = inspector.chipsCover
    if not cover then return end
    local show = off and (inspector.chipsWidth or 0) > 0
    cover:SetShown(show)
    if not show then return end
    cover:ClearAllPoints()
    cover:SetPoint("TOPRIGHT", inspector, "TOPRIGHT", inspector.chipsStartX or -16, TOP)
    cover:SetSize(inspector.chipsWidth, SIZE)
    cover:SetFrameLevel((inspector:GetFrameLevel() or 1) + 45)
end

local function OffTooltipTitle(inspector)
    return Tr("%s is off."):format(inspector.offLabel or "")
end

local function OffTooltipBody(inspector)
    return Tr('Turn on "%s" to change this.'):format(inspector.offLabel or "")
end

-- Builds the click-absorbing dim covers used while the selected part (or its
-- parent / whole module) is switched off in the left Parts list.
function Chips.AttachOffCover(inspector)
    local function MakeCover(wheel)
        local cover = PixelLayoutRegion(CreateFrame("Button", nil, inspector))
        cover:EnableMouse(true)
        if wheel then
            local scrim = cover:CreateTexture(nil, "BACKGROUND")
            scrim:SetAllPoints(cover)
            scrim:SetColorTexture(0, 0, 0, 0.14)
            local hover = cover:CreateTexture(nil, "HIGHLIGHT")
            hover:SetAllPoints(cover)
            hover:SetColorTexture(1, 1, 1, 0.03)
            cover:EnableMouseWheel(true)
            cover:SetScript("OnMouseWheel", function(_, delta)
                local target = inspector.tab == "all" and inspector.allHolder or inspector
                if target and target.clip then P.BasicsPanel.Scroll(target, (target.offset or 0) - delta * 36) end
            end)
        end
        HM.SkipHistoryCheckpoint(cover)
        HM.ExcludeFromSearch(cover, inspector)
        M.AddTooltip(cover, function() return OffTooltipTitle(inspector) end,
            function() return OffTooltipBody(inspector) end, { hook = true })
        cover:SetScript("OnClick", function() NotifyPartOff(inspector) end)
        cover:Hide()
        return cover
    end
    inspector.offCover = MakeCover(true)
    inspector.chipsCover = MakeCover(false)
    inspector.NotifyPartOff = function() NotifyPartOff(inspector) end
end

-- Locks and dims the right-hand inspector body and header chips while offDef is off.
local function PartDef(model, part)
    if model.GLOBAL and model.GLOBAL.key == part.key then return model.GLOBAL end
    for _, def in ipairs(model.LIST) do
        if def.key == part.key then return def end
    end
end

function Chips.PartDef(model, part) return PartDef(model, part) end

-- The page's parts model: a homes page's list (Menu/EditorHomesList.lua) lists homes and keeps it as `parts`, which
-- still answers for every part (its switch, what holds it off, the module's switch).
function Chips.PartsModel(ui)
    local model = ui and ui.elementPanel and ui.elementPanel.model
    return model and model.parts or model
end

-- Finds the off left-list switch blocking `part`: whole module first, then `part` or an ancestor.
function Chips.OffSource(mod, ui, part, globalPart)
    local model = Chips.PartsModel(ui)
    if not model then return nil, nil end
    if model.GLOBAL then
        local gkey, gon = model.Presence(ui, model.GLOBAL)
        if gkey ~= nil and not gon then return model.GLOBAL, globalPart end
    end
    local cur = part
    while cur do
        local def = PartDef(model, cur)
        if def then
            local key, on = model.Presence(ui, def)
            if key ~= nil and not on then return def, cur end
        end
        cur = cur.parent and mod.registry.Part(cur.parent) or nil
    end
    return nil, nil
end

function Chips.UpdateOffCover(mod, inspector, offDef, offPart, baseTop, subH, tabsH, left, border)
    local tabsTop = baseTop + subH
    local top = tabsTop + (inspector.split and tabsH or 0)
    if inspector.tabsTop ~= tabsTop then
        inspector.tabsTop = tabsTop
        inspector.basicsTab:ClearAllPoints()
        inspector.basicsTab:SetPoint("TOPLEFT", inspector, "TOPLEFT", left, -tabsTop)
    end
    if inspector.contentTop ~= top then
        inspector.contentTop = top
        for _, area in ipairs({ inspector.clip, inspector.allHolder }) do
            area:ClearAllPoints()
            area:SetPoint("TOPLEFT", inspector, "TOPLEFT", border, -top)
            area:SetPoint("BOTTOMRIGHT", inspector, "BOTTOMRIGHT", -border, T.spacing.sm)
        end
    end
    local off = offDef ~= nil
    inspector.partOff = off
    inspector.offKey = off and offDef.key or nil
    inspector.offLabel = off and (offPart and P.EditorRegistry.DisplayLabel(mod, offPart, inspector.kind) or Tr(offDef.label or "")) or nil
    -- A homes page: only the module's or the home's own switch covers the column; another part of the home that is
    -- off (a picked tile, a section's part) locks only its sections (EditorAllSettings LockPart).
    local homes = off and offPart == inspector.part and P.EditorHomes.Of(mod)
    local home = homes and homes.Shown(inspector.ui, offPart)
    -- A home with independent controls can limit even its own switch to the sections of that part.
    local picked = home and (home.switch ~= offPart.key or home.def.lockSections) or false
    mod.allSettings.LockPart(inspector.ui, picked and offPart or nil)
    off = off and not picked
    local alpha = off and 0.38 or 1
    if inspector.clip then inspector.clip:SetAlpha(alpha) end
    if inspector.allHolder then inspector.allHolder:SetAlpha(alpha) end
    ApplyChipsLock(inspector, off or picked)
    local cover = inspector.offCover
    if not cover then return end
    cover:SetShown(off)
    if not off then return end
    cover:SetFrameLevel((inspector:GetFrameLevel() or 1) + 45)
    if inspector.offCoverTop ~= top then
        inspector.offCoverTop = top
        cover:ClearAllPoints()
        cover:SetPoint("TOPLEFT", inspector, "TOPLEFT", border, -top)
        cover:SetPoint("BOTTOMRIGHT", inspector, "BOTTOMRIGHT", -(border + 10), T.spacing.sm)
    end
end

-- A search hit on a layer setting (EditorNav.Reveal, after the hit selected the part's element in the
-- preview): MSUF's layer overview opens for that element, including on repeated hits from the same inspector.
function Chips.RevealLayer(mod, ui)
    if not HM.FocusLayers or P.Combat() then return false end
    HM.FocusLayers(ui.inspector, P.PreviewLayerMenu.Focus(function() return LayerOptions(mod, ui) end))
    return true
end

-- A pulse on a widget the navigation landed on (a chip, a top-bar control, a parts switch).
function Chips.FlashWidget(widget, kind)
    if not (widget and widget:IsVisible()) then return false end
    if T.PlayNeonFlash then T.PlayNeonFlash(widget, kind or "warning", { beacon = true }) end
    return true
end

-- Flashes a chip: where a search hit on a color setting lands (EditorNav).
function Chips.Flash(inspector, id, kind)
    local chip = inspector and inspector.chips and inspector.chips[id]
    if not (chip and chip:IsShown()) then return false end
    return Chips.FlashWidget(chip, kind)
end

-- What the chips of a part offer (contracts): { colors, outline, layer }.
function Chips.Offer(mod, inspector, part, scope) return Offer(mod, inspector, part, scope) end

------------------------------------------------------------------ inline needs links
function Chips.SetNumberEnabled(row, box, enabled)
    local setEnabled = P.W.SetControlEnabled
    setEnabled(box, enabled)
    if row.minus then setEnabled(row.minus, enabled) end
    if row.plus then setEnabled(row.plus, enabled) end
end

function Chips.BindNumberReason(row, mod, rule, keyFn, editWhileOff)
    if not (row and row.box and mod and rule) then return end
    local setReason = P.W.SetControlDisabledReason
    if not setReason then return end
    local function Why()
        return select(2, P.RuleEnabled(mod.id, rule, keyFn, true, editWhileOff))
    end
    for _, control in ipairs({ row.box, row.minus, row.plus }) do
        if control then setReason(control, Why) end
    end
end

function Chips.NeedsText(mod, needKey, isOff, choice, currentPart)
    if not (mod and needKey) or needKey == "enabled" then return nil end
    local registry = mod.registry
    if not registry.PartOf(needKey) or registry.Dropped(needKey) then return nil end
    local record = registry.Setting(needKey)
    if record and record.hidden == true then return nil end
    local catalogRule = P.catalog[mod.id] and P.catalog[mod.id].rules[needKey]
    local raw = record and record.label or catalogRule and catalogRule.label
    if not raw or raw == "" then return nil end
    local name = Tr(raw)
    local home = registry.HomeOf(needKey)
    if home and currentPart and home ~= currentPart then
        local scope = P.EditorRegistry.Scope(mod)
        local partLabel = Tr(registry.Label(home, scope) or home.label)
        if partLabel and partLabel ~= "" then name = name .. " (" .. partLabel .. ")" end
    end
    if isOff == "choice" and choice then name = choice .. " · " .. name end
    if isOff == true then return Tr("Turn off %s"):format(name) .. " \226\128\186" end
    return Tr("Needs %s"):format(name) .. " \226\128\186"
end

local function MeasureWidth(fs)
    if not fs then return 0 end
    local measure = fs.GetUnboundedStringWidth or fs.GetStringWidth
    return measure and measure(fs) or 0
end

local function EnsureNeedsLink(mod, parent, owner, level)
    local link = PixelLayoutRegion(CreateFrame("Button", nil, parent))
    link:SetFrameLevel(level + 12)
    link:SetHeight(16)
    local accent = T.colors.accent or T.colors.text
    link.text = T.Font(link, "GameFontHighlightSmall", "", accent, "control")
    link.lock = P.ElementList.Lock(link, true)
    link.text:SetPoint("LEFT", link.lock, "RIGHT", 3, 0)
    link.text:SetPoint("RIGHT", link, "RIGHT", 0, 0)
    link.text:SetJustifyH("RIGHT")
    link.text:SetWordWrap(false)
    link.text:SetNonSpaceWrap(true)
    HM.SkipHistoryCheckpoint(link)
    HM.ExcludeFromSearch(link, owner or parent)
    link:SetScript("OnEnter", function(self) if self.needKey then self.text:SetTextColor(1, 1, 1, 1) end end)
    link:SetScript("OnLeave", function(self)
        local c = self.needKey and T.colors.accent or T.colors.muted
        self.text:SetTextColor(c[1], c[2], c[3], 1)
    end)
    M.AddTooltip(link, function() return link.cached end, nil, { hook = true })
    link:HookScript("OnHide", P.Suite.Safety.HideOwnedTooltip)
    link:SetScript("OnClick", function(self)
        if self.needKey and not P.Combat() then mod.nav.Reveal(self.needKey, { beacon = true }) end
    end)
    link:Hide()
    return link
end
-- Use the full caption width. A link that cannot fit beside it goes below the control and its notes.
local function PlaceNeedsLink(link, textW, widget, row)
    local pad = P.EditorSettingRows.RESET_SLOT + 2
    local title = widget and HM.GetControlTitle(widget)
    local label = not title and widget and HM.GetControlLabel(widget)
    local frame = row and row.frame or widget and widget:GetParent()
    if not frame then return false end
    local width, room = frame:GetWidth()
    link:ClearAllPoints()
    if row and row.minus then
        local cluster = row.box:GetWidth() + P.EditorSettingRows.RESET_SLOT + P.EditorSettingRows.STEPPER_ROOM + 14
        link:SetPoint("RIGHT", row.minus, "LEFT", -6, 0)
        room = width - 16 - math.ceil(MeasureWidth(row.label)) - cluster
    elseif title or label or row and row.label then
        local gear = label and widget._msuf2OutlineGear
        local caption = title or label or row.label
        if gear then link:SetPoint("RIGHT", gear, "LEFT", -6, 0)
        elseif row then link:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -pad, row.needsY or (label and -4 or -2))
        else
            link:SetPoint("RIGHT", frame, "RIGHT", -pad, 0)
            link:SetPoint("TOP", caption, "TOP", 0, 1)
        end
        room = width - pad - (label and not (row and row.needsY) and 52 or 16)
        if not (row and row.needsY) then room = room - math.ceil(MeasureWidth(caption)) - 8 end
        if gear then room = room - gear:GetWidth() - 6 end
    end
    if not room or row and row.hint and not link.needKey and textW > room then return false end
    local below = row and row.group and not row.needsY and (textW > room or row.spec and row.spec.editor == "homeTiles") or false
    link.text:SetWordWrap(below)
    link.text:SetJustifyH(below and "LEFT" or "RIGHT")
    if below then
        link:ClearAllPoints()
        link:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", T.indent, T.spacing.xs)
        link:SetWidth(math.min(textW, math.max(1, width - T.indent - pad)))
        local height = math.max(16, math.ceil(link.text:GetStringHeight()) + 2)
        link:SetHeight(height)
        row.linkHeight = height + T.spacing.xs
    else
        link:SetSize(math.min(textW, math.max(48, room)), 16)
    end
    return true
end

local function HideLink(link)
    if link then
        link.needKey = nil
        link:Hide()
    end
end

local function HasKey(keys, target)
    for _, key in ipairs(keys or {}) do
        if key == target then return true end
    end
end

local function ApplyNeedsLink(mod, link, text, needKey, widget, row)
    link.needKey = needKey
    local color = needKey and T.colors.accent or T.colors.muted
    link.text:SetTextColor(color[1], color[2], color[3], 1)
    if link.cached ~= text then
        link.cached = text
        P.SetTranslatedText(link.text, text)
    end
    local textW = math.ceil(MeasureWidth(link.text)) + link.lock:GetWidth() + 7
    if not PlaceNeedsLink(link, textW, widget, row) then return HideLink(link) end
    link:EnableMouse(needKey ~= nil or textW > link:GetWidth())
    link:Show()
end

function Chips.RefreshNeedsLink(mod, row, inspector, keyFn, editWhileOff)
    if not (mod and row and row.frame) then return end
    row.linkHeight = nil
    inspector = inspector or row.inspector
    if inspector and inspector.partOff then return HideLink(row.needsLink) end
    local spec, widget = row.spec, row.box or (row.widgets and row.widgets[1])
    if spec and (spec.note or spec.overlay or spec.checklist or spec.editor == "edgeSwitches") then
        return HideLink(row.needsLink)
    end
    if widget and widget._msuf2AppliedEnabled == true then return HideLink(row.needsLink) end
    -- Older hosts return only text. Recover a target only from the same tile or catalog reason.
    local needKey, isOff, needVal, why
    local readReason = P.W.DisabledReasonText
    if widget and readReason and widget._msuf2AppliedEnabled == false and not row.needsKey then
        why, needKey, isOff, needVal = readReason(widget)
        if not why then return HideLink(row.needsLink) end
        if not needKey and spec and spec.editor == "homeTiles" and widget.blocked then
            local reason, target = widget.blocked()
            if why == reason then needKey = target end
        end
    end
    if not why or row.group and not needKey then
        local key = row.keys and row.keys[1]
        local rule = key and mod.rows.Rule(key)
        if rule then
            local part = row.part or (inspector and inspector.part)
            if editWhileOff == nil and part and part.row then editWhileOff = part.row.editWhileOff end
            local ok, reason, target, off, value = P.RuleEnabled(mod.id, rule, keyFn or mod.adapter.KeyFn, true, editWhileOff)
            if ok == false and (not why or reason == why) then why, needKey, isOff, needVal = reason, target, off, value end
        end
    end
    if needKey == "enabled" and row.needsKey then needKey = row.needsKey end
    -- The section switch already explains why its rows are grey. Keep their disabled tooltips.
    local header = row.group and row.group.header
    if needKey and (HasKey(row.keys, needKey) or header and header.homeKey == needKey
        and header.homeSwitch and header.homeSwitch:IsShown()) then return HideLink(row.needsLink) end
    local text = Chips.NeedsText(mod, needKey, isOff, needVal, row.part or (inspector and inspector.part))
    if not text then text, needKey = why, nil end
    if not text then return HideLink(row.needsLink) end
    row.needsLink = row.needsLink or EnsureNeedsLink(mod, row.frame, row.frame, row.frame:GetFrameLevel() or 1)
    ApplyNeedsLink(mod, row.needsLink, text, needKey, widget, row)
end

function Chips.RefreshBasicsLinks(mod, inspector, part, widgets)
    if not (mod and widgets) then return end
    local off = inspector and inspector.partOff
    local readReason = P.W.DisabledReasonText
    for _, widget in ipairs(widgets) do
        if off or not readReason or widget._msuf2AppliedEnabled ~= false then
            HideLink(widget._msufSuiteNeedsLink)
        else
            local reason, needKey, isOff, needVal = readReason(widget)
            local text = reason and needKey and needKey ~= widget._msufSuiteKey
                and Chips.NeedsText(mod, needKey, isOff, needVal, part) or nil
            if not text then text, needKey = reason, nil end
            if not text then
                HideLink(widget._msufSuiteNeedsLink)
            else
                local link = widget._msufSuiteNeedsLink
                    or EnsureNeedsLink(mod, widget:GetParent(), inspector, widget:GetFrameLevel() or 1)
                widget._msufSuiteNeedsLink = link
                ApplyNeedsLink(mod, link, text, needKey, widget, nil)
            end
        end
    end
end
