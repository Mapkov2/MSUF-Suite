local _, P = ...
local ID = "nameplates"
local Tr = P.Tr
local Text, Auras, Style = P.Suite.NameplateText, P.Suite.NameplateAuraDisplay, P.Suite.NameplateStyle
local Size = {}
P.NameplatesSize = Size

local function Clamp(value, low, high) return math.max(low, math.min(high, value)) end

-- Every plate type has its own settings: Stored(scope, name) is the key of a setting on that type (a setting
-- all types share keeps its name; nil where the type has none).
local function Stored(scope, name) return P.NameplatesRegistry.Stored(scope, name) end

local function FontKey(side, scope, name, enableName)
    if not P.Get(ID, side) then return end
    local key = Stored(scope, name)
    if P.NameplateFonts.UsesSharedFont(scope) then return Stored(scope, Text.SizeOverrides[name] or name), nil, "Font" end
    if key and P.Get(ID, Stored(scope, enableName)) then return key, nil, "Font" end
end

-- Size controls describe the settings that resize each live region. The plate type of a sample owns them.
function Size.HealthScope(ui, side)
    return ui and ui.scope or side
end

-- Handles whose size key is fixed (the new samples, the proxies); Stored maps the enemy keys to the sample's type.
local FIXED_KEYS = {
    ["enemy.focusMarker"] = { "enemyFocusMarkerSize", nil, "Size" },
    ["enemy.classResource"] = { "enemyTargetClassResourceWidth", "enemyTargetClassResourceHeight", "W", "H" },
    ["friendly.classResource"] = { "enemyTargetClassResourceWidth", "enemyTargetClassResourceHeight", "W", "H" },
    ["enemy.pvpMarker"] = { "enemyNameplateMarkerSize", nil, "Size" },
    ["friendly.pvpMarker"] = { "enemyNameplateMarkerSize", nil, "Size" },
}

local function PowerKeys(scope)
    if P.Get(ID, Stored(scope, "enemyPowerDetached")) then
        return Stored(scope, "enemyPowerDetachedWidth"), Stored(scope, "enemyPowerDetachedHeight"), "W", "H"
    end
    return Stored(scope, "enemyPowerWidth"), Stored(scope, "enemyPowerHeight"), "W", "H"
end

local function CastKeys(scope, prefix, element)
    local function Own(suffix) return Stored(scope, prefix .. suffix) end
    if element == "Cast" then
        local mode, height = P.Get(ID, Own("CastWidthMode")), Own("CastHeight")
        if mode == 3 then return Own("CastManualWidth"), height, "W", "H" end
        if mode == 2 then return height, nil, "H" end
        return Own("CastWidthDelta"), height, "W", "H"
    end
    return Own("CastIconSize"), nil, "Size"
end

-- A custom aura group, a native aura row or the duration bar and texts of a group.
local function AuraKeys(handle, id, scope, prefix, element)
    local barScope, barGroup = Auras.Element(id:match("^(%a+%.%a-)DurationBar$"))
    if barGroup then return Stored(scope, Auras.Prefix(barScope, barGroup) .. "DurationBarHeight"), nil, "H" end
    local group = id:match("^(%a+%.%a-)Time$") or id:match("^(%a+%.%a-)Stack$")
    if group and handle._npSettingKey and Auras.Element(group) then
        return Stored(scope, handle._npSettingKey), nil, "Font"
    end
    local auraScope, auraContainer = Auras.Element(id)
    if auraContainer then
        -- The icon size (the corner grips) and its height in percent (the exact field).
        local key = Auras.Prefix(auraScope, auraContainer)
        local height = Stored(scope, key .. "HeightPercent")
        return Stored(scope, key .. "Size"), height and P.catalog[ID].rules[height] and height or nil, "Size", "H%"
    end
    local native = Auras.NativeElement(element)
    if native and Auras.Scope(prefix) then
        return Stored(scope, Auras.Prefix(Auras.Scope(prefix), native) .. "Scale"), nil, "Size %"
    end
end

