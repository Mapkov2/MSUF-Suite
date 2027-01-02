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
--   [1..3] native font, [4..7] native shadow color, [8..9] native shadow
--   offset, [10..13] native text color.
--   shadowState, offsetState, colorState: false = this lease holds no native
--   value (not read, withheld), 1 = native held and never written by the
--   Suite, 2 = native held and written: the release owes it back. A slot of
--   an earlier lease is never read, its state went false on that release.
--   fontSet, fontScale: the font this lease wrote and the scale it ran.
--   fontRevision: S.FontRevision at that write; a file that loaded since is
--   written again under the same path.
--   A value the Suite never wrote is still Blizzard's and is not written back
--   (2026-11-16 trace: 150 restore font/shadow pairs and 125 tints per 25 plates).
local Accessible = private.CanAccess

function Text.Invalidate(region, cast)
    if IsSecret(region) or not region then return end
    local original = originals[region]
    if not original or original.restored then return end
    original.appliedShadow, original.appliedColor, original.reqFace = nil, false, false
    -- ApplyFrameOptions resets the font object on health/name, only the drawn height on cast labels.
    if cast then
        local height = NamePlateSetupOptions.castBarFontHeight
        if Finite(height) then original.nativeHeight = height end
        if original.fontSet and Accessible(region) then
            local path, size, flags = region:GetFont()
            if not IsSecret(path) and not IsSecret(flags) and Finite(size)
                and path == original.appliedPath and flags == original.appliedFlags then
                original.appliedSize, original.fontRevision = size, false
            end
        end
    else
        local height = NamePlateSetupOptions.healthBarFontHeight
        if Finite(height) then
            original.nativeHeight = height
            if original.fontSet then original.fontRevision = false end
        end
    end
end

function Text.Restore(region)
    if not Accessible(region) then return end
    local original = originals[region]
    if not original or original.restored then return end
    if original.fontSet then
        local scale = original.fontScale
        if scale then
            scale(region, original[3])
            -- The scale of this lease only: gone once it ran for its release.
            original.fontScale = false
        end
        region:SetFont(original[1], original[2], original[3])
        region:SetTextHeight(original.nativeHeight or original[2])
        original.fontSet = false
    end
    if original.shadowState == 2 then region:SetShadowColor(original[4], original[5], original[6], original[7]) end
    if original.offsetState == 2 then region:SetShadowOffset(original[8], original[9]) end
    if original.colorState == 2 then region:SetTextColor(original[10], original[11], original[12], original[13]) end
    original.shadowState, original.offsetState, original.colorState = false, false, false
    -- No applied font: the next Apply is a new lease and reads its natives.
    original.appliedColor, original.appliedPath, original.reqFace, original.restored = false, false, false, true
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
        if original.colorState == 2 then
            region:SetTextColor(original[10], original[11], original[12], original[13])
        end
        original.colorState, original.appliedColor = false, false
    elseif original.appliedColor ~= color then
        if original.colorState then
            -- A kept native color (invalidated or another tint): the
            -- current color is unknown and is written.
            region:SetTextColor(color.r, color.g, color.b, color.a)
            original.colorState, original.appliedColor = 2, color
        else
            -- A color read now is compared; a withheld one waits.
            local r, g, b, a = region:GetTextColor()
            if FiniteColor(r, g, b, a) then
                original[10], original[11], original[12], original[13] = r, g, b, a
                if r ~= color.r or g ~= color.g or b ~= color.b or a ~= (color.a or 1) then
                    region:SetTextColor(color.r, color.g, color.b, color.a)
                    original.colorState = 2
                else
                    original.colorState = 1
                end
                original.appliedColor = color
            end
        end
    end
end

local function ApplyShadowOffset(region, original, style, fontChanged, Finite)
    local held = original.offsetState
    local x, y
    if fontChanged or not held then
        x, y = region:GetShadowOffset()
        if Finite(x) and Finite(y) then
            original[8], original[9] = x, y
            original.offsetState = held or 1
        else
            x, y = nil, nil
        end
    end
    local targetX, targetY = 0, 0
    if style.shadow then targetX, targetY = style.shadowX or 1, style.shadowY or -1 end
    if x ~= targetX or y ~= targetY then
        region:SetShadowOffset(targetX, targetY)
        if original.offsetState then original.offsetState = 2 end
    end
end

local function ApplyShadow(region, original, style, shadowRead, sr, sg, sb, sa, shadowKey, fontChanged)
    if style.keepShadow then
        if original.shadowState == 2 then
            region:SetShadowColor(original[4], original[5], original[6], original[7])
            original.shadowState = 1
        end
        if original.offsetState == 2 then
            region:SetShadowOffset(original[8], original[9])
            original.offsetState = 1
        end
        original.appliedShadow = shadowKey
        return
    end
    local alpha = style.shadow and (style.shadowAlpha or 1) or 0
    if not shadowRead or sr ~= 0 or sg ~= 0 or sb ~= 0 or sa ~= alpha then
        region:SetShadowColor(0, 0, 0, alpha)
        if original.shadowState then original.shadowState = 2 end
    end
    if style.shadow or original.offsetState then ApplyShadowOffset(region, original, style, fontChanged, Finite) end
    original.appliedShadow = shadowKey
