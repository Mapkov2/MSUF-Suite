local _, P = ...
-- Geometry gestures on the action bar preview (owner rule 3): X/Y by drag and
-- arrow keys (Shift = 10 px) through the shared handle kit
-- (Menu/PreviewInteraction.Handles), sizes by the shared resize grips
-- (Menu/PreviewResize.lua): button size and height percent, text and endcap
-- sizes, the background padding (side grips one axis, corners both), the
-- recommendation's expansion, the flyout scale and arrow size. A gesture edits
-- only settings of the open tab: a bar's own keys on its bar tab, the shared
-- ones on All bars. Dragging a button moves the whole bar (its screen X/Y).
-- Nothing per frame while idle: the kit follows a drag with one OnUpdate on
-- the dragged region, a grip with one on the grip, both only while held.
local ID = "actionbars"
local Meta, Adapter = P.ActionBarsPreviewMeta, P.ActionBarsAdapter
local Drag = {}
P.ActionBarsPreviewDrag = Drag
local STEPS = { shift = 10, ctrl = 10 }

local function Rule(key) return P.catalog[ID].rules[key] end
local function Expand(template) return template and (template:gsub("%*", "bar" .. Adapter.Bar(), 1)) or nil end
local function Live(key) return key and Rule(key) and not Rule(key).hidden and Adapter.OnTab(key) end
local function Round(value) return math.floor(value + .5) end
local function Clamp(rule, value) return math.max(rule.min, math.min(rule.max, Round(value))) end

------------------------------------------------------------------ moving
-- The X and Y keys a handle's drag writes on this tab, or nil.
function Drag.MoveKeys(handle)
    local info = Meta.handles[handle]
    local x, y = (info and info.move or ""):match("^(%S+)%s+(%S+)$")
    x, y = Expand(x), Expand(y)
    if Live(x) and Live(y) then return x, y end
end

local function Read(region)
    local x, y = Drag.MoveKeys(region.abMove)
    if not x then return 0, 0 end
    return tonumber(P.Get(ID, x)) or 0, tonumber(P.Get(ID, y)) or 0
end

local function Write(region, x, y)
    local xKey, yKey = Drag.MoveKeys(region.abMove)
    if not xKey or P.Combat() then return false end
    x, y = Clamp(Rule(xKey), x), Clamp(Rule(yKey), y)
    if x == P.Get(ID, xKey) and y == P.Get(ID, yKey) then return false end
    return P.SetMany(ID, { [xKey] = x, [yKey] = y }) ~= false
end

-- The drawing follows the cursor: the text, the bar or the element itself
-- moves from where the press found it; the repaint after the write places it.
local function Target(ui, region)
    if region.abMove == "canvas" then return ui.canvas end
    return region.abLabel or region
end
local function Follow(ui, region, dx, dy)
    local origin, target = region.abOrigin, Target(ui, region)
    if not origin then return end
    target:ClearAllPoints()
    target:SetPoint(origin[1], origin[2], origin[3], origin[4] + dx, origin[5] + dy)
end

local function Dragged(ui, region, phase, moved)
    if phase == "press" then
        region.abOrigin = { Target(ui, region):GetPoint(1) }
    elseif phase == "start" then
        ui.frozen = true
        if ui.grips then ui.grips:Hide() end
        -- A mouseover bar shows while it is dragged (ActionBarsPreviewMotion.lua).
        P.ActionBarsPreviewMotion.Fade(ui)
    elseif phase == "stop" or phase == "cancel" then
        ui.frozen = nil
        P.ActionBarsPreviewMotion.Fade(ui)
    elseif phase == "done" and moved then
        -- A dragged button moved the bar: the bar is what is selected now.
        if region.abMove == "canvas" then P.ActionBarPreview.Select(ui, "canvas", nil, true) end
    end
end

