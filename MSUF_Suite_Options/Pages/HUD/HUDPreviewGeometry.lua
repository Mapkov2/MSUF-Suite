local _, P = ...
-- The HUD page's preview geometry (Suite pattern v2, owner rule 3), shared by its tabs. It turns the
-- handles of a tab's preview meta (HUDPreviewMeta / CharacterPanelPreviewMeta / XPBarPreviewMeta) into
-- click targets that select their part in the tab's inspector, resize grips (Menu/PreviewResize.lua) that
-- write the meta's resize keys, and the exact values of the selection (the strip under the preview).
--   local geo = P.HUDPreviewGeometry.New(opts)
--     opts.module   the catalog id of the keys ("<module>:<key>" in the meta names another module)
--     opts.meta     the handle table (meta.Handles(id))
--     opts.layer    the hit buttons' parent (the canvas the sample is drawn on; Rect offsets are in it)
--     opts.gripLayer the grips' parent (default opts.layer; an unscaled frame keeps them readable)
--     opts.drawn(key, button) -> the drawn value of a size stored as 0 (inherit / automatic) (optional)
--     opts.paint()  repaint after a cancelled gesture (optional)
--     opts.picked(id, handle) after a selection: the page marks or outlines its own parts (optional)
--   geo:Bind(id, region, level) -> the hit button of a meta handle over region (made once per id; a click
--                                  selects its part); region nil hides it
--   geo:Rect(id, x, y, width, height, level) the same over a rectangle of the layer (TOPLEFT offsets)
--   geo:Adopt(id, region)   an existing hit region of the page (a drag handle) becomes the meta handle id:
--                           grips, outline and values follow it; the page keeps its own clicks
--   geo:Hide(id) / geo:HideAll()
--   geo:Select(id, quiet)   selects a handle: grips, outline, values; quiet = no inspector jump
--   geo:Focus(key, part)    the handle whose meta names key (else the part's first one) -> selected id
--   geo:Values(ctx, parent, width, onHeight) -> shared field bar; geo:SetValuesWidth(width) on resize
--   geo:Refresh()           after a paint: grips and values follow the selected handle
--   geo.selected            the selected handle id
-- Units: a resize key is in the setting's units; the handle in layer units. entry.unit (a number or
-- function(button, axis)) converts: layer units per setting unit (a percent of a width).
-- Performance: nothing per frame; the grips run only during a gesture (PreviewResize).
local Geometry = {}
Geometry.__index = Geometry
P.HUDPreviewGeometry = Geometry
local Tr, HM = P.Tr, P.HM
local PixelLayoutRegion = P.Suite.PixelLayoutRegion or function(region) return region end
local LABELS = { x = "X", y = "Y", docked = "Gap", width = "Width", height = "Height", size = "Size" }
local ORDER = { "x", "y", "docked", "width", "height", "size" }
local SIZE_FIRST = { "width", "height", "size", "x", "y", "docked" }

function Geometry.New(opts)
    local geo = setmetatable({ opts = opts, buttons = {} }, Geometry)
    geo.grips = P.PreviewResize.New({
        layer = opts.gripLayer or opts.layer, targets = geo.buttons,
        spec = function(button) return geo:Spec(button) end,
        begin = function() geo.resizing = true end,
        finish = function(_, wrote)
            geo.resizing = nil
            if not wrote and opts.paint then opts.paint() end
        end,
    })
    return geo
end

-- The module, rule and stored key of a meta key.
function Geometry:Rule(key)
    if not key then return nil end
    local id, rest = key:match("^(%a+):(.+)$")
    id, key = id or self.opts.module, rest or key
    local catalog = P.catalog[id]
    return id, catalog and catalog.rules[key], key
end

local function Clamp(rule, value)
    local step = rule.step or 1
    value = math.floor(value / step + .5) * step
    if rule.min then value = math.max(rule.min, value) end
    if rule.max then value = math.min(rule.max, value) end
    return value
end

function Geometry:Read(key)
    local id, rule, stored = self:Rule(key)
    if not rule then return nil end
    return tonumber(P.Get(id, stored)) or 0
end

-- One undo step for the keys of one module.
function Geometry:Write(values)
    local id, batch = nil, {}
    for key, value in pairs(values) do
        local owner, rule, stored = self:Rule(key)
        if rule then id, batch[stored] = owner, Clamp(rule, value) end
    end
    if not id or P.Combat() then return false end
    return P.SetMany(id, batch) ~= false