end

function Text.Apply(region, style, size, tint, nativeHeight)
    if not style.enabled then
        if IsSecret(region) or not region then return end
        Text.Restore(region)
        return true
    end
    if not Accessible(region) then return end
    local path, nativeSize, flags = region:GetFont()
    if HasSecret then
        if HasSecret(path, nativeSize, flags) then return end
    elseif IsSecret(path) or IsSecret(nativeSize) or IsSecret(flags) then
        return
    end
    local original = originals[region]
    local fontChanged = not original or not original.appliedPath or path ~= original.appliedPath
        or nativeSize ~= original.appliedSize or flags ~= original.appliedFlags
    local shadowRead, sr, sg, sb, sa
    if fontChanged then
        if type(path) ~= "string" or path == "" or type(nativeSize) ~= "number" or nativeSize - nativeSize ~= 0 then return end
        if not original then
            original = { false, false, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                restored = true, fontSet = false, fontScale = false, fontRevision = false, shadowState = false, offsetState = false,
                colorState = false, appliedColor = false, appliedPath = false, appliedSize = false,
                appliedFlags = false, appliedShadow = false, reqFace = false, reqHeight = false, reqFlags = false }
            originals[region] = original
        end
        original.nativeHeight = Finite(nativeHeight) and nativeHeight or nil
        original[1], original[2], original[3] = path, nativeSize, flags or ""
        original.appliedPath, original.appliedSize, original.appliedFlags = path, nativeSize, flags
        original.appliedShadow, original.reqFace, original.restored = nil, false, false
        sr, sg, sb, sa = region:GetShadowColor()
        if FiniteColor(sr, sg, sb, sa) then
            shadowRead = true
            original[4], original[5], original[6], original[7] = sr, sg, sb, sa
            if not original.shadowState then original.shadowState = 1 end
        end
    end
    if tint then ApplyTint(region, original, style.color) end
    local face, height, styleFlags = style.font or original[1], size > 0 and size or original.nativeHeight or original[2], style.flags or original[3]
    local shadowKey = style.shadowKey or style.shadow
    if original.fontSet and original.fontRevision ~= S.FontRevision
        or (fontChanged or original.reqFace ~= face or original.reqHeight ~= height or original.reqFlags ~= styleFlags)
        and (path ~= face or nativeSize ~= height or flags ~= styleFlags) then
        original.fontSet, original.fontRevision = true, S.FontRevision
        local scale = style.fontScale
        if scale then
            scale(region, styleFlags)
            original.fontScale = scale
        end
        local ok = S.SetFont(region, face, height, styleFlags)
        region:SetTextHeight(height)
        local appliedPath, appliedSize, appliedFlags = region:GetFont()
        original.reqFace = false
        -- GetFont after SetFont is a new tuple, even if the request was readable.
        local blocked
        if HasSecret then
            blocked = HasSecret(appliedPath, appliedSize, appliedFlags)
        else
            blocked = IsSecret(appliedPath) or IsSecret(appliedSize) or IsSecret(appliedFlags)
        end
        if not blocked and type(appliedSize) == "number" and appliedSize - appliedSize == 0 then
            original.appliedPath, original.appliedSize, original.appliedFlags = appliedPath, appliedSize, appliedFlags
            if ok ~= false and appliedPath == face and math.abs(appliedSize - height) < 0.05 then
                original.reqFace, original.reqHeight, original.reqFlags = face, height, styleFlags
            end
        end
    elseif original.appliedShadow == shadowKey then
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

local function PaintCastFonts(cast)
    if IsSecret(cast) or not cast then return end
    local style = castFonts[cast]
    if not style or not Accessible(cast) then return end
    local height = NamePlateSetupOptions.castBarFontHeight
    Text.Apply(cast.Text, style.spell or style, style.size, true, height)
    Text.Apply(cast.CastTargetNameText, style.target or style, style.size, true, height)
end

function Text.RestoreCast(cast)
    if not S.Public(cast) or not cast or not watchedCasts[cast] then return end
    castFonts[cast] = nil
    if not Accessible(cast) then return end
    Text.Restore(cast.Text)
    Text.Restore(cast.CastTargetNameText)
end

function Text.ApplyCast(cast, style)
    if not Accessible(cast) then return end
    if not style.enabled then
        Text.RestoreCast(cast)
        return
    end
    castFonts[cast] = style
    if not watchedCasts[cast] then
        cast:HookScript("OnShow", PaintCastFonts)
        watchedCasts[cast] = true
    end
    local shown = cast:IsShown()
    if not S.Public(shown) or shown then PaintCastFonts(cast) end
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