-- Adds one preview region: abTarget is the handle a click selects, abMove the
-- handle whose X/Y a drag writes (a button moves the whole bar).
local function Add(ui, region, target, move, label)
    if not region or ui.dragRegions[region] then return end
    ui.dragRegions[region] = true
    region.abTarget, region.abMove, region.abLabel, region.abOrigin = target, move, label or false, false
    ui.handleKit:Add(region, region, function() return Read(region) end,
        function(x, y) return Write(region, x, y) end,
        { follow = function(_, dx, dy) Follow(ui, region, dx, dy) end,
          can = function() return region:IsVisible() and Drag.MoveKeys(region.abMove) ~= nil end })
end

-- Keep non-draggable overlays in the same picker as the buttons beneath them.
local function AddStatic(ui, region, target)
    if not region or ui.handleKit.entries[region] then return end
    region.abTarget = target
    ui.handleKit:Add(region, region, nil, nil, { select = false, clicks = { "LeftButtonUp" } })
end

-- Registers the regions the last paint made (texts' click areas and the
-- recommendation appear on first use).
function Drag.Sync(ui)
    if not ui.handleKit then return end
    for _, tile in ipairs(ui.tiles) do
        Add(ui, tile, "button", "canvas")
        Add(ui, tile.textHit, "key", "key", tile.key)
        Add(ui, tile.nameHit, "name", "name", tile.name)
        Add(ui, tile.countHit, "count", "count", tile.count)
        if tile.cooldownHit then Add(ui, tile.cooldownHit, "cooldown", "cooldown", tile.cooldown:GetCountdownFontString()) end
        if tile.rechargeHit then Add(ui, tile.rechargeHit, "cooldown", "cooldown", tile.chargeCooldown:GetCountdownFontString()) end
    end
    Add(ui, ui.background, "background", "background")
    Add(ui, ui.caps.Left, "LeftEndcap", "LeftEndcap")
    Add(ui, ui.caps.Right, "RightEndcap", "RightEndcap")
    Add(ui, ui.assist, "assist", "assist")
    AddStatic(ui, ui.arrows, "arrows")
    AddStatic(ui, ui.launcherHit, "flyoutArrow")
    if ui.flyout then
        for _, entry in ipairs(ui.flyout.entries) do AddStatic(ui, entry, "flyout") end
    end
end

-- The keyboard follows the selection: arrows move what a drag would move.
function Drag.Focus(ui, handle, region)
    local kit = ui.handleKit
    if not kit then return end
    if handle == "canvas" then region = ui.displayed[1] end
    local target = region and ui.dragRegions[region] and region:IsVisible() and region or nil
    -- Page refreshes show the same selection again: the keyboard stays as it is
    -- (a tab switch decides again whether the selection moves).
    local tab = P.EditorRegistry.Scope(P.EditorRegistry.Module(ID))
    if target == kit:Selected() and ui.focusTab == tab then return end
    ui.focusTab = tab
    kit:Select(target)
end

local function HandleId(ui, region)
    return ui.flyoutTile == region and "flyout" or region.abTarget
end

local function HandleLabel(ui, region)
    local info = Meta.handles[HandleId(ui, region) or ""]
    local part = info and P.EditorRegistry.Module(ID).registry.Part(info.part)
    return part and part.label or nil
end

local function Canonical(ui, region)
    local move = region and region.abMove
    -- canvas moves the whole bar on screen; grouping it with bar-local subparts double-moves them.
    if not (move and move ~= "canvas" and Drag.MoveKeys(move)) then return nil end
    for _, each in ipairs(ui.handleKit.list) do
        if each.abMove == move and each:IsVisible() then return each end
    end
    return region
end