function Size.Keys(handle)
    local id = handle and handle._key
    if not id then return end
    local prefix, element = id:match("^(%a+)%.(%a+)$")
    local scope = handle._npScope or prefix
    if not scope or P.NameplatesPreviewState.Setting(scope, "look") == 2 then return end
    if element == "Health" then
        return scope .. "HealthWidthDelta", scope .. "HealthHeightDelta", "W", "H"
    end
    if id == "enemy.Power" then return PowerKeys(scope) end
    local fixed = FIXED_KEYS[id]
    if fixed then return Stored(scope, fixed[1]), fixed[2] and Stored(scope, fixed[2]), fixed[3], fixed[4] end
    local first, second, labelX, labelY = AuraKeys(handle, id, scope, prefix, element)
    if first or second then return first, second, labelX, labelY end
    if id:match("%.identity$") then return id:match("^(%a+)") .. "IdentityIconSize", nil, "Size" end
    if id:match("%.target$") or id:match("%.targetRight$") or id:match("%.targetPair$") then
        if P.NameplatesPreviewState.Setting(scope, "enemyTargetLockRatio") == false then
            return Stored(scope, "enemyTargetMarkerSize"), Stored(scope, "enemyTargetHeight"), "W", "H"
        end
        return Stored(scope, "enemyTargetMarkerSize"), nil, "Size"
    end
    if id:match("^[a-z]+%.elite$") or id:match("^[a-z]+%.quest$") then
        return Stored(scope, prefix .. (element == "elite" and "Elite" or "Quest") .. "MarkerSize"), nil, "Size"
    end
    if not prefix then return end
    if element:match("^ExtraText") then return scope .. element .. "Size", nil, "Font" end
    if element == "RaidIcon" then return Stored(scope, prefix .. "RaidIconSize"), nil, "Size" end
    if Style.StatusByKey[element] then
        return Stored(scope, prefix .. element .. "Size"), nil, "Size"
    end
    if P.Get(ID, prefix) and P.Get(ID, "enemyCastEnabled") ~= 3 and (element == "Cast" or element == "CastIcon") then
        return CastKeys(scope, prefix, element)
    end
    if element == "PowerText" and prefix == "enemy" then return Stored(scope, "enemyPowerTextSize"), nil, "Font" end
    if element == "Name" then return FontKey(prefix, scope, prefix .. "NameSize", prefix .. "TextEnabled") end
    if element == "Level" and handle._npLevelMode == "number" then
        return Stored(scope, prefix .. "LevelSize"), nil, "Font"
    end
    if element == "HealthText" then return FontKey(prefix, scope, prefix .. "HealthTextSize", prefix .. "TextEnabled") end
    if element == "CastTime" then return Stored(scope, prefix .. "CastTimeSize"), nil, "Font" end
    if element == "CastText" or element == "CastTarget" then
        return FontKey(prefix, scope, prefix .. "CastSize", prefix .. "CastTextEnabled")
    end
end

local function IsWidthDelta(key)
    return key:match("PowerWidth$") ~= nil or key:match("WidthDelta$") ~= nil
end

-- Fields display whole pixels. A grip still works in the sample's actual coordinates.
local function Native(size, field)
    if field then return math.floor((size or 0) + .5) end
    return size or 0
end

function Size.Value(handle, key, field)
    local value = P.Get(ID, key)
    if value == 0 and key:match("SizeOverride$") then
        local settings = P.NameplateFonts.Settings(P.NameplatesRegistry.ScopeOf(key))
        return Text.ResolveSize(P.S.Config(ID), key:sub(1, -9), Text.Shared(settings))
    end
    if IsWidthDelta(key) then return Native(handle._npNativeWidth, field) + value end
    if key:match("PowerDetachedWidth$") and value == 0 then return handle:GetWidth() end
    if value == 0 and (key:match("CastHeight$") or key:match("CastIconSize$")) then
        return handle:GetHeight()
    end
    if key:match("HealthHeightDelta$") then return Native(handle._npNativeHeight, field) + value end
    return value
end

-- The drawn size of a value that stores 0 for "inherit" (Blizzard's font,
-- the global aura text size): the resize grips and the field's -/+ start
-- from what the preview shows.
local AURA_TEXT_DEFAULT = { Time = "enemyAuraTimeSize", Stack = "enemyAuraStackSize" }