end

------------------------------------------------------------------ hit targets
local function Unit(button, axis)
    local unit = button.entry.unit
    if type(unit) == "function" then unit = unit(button, axis) end
    return tonumber(unit) or 1
end

local function Enter(geo, button, entering)
    if geo.selected ~= button.id then P.PreviewInteraction.Outline(button, entering, 1) end
end

function Geometry:Button(id, level)
    local button = self.buttons[id]
    if button then return button end
    local entry = self.opts.meta[id]
    if not entry then return nil end
    button = PixelLayoutRegion(CreateFrame("Button", nil, self.opts.layer))
    button.id, button.entry = id, entry
    button:SetFrameLevel(self.opts.layer:GetFrameLevel() + (level or 4))
    button:RegisterForClicks("LeftButtonUp")
    HM.SkipHistoryCheckpoint(button)
    HM.AllowCombatClick(button)
    button:SetScript("OnClick", function()
        local interaction = P.PreviewInteraction
        interaction.Pick(button, self.buttons, function(hit)
            if hit.spec and self.opts.pickText then return self.opts.pickText(hit) end
            self:Select(hit.id)
        end, function(hit)
            return interaction.PartLabel(self.opts.inspect or self.opts.module, hit.entry.part)
        end, function(hit) return hit.entry end, self.buttons[self.selected])
    end)
    button:SetScript("OnEnter", function() Enter(self, button, true) end)
    button:SetScript("OnLeave", function() Enter(self, button, false) end)
    button:SetScript("OnHide", function() P.PreviewInteraction.Outline(button, false) end)
    button:Hide()
    if self.opts.input then self.opts.input:Button(button) end
    self.buttons[id] = button
    return button
end

function Geometry:Bind(id, region, level)
    local button = self:Button(id, level)
    if not button then return nil end
    if not region then return self:Hide(id) end
    if button.region ~= region then
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", region, "TOPLEFT", -2, 2)
        button:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", 2, -2)
        button.region = region
    end
    button:SetShown(region:IsShown())
    return button
end

function Geometry:Rect(id, x, y, width, height, level)
    local button = self:Button(id, level)
    if not button then return nil end
    button.region = nil
    button:ClearAllPoints()
    button:SetPoint("TOPLEFT", self.opts.layer, "TOPLEFT", x, y)
    button:SetSize(math.max(4, width), math.max(4, height))
    button:Show()
    return button
end

function Geometry:Adopt(id, region)
    local entry = self.opts.meta[id]
    if not (entry and region) then return nil end
    local former = self.buttons[id]
    if former and former ~= region and self.selected == id then P.PreviewInteraction.Outline(former, false) end
    region.id, region.entry = id, entry
    self.buttons[id] = region
    return region
end

function Geometry:Hide(id)
    local button = self.buttons[id]
    if button and button:IsShown() then button:Hide() end
end

function Geometry:HideAll()
    for id in pairs(self.buttons) do self:Hide(id) end
end

------------------------------------------------------------------ resize
-- The value a grip starts from: the stored one, or the drawn one while it is 0 (inherit / automatic).
local function Start(geo, button, key)
    local value = geo:Read(key)
    if (not value or value <= 0) and geo.opts.drawn then value = geo.opts.drawn(key, button) end
    return value
end

local function WH(geo, button, resize)
    local wKey, hKey = resize.width, resize.height
    local function Of(key, axis)
        local value = key and Start(geo, button, key)
        return value and value * Unit(button, axis) or nil
    end
    local function Axis(key, axis, value, free)
        if not key or not value then return value, false end
        local _, rule = geo:Rule(key)
        local unit = Unit(button, axis)
        local stored = Clamp(rule, value / unit)
        return stored * unit, not free and (stored == rule.min or stored == rule.max)
    end
    return {
        usesAlt = true, mode = "wh", axes = wKey and hKey and "xy" or wKey and "x" or "y", grow = button._hudGrow,
        read = function() return Of(wKey, "x"), Of(hKey, "y") end,
        clamp = function(w, h, free)
            local wLimit, hLimit
            w, wLimit = Axis(wKey, "x", w, free)
            h, hLimit = Axis(hKey, "y", h, free)
            return w, h, wLimit or hLimit, false
        end,
        text = function(w, h)
            local width = wKey and w and Tr("W %d"):format(math.floor(w / Unit(button, "x") + .5))
            local height = hKey and h and Tr("H %d"):format(math.floor(h / Unit(button, "y") + .5))
            if width and height then return width .. " - " .. height end
            return width or height or ""
        end,
        write = function(w, h)
            local values = {}
            if wKey and w then values[wKey] = w / Unit(button, "x") end
            if hKey and h then values[hKey] = h / Unit(button, "y") end
            return geo:Write(values)
        end,
    }