function Drag.Attach(ui)
    ui.dragRegions = {}
    local kit
    ui.arrowBindings = { ownerName = "MSUF_SuiteActionBarPreview_NudgeOwner",
        activeName = "MSUF_SuiteActionBarPreview_ActiveNudgeBox", buttonPrefix = "MSUF_SuiteActionBarPreview_Nudge",
        onClick = function(_, dx, dy) return kit:Arrow(dx, dy) end }
    kit = P.PreviewInteraction.Handles(ui.kit, { owner = ui.host, threshold = 3, pixels = true, keep = true, rekey = true,
        steps = STEPS, bindings = ui.arrowBindings,
        group = P.PreviewGroup.Options(ID, {
            member = function(region) return Canonical(ui, region) end,
            limits = function(region)
                local xKey, yKey = Drag.MoveKeys(region.abMove)
                return Rule(xKey), Rule(yKey)
            end,
            target = function(region) return Target(ui, region) end,
            select = function(region)
                if region then P.ActionBarPreview.Select(ui, HandleId(ui, region), region, true) end
            end,
        }),
        mark = function(region, selected)
            if region:IsVisible() then P.PreviewInteraction.Outline(region, selected) end
        end,
        overlap = {
            label = function(region) return HandleLabel(ui, region) end,
            groupKey = function(region) return HandleId(ui, region) or region end,
            select = function(region) P.ActionBarPreview.Select(ui, HandleId(ui, region), region, true) end,
            hover = function(region, entering)
                local selected = (ui.selection and ui.selection._suitePreviewTarget) or kit:Selected()
                P.PreviewInteraction.Outline(region, (entering or region == selected or kit:Grouped(region)) and region:IsVisible())
            end,
        },
        click = function(region, button, moved)
            if moved or button ~= "LeftButton" then return end
            P.ActionBarPreview.Select(ui, HandleId(ui, region), region, true)
        end,
        drag = function(region, phase, moved) Dragged(ui, region, phase, moved) end })
    ui.handleKit = kit
    -- A hidden preview keeps no drag, selection or keyboard capture.
    ui.host:HookScript("OnHide", function() kit:Release() end)
    Drag.Sync(ui)
    return kit
end

------------------------------------------------------------------ sizes
-- A size the drawn element follows in proportion (text, button, endcap, flyout).
local function Uniform(key)
    local rule = Rule(key)
    if not rule or type(rule.min) ~= "number" or type(rule.max) ~= "number" then return nil end
    local step = rule.step or 1
    local snap
    return { usesAlt = true, mode = "uniform", grow = { .5, .5 }, live = "size",
        read = function()
            -- A grip can start another gesture after the shared switch changes.
            snap = nil
            return tonumber(P.Get(ID, key)) or rule.default
        end,
        clamp = function(value, _, free)
            value = math.floor(value / step + .5) * step
            value = math.max(rule.min, math.min(rule.max, value))
            local look = P.EditorRegistry.Module(ID).rows.LookValue(key)
            if not free and value ~= look and type(look) == "number" and math.abs(value - look) <= step * 2 then
                if snap == nil then snap = P.PreviewSnap.Enabled() end
                if snap then value = look end
            end
            return value, nil, value == rule.min or value == rule.max, value == look
        end,
        text = function(value) return P.Tr("Size %d"):format(value) end,
        -- Through P.Set: a countdown size turns its auto size off (Menu/Bridge.lua).
        write = function(value) if not P.Combat() then return P.Set(ID, key, value) end end }
end

-- The button's bottom edge: its height in percent of the size (rectangle action buttons, bars 1-10).
local function HeightEdge(ui, region, key)
    local rule = Rule(key)
    local eligible = ui and ui.heightEdgeEligible
    if eligible == nil then
        eligible = not P.Get(ID, (key:gsub("HeightPercent$", "RoundButtons")))
            and P.Suite.ActionBarButtonShape(P.Get(ID, "buttonShape"), P.Get(ID, "uiShape")) == "RECTANGLE"
    end
    if not (eligible and Live(key)) then return nil end
    local function Percent(height) return Clamp(rule, height / math.max(1, region:GetWidth()) * 100) end
    return { mode = "wh", axes = "y", grow = { .5, .5 },
        read = function() return nil, region:GetHeight() end,
        clamp = function(a, b)
            local percent = Percent(b)
            return a, region:GetWidth() * percent / 100, percent == rule.min or percent == rule.max, false
        end,
        text = function(_, b) return P.Tr("Height %d%%"):format(Percent(b)) end,
        write = function(_, b) if not P.Combat() then return P.Set(ID, key, Percent(b)) end end }