-- The aura text size a custom group's own size (0) falls back to: the one of its plate type.
local function SharedAuraSize(key, part)
    local registry = P.NameplatesRegistry
    local scope = registry.ScopeOf(key)
    local shared = scope and registry.Stored(scope, AURA_TEXT_DEFAULT[part])
    if shared and shared ~= key then return P.Get(ID, shared) end
end
local function DrawnFont(handle)
    for _, region in ipairs({ handle:GetRegions() }) do
        if region.GetFont and region:IsObjectType("FontString") then
            local _, size = region:GetFont()
            if tonumber(size) and size > 0 then return size end
        end
    end
end

local function DrawnSize(handle)
    for _, child in ipairs({ handle:GetChildren() }) do
        local size = DrawnFont(child)
        if size then return size end
    end
    return DrawnFont(handle) or handle:GetHeight()
end

-- The type's own nameplate size scales these texts: the setting is not the size drawn.
local PLATE_TEXTS = { "NameSize$", "HealthTextSize$", "CastSize$", "CastTimeSize$", "LevelSize$" }
local function PlateText(key)
    for _, pattern in ipairs(PLATE_TEXTS) do if key:find(pattern) then return true end end
end

local function PlateTextSize(handle, key)
    local view = P.NameplatesPreviewState.View(P.NameplatesRegistry.ScopeOf(key))
    local classic = Style.ClassicNativePlate(view.nativeStyle)
    -- SetTextHeight draws the level number: its font does not tell the size.
    local own = key:find("LevelSize$") and Style.HasPlateSize(view)
    return Style.UnscaledFontSize(own and Style.ScaleFontSize(0, view, classic, 10) or DrawnSize(handle), view, classic)
end

function Size.Resolved(handle, key)
    local value = Size.Value(handle, key)
    if value ~= 0 then return value end
    if PlateText(key) then return PlateTextSize(handle, key) end
    local part = key:match("(%u%l+)Size$")
    local inherited = AURA_TEXT_DEFAULT[part] and SharedAuraSize(key, part)
    if tonumber(inherited) and inherited > 0 then return inherited end
    return DrawnSize(handle)
end

-- The stored value of a drawn size (and back): width/height deltas are the
-- change from Blizzard's native bar.
function Size.Stored(handle, key, value, field)
    if IsWidthDelta(key) then return value - Native(handle._npNativeWidth, field) end
    if key:match("HealthHeightDelta$") then return value - Native(handle._npNativeHeight, field) end
    return value
end

function Size.Absolute(handle, key, stored, field)
    if IsWidthDelta(key) then return stored + Native(handle._npNativeWidth, field) end
    if key:match("HealthHeightDelta$") then return stored + Native(handle._npNativeHeight, field) end
    return stored
end

-- A drawn size rounded to the setting's step and clamped to its range, as
-- the stored value. A grip gesture never drags a size that stores 0 for
-- "inherit" back to 0; a typed or stepped 0 keeps its meaning (inherit).
function Size.Snap(handle, key, value, gesture)
    local rule = P.catalog[ID].rules[key]
    if not rule or type(value) ~= "number" or value ~= value then return nil end
    local step = rule.step or 1
    local low = rule.min
    if gesture and low <= 0 and not IsWidthDelta(key) and not key:match("Delta$") then low = step end
    local stored = math.floor(Size.Stored(handle, key, value, not gesture) / step + 0.5) * step
    local clamped = Clamp(stored, low, rule.max)
    return clamped, clamped ~= stored or clamped == low or clamped == rule.max
end

-- Several sizes in one write (one history step), drawn sizes in. gesture:
-- the write ends a grip drag (see Size.Snap).
function Size.WriteMany(ui, handle, sizes, gesture)
    if P.Combat() or not handle or not handle:IsShown() then return false end
    local values, any = {}, false
    for key, value in pairs(sizes) do
        local stored = Size.Snap(handle, key, value, gesture)
        if stored == nil then return false end
        values[key], any = stored, true
    end
    if not any then return false end
    local ok = P.SetMany(ID, values)
    ui:Paint()
    return ok ~= false
end

function Size.Write(ui, handle, key, value)
    return Size.WriteMany(ui, handle, { [key] = value })
end

local LABELS = { W = "Width", H = "Height", ["H%"] = "Height", ["Size %"] = "Size",
    Size = "Size", Font = "Font size" }

