local _, NS = ...
local Kit, Public, HasMethod = NS.AdapterKit, NS.Safety.Public, NS.Safety.HasMethod

-- Blizzard's FadingFrame rewrites text heights while animating. Region
-- scales persist through that pulse and through SetUpDisplay's new points.
-- Keep the original values outside the widgets and release only our writes.
local Read = NS.Safety.Read
local function SizeProperty(alert, key, region, getter, setter, value)
    local sizes = alert.sizes
    local entry = sizes and sizes[key]
    if not value and not entry then return end
    -- A slider tick or a color change must not rewrite unrelated geometry.
    if value and entry and entry.region == region and entry.applied == value then return end
    if not Kit.CanPaint(region) or not HasMethod(region, setter) then return end
    local current = Read(region, getter)
    if type(current) ~= "number" then return end
    if entry and (entry.region ~= region or math.abs(current - entry.applied) > .001) then
        sizes[key], entry = nil, nil
    end
    if not value then
        if entry then
            region[setter](region, entry.original)
            sizes[key] = nil
        end
    elseif math.abs(current - value) > .001 then
        if not entry then
            if not sizes then sizes = {} alert.sizes = sizes end
            entry = { region = region, original = current }
            sizes[key] = entry
        end
        entry.applied = value
        region[setter](region, value)
    end
end

-- Blizzard replaces the points on the icon, name and TimeLeft when a
-- new alert arrives. The two strings inside TimeLeft have static LEFT
-- anchors, so align those once, without reading any combat text or width.
local function ShiftLine(alert, key, region, relative, side, x, y)
    local saved = alert[key]
    if not relative and not saved then return end
    if saved and relative and saved.relative == relative and saved.y == y then return end
    if not Kit.CanPaint(region) or not NS.SuiteCore().Safety.CanAnchor(region)
        or Read(region, "GetNumPoints") ~= 1 then return end
    local point, parent, edge, dx, dy = NS.Safety.Call(region, "GetPoint", 1)
    if not Public(point) or not Public(parent) or not Public(edge) or not Public(dx) or not Public(dy)
        or point ~= "LEFT" or type(dx) ~= "number" or type(dy) ~= "number" then return end
    if saved and (saved.region ~= region or parent ~= saved.relative or edge ~= side
        or math.abs(dx - x) > .001 or math.abs(dy - saved.y) > .001) then
        alert[key] = nil
        return
    end
    if relative then
        if not saved then
            saved = { region = region, parent = parent, edge = edge, x = dx, originalY = dy }
            alert[key] = saved
        end
        saved.relative, saved.y = relative, y
        region:ClearAllPoints()
        region:SetPoint("LEFT", relative, side, x, y)
    elseif saved then
        region:ClearAllPoints()
        region:SetPoint("LEFT", saved.parent, saved.edge, saved.x, saved.originalY)
        alert[key] = nil
    end
end

function NS.SizeControlAlert(alert, root, settings, changedKey)
    local base = NS.Defaults.controlAlert
    local label = settings.fontSize / base.fontSize
    local timer = settings.countdownSize / base.countdownSize
    if label == 1 and timer == 1 and settings.iconSize == base.iconSize and not alert.sizes
        and not alert.numberPoint and not alert.secondsPoint then return end
    local field = NS.SuiteCore().Safety.Field
    local icon = field(root, "Icon")
    -- Center offsets are in the region's own units. Move the icon with
    -- the label but keep its rendered diameter independent of it.
    local scale = math.max(1, label)
    local size = settings.iconSize / scale
    if size == base.iconSize then size = nil end
    SizeProperty(alert, "icon", icon, "GetScale", "SetScale", scale ~= 1 and scale)
    SizeProperty(alert, "width", icon, "GetWidth", "SetWidth", size)
    SizeProperty(alert, "height", icon, "GetHeight", "SetHeight", size)
    if changedKey == "iconSize" then
        if alert.sizes and not next(alert.sizes) then alert.sizes = nil end
        return
    end
    local name, clock = field(root, "AbilityName"), field(root, "TimeLeft")
    SizeProperty(alert, "label", name, "GetScale", "SetScale", label ~= 1 and label)
    SizeProperty(alert, "timer", clock, "GetScale", "SetScale", timer ~= 1 and timer)
    if label ~= timer or alert.numberPoint or alert.secondsPoint then
        local number, seconds = field(clock, "NumberText"), field(clock, "SecondsText")
        -- Blizzard places the name 11 units above center, the timer 12 below.
        -- The new vertical offset is expressed in the timer's local units.
        local align = label ~= timer and Kit.CanPaint(name) and Kit.CanPaint(number)
        ShiftLine(alert, "numberPoint", number, align and name, "LEFT", 0, -12 - 11 * label / timer)
        ShiftLine(alert, "secondsPoint", seconds, align and alert.numberPoint and number, "RIGHT", 6, 0)
    end
    if alert.sizes and not next(alert.sizes) then alert.sizes = nil end
end