end

-- The background: its padding around the bar (-1 = the shared padding on that axis).
local function Padding(ui, region)
    local prefix = "bar" .. Adapter.Bar() .. "Background"
    local pad, xKey, yKey = prefix .. "Padding", prefix .. "PaddingX", prefix .. "PaddingY"
    if not (Live(pad) and Live(xKey) and Live(yKey)) then return nil end
    local rule = Rule(xKey)
    local function Pads(a, b)
        local width, height = ui.canvas:GetWidth(), ui.canvas:GetHeight()
        return Clamp(rule, math.max(0, (a - width) / 2)), Clamp(rule, math.max(0, (b - height) / 2))
    end
    local function Effective(key)
        local value = tonumber(P.Get(ID, key)) or -1
        return value < 0 and (tonumber(P.Get(ID, pad)) or 0) or value
    end
    return { mode = "wh", axes = "xy", grow = { .5, .5 },
        read = function() return region:GetWidth(), region:GetHeight() end,
        clamp = function(a, b)
            local px, py = Pads(a, b)
            return ui.canvas:GetWidth() + 2 * px, ui.canvas:GetHeight() + 2 * py, px == rule.max or py == rule.max, false
        end,
        text = function(a, b) return P.Tr("Space %d · %d", true):format(Pads(a, b)) end,
        write = function(a, b)
            if P.Combat() then return false end
            local px, py = Pads(a, b)
            local values = {}
            if px ~= Effective(xKey) then values[xKey] = px end
            if py ~= Effective(yKey) then values[yKey] = py end
            if not next(values) then return false end
            -- Both sides alike: one shared padding again (both axes back to -1 = shared).
            if px == py and px <= Rule(pad).max then values = { [pad] = px, [xKey] = -1, [yKey] = -1 } end
            return P.SetMany(ID, values) ~= false
        end }
end

-- The recommendation ring: the button plus twice the expansion on both axes.
local function Expansion(region)
    local key = "assistExpansion"
    if not Live(key) then return nil end
    local rule = Rule(key)
    local e0, width, height
    -- The live ring changes size during the drag. Keep the button dimensions from mouse-down.
    local function ReadRing()
        local w, h = region:GetWidth(), region:GetHeight()
        e0 = tonumber(P.Get(ID, key)) or 0
        width, height = w - 2 * e0, h - 2 * e0
        return w, h
    end
    local function Pick(a, b)
        local ea, eb = (a - width) / 2, (b - height) / 2
        return Clamp(rule, math.abs(ea - e0) >= math.abs(eb - e0) and ea or eb)
    end
    return { mode = "wh", axes = "xy", grow = { .5, .5 },
        read = ReadRing,
        clamp = function(a, b)
            local e = Pick(a, b)
            return width + 2 * e, height + 2 * e, e == rule.min or e == rule.max, false
        end,
        text = function(a, b) return P.Tr("Expansion %d"):format(Pick(a, b)) end,
        write = function(a, b)
            if P.Combat() then return end
            if not width then ReadRing() end
            return P.Set(ID, key, Pick(a, b))
        end }
end

-- The grips' spec of a selected handle on this tab, or nil (no grips).
function Drag.SizeSpec(ui, handle, region)
    local info = Meta.handles[handle or ""]
    if not (info and region) then return nil end
    if handle == "background" then return Padding(ui, region) end
    if handle == "assist" then return Expansion(region) end
    local key = info.size and not info.size:find("%s") and Expand(info.size)
    local spec = Live(key) and Uniform(key)
    if handle == "button" then
        local edge = HeightEdge(ui, region, Expand(info.height))
        if spec then spec.edges = edge end
        return spec or edge
    end
    return spec
end