local function SizeField(ui, bar, key, label)
    local rule = P.catalog[ID].rules[key]
    local body = ui.body
    local field = bar.fields[key]
    if not field then
        local percent = label == "H%" or label == "Size %"
        local unit = percent and P.PreviewFields.PERCENT or nil
        local data = P.PreviewFields.Rule(ID, key, { label = Tr(LABELS[label] or rule.label), unit = unit,
            get = function()
                local handle = body._selectedHandle
                return handle and Size.Value(handle, key, true) or P.Get(ID, key)
            end,
            set = function(value) return Size.Write(ui, body._selectedHandle, key, value) end,
            enabled = function()
                local handle = body._selectedHandle
                return handle ~= nil and ui:CanMoveHandle(handle)
            end })
        local reset = data.reset
        data.reset = function()
            local changed = reset()
            ui:Paint()
            return changed
        end
        if rule.min == 0 and not IsWidthDelta(key) and (key:match("Size$") or key:match("SizeOverride$")
            or key:match("CastHeight$") or key:match("PowerDetachedWidth$")) then
            data.auto = function()
                if body._selectedHandle and P.Get(ID, key) == 0 then return Size.Resolved(body._selectedHandle, key) end
            end
        end
        field = bar:Field(key, data)
    end
    -- Health/castbar delta settings display absolute sizes, including the limits of the current native plate.
    local handle = body._selectedHandle
    field.data.min, field.data.max = Size.Absolute(handle, key, rule.min, true), Size.Absolute(handle, key, rule.max, true)
end

function Size.Build(ui, selection, body)
    P.PreviewInteraction.DropOpenSettings(selection, nil, "Reset position")
    if selection.resetButton then selection.resetButton:Hide() end -- older hosts always create it
    local bar = P.PreviewFields.New(ui.ctx, body, { columns = P.PreviewFields.Columns, indent = 8 })
    ui.sizeBar = bar
    if ui.mod.spec.homes then
        local reset = P.PreviewCanvas.FitToolbarButton(P.T.Button(selection, "Reset size", 92, 22))
        reset:SetPoint("TOPRIGHT", selection, "TOPRIGHT", -8, -3)
        reset:SetScript("OnClick", function()
            local handle = body._selectedHandle
            local width, height = Size.Keys(handle)
            if P.Combat() or not height or not width:match("HealthWidthDelta$") or not ui:CanMoveHandle(handle) then return end
            P.ResetRules(ID, nil, nil, { width, height })
            ui:Paint()
        end)
        bar.resetSize = reset
    end
    local lastHandle, lastFirst, lastSecond, lastWidth, nativeWidth, nativeHeight
    function ui:RefreshSizeSelection()
        if not selection:IsShown() then
            lastWidth = nil
            bar:Hide()
            return
        end
        local handle = body._selectedHandle
        local first, second, firstLabel, secondLabel = Size.Keys(handle)
        if bar.resetSize then
            local health = first and first:match("HealthWidthDelta$") ~= nil
            bar.resetSize:SetShown(health == true)
            if health and selection.label then P.SetTranslatedText(selection.label, Tr("Size")) end
        end
        local width = selection:GetWidth()
        if width < 1 then width = ui.layoutWidth or 420 end
        if handle == lastHandle and first == lastFirst and second == lastSecond and width == lastWidth then
            if not handle or nativeWidth == handle._npNativeWidth and nativeHeight == handle._npNativeHeight then return end
        end
        nativeWidth, nativeHeight = handle and handle._npNativeWidth, handle and handle._npNativeHeight
        lastHandle, lastFirst, lastSecond, lastWidth = handle, first, second, width
        local keys = {}
        if first then SizeField(ui, bar, first, firstLabel) keys[#keys + 1] = first end
        if second then SizeField(ui, bar, second, secondLabel) keys[#keys + 1] = second end
        bar:ShowFields(keys, width)
    end
    local function Refresh() ui:RefreshSizeSelection() end
    selection:HookScript("OnSizeChanged", Refresh)
    selection:HookScript("OnHide", Refresh)
    selection:HookScript("OnShow", Refresh)
    ui:RefreshSizeSelection()
end