end

local function Uniform(geo, button, key, font)
    return {
        usesAlt = true, mode = "uniform", grow = button._hudGrow, live = "size",
        read = function() return Start(geo, button, key) end,
        clamp = function(value, _, free)
            local _, rule = geo:Rule(key)
            local stored = Clamp(rule, value)
            return stored, nil, not free and (stored == rule.min or stored == rule.max), false
        end,
        text = function(value) return Tr(font and "Font %d" or "Size %d"):format(math.floor(value + .5)) end,
        write = function(value) return geo:Write({ [key] = value }) end,
    }
end

local function Usable(geo, key)
    local id, rule = geo:Rule(key)
    return rule ~= nil and P.RuleEnabled(id, rule)
end

-- The resize spec of a hit button, from its meta entry (nil: no size of its own, or the setting is off).
function Geometry:Spec(button)
    local entry = button and button.entry
    local resize = entry and entry.resize
    if not resize or P.Combat() or (entry.enabled and not entry.enabled()) then return nil end
    local point = entry.grow
    if point and point:sub(1, 1) == "@" then
        point = P.Suite.AnchorPoints[self:Read(point:sub(2))] or "CENTER"
    end
    if point and point ~= button._hudGrowPoint then
        button._hudGrowPoint = point
        button._hudGrow = { P.PreviewResize.Fraction(point) }
    end
    if resize.size then return Usable(self, resize.size) and Uniform(self, button, resize.size, entry.font) or nil end
    local wKey = resize.width and Usable(self, resize.width) and resize.width or nil
    local hKey = resize.height and Usable(self, resize.height) and resize.height or nil
    if not (wKey or hKey) then return nil end
    return WH(self, button, { width = wKey, height = hKey })
end

------------------------------------------------------------------ selection
-- The part of a handle in its tab's inspector: a click selects it there (owner rule 2).
local function Inspect(geo, entry)
    local mod = P.EditorRegistry.Modules()[geo.opts.inspect or geo.opts.module]
    if not (mod and mod.nav and entry.part) or P.Combat() then return end
    local ui = mod.nav.ui
    local current = ui and mod.inspector and mod.inspector.Part and mod.inspector.Part(ui)
    local inspected = ui and ui.checklistItem or current
    local part = mod.registry.Part(entry.part)
    local tab = part and part.checklistParent and "all" or nil
    if not inspected or inspected.key ~= entry.part or tab and mod.inspector.Tab(ui) ~= tab then
        mod.nav.SelectPart(entry.part, { show = false, tab = tab })
    end
    if entry.reveal and ui then mod.allSettings.Reveal(ui, entry.reveal, { quiet = true }) end
end

function Geometry:Select(id, quiet)
    local previous = self.selected and self.buttons[self.selected]
    local button = id and self.buttons[id]
    if previous and previous ~= button then P.PreviewInteraction.Outline(previous, false) end
    self.selected = button and id or nil
    if button and button:IsShown() then P.PreviewInteraction.Outline(button, true, 1) end
    self.grips:Attach(button and button:IsShown() and button or nil)
    if self.values then self:PaintValues() end
    if self.opts.picked then self.opts.picked(self.selected, button) end
    if button and not quiet then Inspect(self, button.entry) end
    return self.selected
end

local function Names(map, key)
    if not map then return false end
    for _, value in pairs(map) do if value == key then return true end end
    return false
end

