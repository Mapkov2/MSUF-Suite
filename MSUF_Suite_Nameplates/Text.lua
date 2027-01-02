local _, private = ...
local NS, S = private.NS, private.Suite
local IsSecret = NS.IsSecret or function(value) return not S.Public(value) end
local Finite, FiniteColor = S.Finite, NS.NameplateText.FiniteColor
local HasSecret = NS.HasSecretValues
local Style, Kinds = NS.NameplateStyle, NS.NameplateKinds
local originals = setmetatable({}, { __mode = "k" })
local Text = { originals = originals }
private.Text = Text

function Text.Bind(module) Text.module = module end

-- Nameplates are pooled: a region keeps one flat record for all its leases,
-- so a plate cycle allocates nothing (2026-10-02 raid trace). The record:
--   [1..3] native font, [4..7] shadow, [8..9] shadow offset, [10..13] tint.
--   [14] native text height, [15..17] applied font, [18..20] requested font.
--   [21] font revision, [22] restored, [23] font written, [24] scale callback.
--   [25..27] shadow, offset and tint ownership: false = no native saved,
--   1 = saved but untouched, 2 = written and owed back on release.
--   [28..29] applied tint and shadow keys. The original, applied and requested
--   fonts are distinct because the client can round or replace the request.
-- A later font revision can replace the same file path. On release restore
-- only properties the Suite wrote, leaving untouched native values alone.
local Accessible = private.CanAccess
local AccessiblePublic = NS.Client and NS.Client.requiresQuantityTag and private.CanAccessPublic or Accessible

function Text.Invalidate(region, cast)
    if IsSecret(region) or not region then return end
    local original = originals[region]
    if not original or original[22] then return end
    original[29], original[28], original[18] = nil, false, false
    -- ApplyFrameOptions resets the font object on health/name, only the drawn height on cast labels.
    if cast then
        local height = NamePlateSetupOptions.castBarFontHeight
        if Finite(height) then original[14] = height end
        if original[23] and Accessible(region) then
            local path, size, flags = region:GetFont()
            if not IsSecret(path) and not IsSecret(flags) and Finite(size)
                and path == original[15] and flags == original[17] then
                original[16], original[21] = size, false
            end
        end
    else
        local height = NamePlateSetupOptions.healthBarFontHeight
        if Finite(height) then
            original[14] = height
            if original[23] then original[21] = false end
        end
    end
end

function Text.Restore(region)
    if IsSecret(region) then return false end
    local original = originals[region]
    if not original or original[22] then return true end
    if not AccessiblePublic(region) then return false end
    if original[23] then
        local scale = original[24]
        if scale then
            scale(region, original[3])
            -- The scale of this lease only: gone once it ran for its release.
            original[24] = false
        end
        region:SetFont(original[1], original[2], original[3])
        region:SetTextHeight(original[14] or original[2])
        original[23] = false
    end
    if original[25] == 2 then region:SetShadowColor(original[4], original[5], original[6], original[7]) end
    if original[26] == 2 then region:SetShadowOffset(original[8], original[9]) end
    if original[27] == 2 then region:SetTextColor(original[10], original[11], original[12], original[13]) end
    original[25], original[26], original[27] = false, false, false
    -- No applied font: the next Apply is a new lease and reads its natives.
    original[28], original[15], original[18], original[22] = false, false, false, true
    return true
end

-- Text.Apply, snapshot: one snapshot path for a new record, a recycled lease
-- (no applied font) and a font swapped from outside: the font read is the
-- native one, and the shadow color and offset read with it are the region's
-- current ones, compared later instead of written. A withheld value keeps its
-- state: false in a new lease, this lease's earlier native in a running one.
-- Text.Apply, shadow: a shadow captured in the same call is the region's own
-- (the scale and font setters write neither): an equal one is left alone.
-- Without that read (invalidated, withheld, a retried font) it is written,
-- and owed back only where this lease holds the native value.

