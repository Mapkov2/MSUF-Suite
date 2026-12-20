local _, NS = ...
local AdapterKit, Safety = NS.AdapterKit, NS.Safety
local CanPaint, Field, ColorMatches, COLOR_OWN = AdapterKit.CanPaint, Safety.Field, Safety.ColorMatches, Safety.COLOR_OWN

-- The editor can inspect the roles already held by active adapters without
-- enumerating Blizzard frames or retaining a released adapter.
AdapterKit.textColorSets = AdapterKit.WeakSet()
local owners = setmetatable({}, { __mode = "kv" })
AdapterKit.textOwners = owners
function AdapterKit.NewTextColors()
    local colors = {
        originals = AdapterKit.WeakSet(),
        roles = AdapterKit.WeakSet(),
        installed = AdapterKit.WeakSet(),
    }
    AdapterKit.textColorSets[colors] = true
    return colors
end

local function InstallTextColor(colors, fontObject, role)
    local installed = colors.installed[fontObject]
    if not installed then
        installed = {}
        colors.installed[fontObject] = installed
    end
    installed[1], installed[2], installed[3], installed[4] = NS.Theme.GetColor(role)
    installed[4] = installed[4] or 1
    fontObject:SetTextColor(installed[1], installed[2], installed[3], installed[4])
end

-- An unreadable native color is stored as missing and never restored.
local function CaptureOriginal(colors, fontObject, r, g, b, a)
    local original = colors.originals[fontObject]
    if not original then
        if r then colors.originals[fontObject] = { r, g, b, a } end
    elseif r then
        original[1], original[2], original[3], original[4] = r, g, b, a
    else
        original[1] = nil
    end
end

local function HasOriginal(colors, fontObject)
    local original = colors.originals[fontObject]
    return original ~= nil and original[1] ~= nil
end

function AdapterKit.SetTextColor(colors, fontObject, role, recapture)
    if not CanPaint(fontObject) or type((Field(fontObject, "SetTextColor"))) ~= "function" then
        return false
    end
    local r, g, b, a = Safety.ReadColor(fontObject, "GetTextColor")
    -- A specialized adapter can claim a label after the window pass.
    -- Transfer the real native color so disable never restores a theme tint.
    local prior = owners[fontObject]
    if prior and prior.role == "text" then
        if r and ColorMatches(prior.applied, r, g, b, a, COLOR_OWN) then r, g, b, a = unpack(prior.original) end
        NS.BlizzardYellow.directStates[fontObject] = nil
    end
    owners[fontObject] = colors
    if not colors.roles[fontObject] or not HasOriginal(colors, fontObject) then
        CaptureOriginal(colors, fontObject, r, g, b, a)
    elseif recapture and r and not ColorMatches(colors.installed[fontObject], r, g, b, a, COLOR_OWN) then
        CaptureOriginal(colors, fontObject, r, g, b, a)
    end
    colors.roles[fontObject] = role
    InstallTextColor(colors, fontObject, role)
    return true
end

-- True while fontObject is themed by this set and still shows its color.
function AdapterKit.ShowsTextColor(colors, fontObject, r, g, b, a)
    return colors.roles[fontObject] ~= nil
        and ColorMatches(colors.installed[fontObject], r, g, b, a, COLOR_OWN)
end

-- Forgets fontObject without touching it: Blizzard has since painted a color
-- of its own, which stays and is not restored on disable.
function AdapterKit.ForgetTextColor(colors, fontObject)
    if owners[fontObject] == colors then owners[fontObject] = nil end
    colors.roles[fontObject] = nil
end

function AdapterKit.RefreshTextColors(colors)
    for fontObject, role in pairs(colors.roles) do
        InstallTextColor(colors, fontObject, role)
    end
end

function AdapterKit.RestoreTextColors(colors)
    for fontObject in pairs(colors.roles) do
        if owners[fontObject] == colors then owners[fontObject] = nil end
        local original = colors.originals[fontObject]
        local r, g, b, a = Safety.ReadColor(fontObject, "GetTextColor")
        if HasOriginal(colors, fontObject)
            and ColorMatches(colors.installed[fontObject], r, g, b, a, COLOR_OWN) then
            fontObject:SetTextColor(original[1], original[2], original[3], original[4])
        end
    end
    colors.originals = AdapterKit.WeakSet()
    colors.roles = AdapterKit.WeakSet()
    colors.installed = AdapterKit.WeakSet()
end