-- Prefer the part's own editor, then a grip or drag target before a shared field.
function Geometry:Focus(key, part)
    local best, rank = nil, 0
    for id, button in pairs(self.buttons) do
        local entry = button.entry
        if button:IsShown() then
            local own = part ~= nil and entry.part == part
            local direct = key ~= nil and (Names(entry.move, key) or Names(entry.resize, key) or entry.layer == key or entry.order == key)
            local names = direct or key ~= nil and Names(entry.fields, key)
            local score = names and (own and 4 or direct and 3 or 2) or (own and 1) or 0
            if score > rank or score == rank and score > 0 and id < best then best, rank = id, score end
        end
    end
    if not best then
        local selected = self.selected and self.buttons[self.selected]
        local mod = P.EditorRegistry.Modules()[self.opts.inspect or self.opts.module]
        local child = selected and mod and mod.registry.Part(selected.entry.part)
        if child and child.checklistParent and child.checklistParent.key == part then return self.selected end
        self:Select(nil, true)
        return nil
    end
    self:Select(best, true)
    if key and self.values then self.values:FocusField(key) end
    return best
end

function Geometry:Refresh()
    if self.resizing then return end
    local button = self.selected and self.buttons[self.selected]
    if button and not button:IsShown() then return self:Select(nil, true) end
    if button then P.PreviewInteraction.Outline(button, true, 1) end
    self.grips:Attach(button)
    if self.values then self:PaintValues() end
end

------------------------------------------------------------------ exact fields
-- Build a permanent field per setting. Cached editors never change which profile key their reset or commit writes.
local function AddField(geo, key, kind, entry)
    local module, rule, stored = geo:Rule(key)
    if not rule then return end
    local bar = geo.values
    if not bar.fields[key] then
        local unit = entry.units and entry.units[kind] or P.PreviewFields.UnitOf(stored)
        local data = P.PreviewFields.Rule(module, stored, { unit = unit,
            enabled = function()
                return (not entry.enabled or entry.enabled()) and P.RuleEnabled(module, rule, nil, false, true)
                    and (kind ~= "docked" or P.Get(module, entry.dockedWhen) == true)
                    and not ((kind == "x" or kind == "y") and entry.docked and entry.docked())
            end,
            label = Tr(kind == "size" and entry.font and "Font size" or LABELS[kind]),
            set = function(value) return geo:Write({ [key] = value }) end })
        if geo.opts.drawn and (kind == "width" or kind == "height" or kind == "size") then
            data.auto = function()
                local button = geo.selected and geo.buttons[geo.selected]
                if button and geo:Read(key) == 0 then return geo.opts.drawn(key, button) end
            end
        end
        bar:Field(key, data)
    end
    return key
end

function Geometry:PaintValues()
    local bar = self.values
    if not bar then return end
    local button = self.selected and self.buttons[self.selected]
    local entry = button and button.entry
    if self.opts.defaultEntry and not (entry and (entry.move or entry.resize)) then entry = self.opts.defaultEntry end
    local docked = entry and entry.dockedWhen and (self.selected == "tracker" or P.Get(self.opts.module, entry.dockedWhen))
    if self.fieldEntry == entry and self.fieldWidth == self.valuesWidth and self.fieldDocked == docked then
        bar:PaintFields()
        return
    end
    self.fieldEntry, self.fieldWidth, self.fieldDocked = entry, self.valuesWidth, docked
    local ids = {}
    if entry then
        local sizeFirst = entry == self.opts.defaultEntry or self.opts.module == "xpBar" and self.selected == "displayStyle"
        for _, kind in ipairs(sizeFirst and SIZE_FIRST or ORDER) do
            local key = entry.move and entry.move[kind] or entry.resize and entry.resize[kind] or entry.fields and entry.fields[kind]
            if kind == "size" and entry == self.opts.defaultEntry and self.opts.module == "announcements" then key = "scale" end
            if key and (kind ~= "docked" or docked) then ids[#ids + 1] = AddField(self, key, kind, entry) end
        end
    end
    local height = bar:ShowFields(ids, self.valuesWidth)
    if height ~= self.valuesHeight then
        self.valuesHeight = height
        if self.onValuesHeight then self.onValuesHeight(height) end
    end
end

function Geometry:SetValuesWidth(width)
    width = math.max(1, math.floor(width or 0))
    if self.valuesWidth == width then return end
    self.valuesWidth = width
    self:PaintValues()
end

function Geometry:Values(ctx, parent, width, onHeight)
    local function Columns(room)
        if (self.opts.module == "xpBar" or self.opts.module == "objectives") and room >= 520 then return 4 end
        return P.PreviewFields.Columns(room)
    end
    self.values = P.PreviewFields.New(ctx, parent, { columns = Columns, width = 120 })
    self.onValuesHeight = onHeight
    self:SetValuesWidth(width)
    return self.values
end