local function ApplyTint(region, original, color)
    if not color then
        if original[27] == 2 then
            region:SetTextColor(original[10], original[11], original[12], original[13])
        end
        original[27], original[28] = false, false
    elseif original[28] ~= color then
        if original[27] then
            -- A kept native color (invalidated or another tint): the
            -- current color is unknown and is written.
            region:SetTextColor(color.r, color.g, color.b, color.a)
            original[27], original[28] = 2, color
        else
            -- A color read now is compared; a withheld one waits.
            local r, g, b, a = region:GetTextColor()
            if FiniteColor(r, g, b, a) then
                original[10], original[11], original[12], original[13] = r, g, b, a
                if r ~= color.r or g ~= color.g or b ~= color.b or a ~= (color.a or 1) then
                    region:SetTextColor(color.r, color.g, color.b, color.a)
                    original[27] = 2
                else
                    original[27] = 1
                end
                original[28] = color
            end
        end
    end
end

local function ApplyShadowOffset(region, original, style, fontChanged, Finite)
    local held = original[26]
    local x, y
    if fontChanged or not held then
        x, y = region:GetShadowOffset()
        if Finite(x) and Finite(y) then
            original[8], original[9] = x, y
            original[26] = held or 1
        else
            x, y = nil, nil
        end
    end
    local targetX, targetY = 0, 0
    if style.shadow then targetX, targetY = style.shadowX or 1, style.shadowY or -1 end
    if x ~= targetX or y ~= targetY then
        region:SetShadowOffset(targetX, targetY)
        if original[26] then original[26] = 2 end
    end
end

local function ApplyShadow(region, original, style, shadowRead, sr, sg, sb, sa, shadowKey, fontChanged)
    if style.keepShadow then
        if original[25] == 2 then
            region:SetShadowColor(original[4], original[5], original[6], original[7])
            original[25] = 1
        end
        if original[26] == 2 then
            region:SetShadowOffset(original[8], original[9])
            original[26] = 1
        end
        original[29] = shadowKey
        return
    end
    local alpha = style.shadow and (style.shadowAlpha or 1) or 0
    if not shadowRead or sr ~= 0 or sg ~= 0 or sb ~= 0 or sa ~= alpha then
        region:SetShadowColor(0, 0, 0, alpha)
        if original[25] then original[25] = 2 end
    end
    if style.shadow or original[26] then ApplyShadowOffset(region, original, style, fontChanged, Finite) end
    original[29] = shadowKey
end

function Text.Apply(region, style, size, tint, nativeHeight)
    if not style.enabled then
        return Text.Restore(region)
    end
    if not Accessible(region) then return end
    local path, nativeSize, flags = region:GetFont()
    if HasSecret then
        if HasSecret(path, nativeSize, flags) then return end
    elseif IsSecret(path) or IsSecret(nativeSize) or IsSecret(flags) then
        return
    end
    local original = originals[region]
    local fontChanged = not original or not original[15] or path ~= original[15]
        or nativeSize ~= original[16] or flags ~= original[17]
    local shadowRead, sr, sg, sb, sa
    if fontChanged then
        if type(path) ~= "string" or path == "" or type(nativeSize) ~= "number" or nativeSize - nativeSize ~= 0 then return end
        if not original then
            -- Allocate the whole array once. Snapshot directly on first use.
            original = { path, nativeSize, flags or "", 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                false, path, nativeSize, flags, false, false, false, false, false, false, false,
                false, false, false, false, nil }
            originals[region] = original
        else
            original[1], original[2], original[3] = path, nativeSize, flags or ""
            original[15], original[16], original[17] = path, nativeSize, flags
            original[29], original[18], original[22] = nil, false, false
        end
        original[14] = Finite(nativeHeight) and nativeHeight or nil
        sr, sg, sb, sa = region:GetShadowColor()
        if FiniteColor(sr, sg, sb, sa) then
            shadowRead = true
            original[4], original[5], original[6], original[7] = sr, sg, sb, sa
            if not original[25] then original[25] = 1 end
        end
    end
    if tint and (style.color or original[27]) then ApplyTint(region, original, style.color) end
    local face, height, styleFlags = style.font or original[1], size > 0 and size or original[14] or original[2], style.flags or original[3]
    local shadowKey = style.shadowKey or style.shadow
    if original[23] and original[21] ~= S.FontRevision
        or (fontChanged or original[18] ~= face or original[19] ~= height or original[20] ~= styleFlags)
        and (path ~= face or nativeSize ~= height or flags ~= styleFlags) then
        original[23], original[21] = true, S.FontRevision
        local scale = style.fontScale
        if scale then
            scale(region, styleFlags)
            original[24] = scale
        end
        local ok = S.SetFont(region, face, height, styleFlags)
        region:SetTextHeight(height)
        local appliedPath, appliedSize, appliedFlags = region:GetFont()
        original[18] = false
        -- GetFont after SetFont is a new tuple, even if the request was readable.
        local blocked
        if HasSecret then
            blocked = HasSecret(appliedPath, appliedSize, appliedFlags)
        else
            blocked = IsSecret(appliedPath) or IsSecret(appliedSize) or IsSecret(appliedFlags)
        end
        if not blocked and type(appliedSize) == "number" and appliedSize - appliedSize == 0 then
            original[15], original[16], original[17] = appliedPath, appliedSize, appliedFlags
            if ok ~= false and appliedPath == face and math.abs(appliedSize - height) < 0.05 then
                original[18], original[19], original[20] = face, height, styleFlags
            end
        end
    elseif original[29] == shadowKey then
        return true
    end
    ApplyShadow(region, original, style, shadowRead, sr, sg, sb, sa, shadowKey, fontChanged)
    return true
end

local hiddenHealthFonts = setmetatable({}, { __mode = "k" })
local watchedHealth = setmetatable({}, { __mode = "k" })

local function PaintHealthFonts(health, style)
    local size = style.healthSize
    local height = NamePlateSetupOptions.healthBarFontHeight
    local center = Text.Apply(health.Text, style, size, true, height)
    local left = Text.Apply(health.LeftText, style, size, true, height)
    local right = Text.Apply(health.RightText, style, size, true, height)
    return center and left and right
end

local function OnHealthShown(health)
    if IsSecret(health) or not health then return end
    local style = hiddenHealthFonts[health]
    if not style or not Accessible(health) then return end
    if PaintHealthFonts(health, style) then hiddenHealthFonts[health] = nil end
end

function Text.ApplyHealth(health, style, namesOnly)
    -- Native SetShowOnlyName hides the entire health bar on both clients.
    -- Keep the requested style for its next OnShow in the same unit lease.
    if style.enabled and S.Public(namesOnly) and namesOnly == true then
        hiddenHealthFonts[health] = style
        if not watchedHealth[health] then
            NS.Safety.HookScript(health, "OnShow", OnHealthShown)
            watchedHealth[health] = true
        end
        return
    end
    hiddenHealthFonts[health] = nil
    PaintHealthFonts(health, style)
end

function Text.CancelHealth(health)
    if S.Public(health) and health then hiddenHealthFonts[health] = nil end
end

function Text.RestoreHealth(health)
    if IsSecret(health) or not health then return end
    hiddenHealthFonts[health] = nil
    if not Accessible(health) then return end
    Text.Restore(health.Text)
    Text.Restore(health.LeftText)
    Text.Restore(health.RightText)
end

-- Blizzard keeps these labels on its pooled castbar, including while it is
-- hidden. Bind the style on acquire and paint it only when a cast is shown.
local castFonts = setmetatable({}, { __mode = "k" })
local watchedCasts = setmetatable({}, { __mode = "k" })
local PAINTED = 2

local function PaintCastFonts(cast, style)
    watchedCasts[cast] = PAINTED
    local height = NamePlateSetupOptions.castBarFontHeight
    Text.Apply(cast.Text, style.spell or style, style.size, true, height)
    Text.Apply(cast.CastTargetNameText, style.target or style, style.size, true, height)
end

local function OnCastShown(cast)
    if IsSecret(cast) or not cast then return end
    local style = castFonts[cast]
    if style and AccessiblePublic(cast) then PaintCastFonts(cast, style) end
end

function Text.RestoreCast(cast)
    if IsSecret(cast) or not cast or not watchedCasts[cast] then return end
    castFonts[cast] = nil
    if watchedCasts[cast] ~= PAINTED then return end
    if not AccessiblePublic(cast) then return end
    -- Either label can be inaccessible independently. Keep the pending restore
    -- until both are released, but never block one label on the other.
    local spell = Text.Restore(cast.Text)
    local target = Text.Restore(cast.CastTargetNameText)
    if spell and target then watchedCasts[cast] = true end
end

function Text.ApplyCast(cast, style)
    if not style.enabled then
        Text.RestoreCast(cast)
        return
    end
    if not Accessible(cast) then return end
    castFonts[cast] = style
    if not watchedCasts[cast] then
        cast:HookScript("OnShow", OnCastShown)
        watchedCasts[cast] = true
    end
    local shown = cast:IsShown()
    if not S.Public(shown) or shown then PaintCastFonts(cast, style) end
end

-- Copy only at style compilation, never on a cast update. The spell, target and timer can each have a different tint.
local function WithColor(style, color)
    if color == style.color then return style end
    local copy = {}
    for key, value in pairs(style) do copy[key] = value end
    copy.color = color
    return copy
end

local function CastStyles(view, side, shared, castStyle)
    local prefix = side .. "Cast"
    local style = NS.NameplateText.FontStyle(view, prefix, shared)
    local tint = NS.NameplateText.Tint
    local spell = tint(view, prefix .. "Text", style.color)
    if not view[prefix .. "TextColorEnabled"] and style.enabled and not style.keepShadow
        and castStyle and castStyle.textR and castStyle.textG and castStyle.textB then
        spell = { r = castStyle.textR, g = castStyle.textG, b = castStyle.textB, a = castStyle.textA }
    end
    local size = view[prefix .. "TimeSize"] or 0
    local timer = tint(view, prefix .. "Time", style.color)
    if size > 0 then
        local timeStyle = {}
        if style.enabled then
            for key, value in pairs(style) do timeStyle[key] = value end
        else
            timeStyle.enabled, timeStyle.flags = true, "OUTLINE"
        end
        timeStyle.size = Style.ScaleFontSize(size, view, Style.ClassicNativePlate(view.nativeStyle), 10)
        timeStyle.color, style.time = timer, timeStyle
    else
        style.time = WithColor(style, timer)
    end
    if spell ~= style.color then style.spell = WithColor(style, spell) end
    local target = tint(view, prefix .. "Target", style.color)
    if target ~= style.color then style.target = WithColor(style, target) end
    return style
end

-- Additional labels are Suite-owned and keep their original font and shadow until explicitly styled.
local function LabelStyle(face, scale, flags, rendering, shadow, opacity, distance)
    local on = shadow and rendering ~= NS.FontRendering.SLUG
    return { enabled = true, font = face or S.GlobalFontPath(), fontScale = scale, flags = S.FontFlags(flags, rendering),
        shadow = on, shadowAlpha = opacity / 100,
        shadowX = distance, shadowY = -distance, shadowKey = on and opacity * 10 + distance }
end

function Text.Label(label, scope, size)
    local style = Text.styles[scope].labels
    if not style then
        if label._suiteLabelStyle then
            label._suiteLabelStyle = nil
            Text.Restore(label)
        end
        return false
    end
    if label._suiteLabelStyle ~= style or label._suiteLabelSize ~= size or label._suiteLabelRev ~= S.FontRevision then
        if Text.Apply(label, style, size or 0) then
            label._suiteLabelStyle, label._suiteLabelSize, label._suiteLabelRev = style, size, S.FontRevision
        end
    end
    return true
end

-- Every plate type has its own styles: styles[type] for the name and health text, styles[type .. "Cast"] for the
-- castbar. Text.sharedBy[type] holds MSUF's shared typography of the type. castStyles is the castbar style by type.
function Text.Configure(_, castStyles)
    local result, sharedBy, healthStyles = {}, {}, Text.healthStyles or {}
    for _, scope in ipairs(Kinds.List) do
        local view, side = Kinds.Views[scope], Kinds.Side[scope]
        local shared = NS.NameplateText.Shared(view)
        sharedBy[scope] = shared
        local main = NS.NameplateText.FontStyle(view, side, shared)
        result[scope] = main
        healthStyles[scope] = NS.NameplateText.HealthStyle(view, side, shared, main)
        result[scope .. "Cast"] = CastStyles(view, side, shared, castStyles and castStyles[scope])
        main.levelColor = NS.NameplateText.Tint(view, side .. "LevelText")
        if view.labelTextEnabled then
            main.labels = LabelStyle(shared and shared.font or main.font, main.fontScale, NS.PrefixedTextArgs(view, "labelText"))
        end
    end
    Text.sharedBy = sharedBy
    Text.styles, Text.healthStyles = result, healthStyles
end
