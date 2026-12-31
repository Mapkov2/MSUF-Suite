local _, NS = ...
local S = NS.Suite

-- MSUF's full font apply also covers cold-start font recovery. Every active
-- Suite module restyles its text while explicit module font choices stay
-- intact: most modules draw with the MSUF font without a font setting of
-- their own, so a hand-kept list of text modules cannot stay complete.
function S.ReadableValues()
    local skin = MapkoSkin
    local theme = skin and skin.addonName == "MSUF_Suite_Skin" and skin.DB and skin.DB.theme
    return theme and theme.readableValues == true or false
end

local readabilityModules = { "bags", "characterPanel" }
function S.RefreshReadableValues()
    if not S.started then return end
    for _, id in ipairs(readabilityModules) do
        local state = S.states[id]
        if state and state.active then S.Apply(id) end
    end
end

local lastPath, lastEpoch
S.FontRevision = 0
local function ApplyBlizzardFont()
    local skin = NS.Skin
    if not skin or not skin.enabled then return end
    local engine = _G.MapkoSkin
    if type(engine) ~= "table" or engine.addonName ~= "MSUF_Suite_Skin"
        or not engine.DB or engine.DB.enabled ~= true or not engine.DB.typography
        or engine.DB.typography.enabled ~= true or engine.DB.typography.followMSUF == false then
        return
    end
    local typography = engine.Typography
    if typography and type(typography.ApplyConfigured) == "function" then
        typography.ApplyConfigured()
    end
end
local function ApplyModules()
    local order = S.order
    for i = 1, #order do
        local id = order[i]
        -- Active followers get their own turn here. Keep normal shape routing and chat updates.
        if S.states[id].active then S.Apply(id, nil, nil, true) end
    end
end
-- The host synchronously requests global font recovery even for a plate-only color write.
local plateColor
function S.ApplyNameplateColor(payload)
    if plateColor then return false end
    plateColor = true
    local ok = NS.Dispatch(NS.HostBridge.ApplyNameplateSettings, payload)
    plateColor = nil
    return ok
end
function S.ApplyGlobalFont(force)
    if plateColor or not S.started then return end
    local path, epoch = NS.GlobalFontPath(), _G.MSUF_FontApplyEpoch
    if not force and path == lastPath and epoch == lastEpoch then return end
    lastPath, lastEpoch = path, epoch
    S.FontRevision = S.FontRevision + 1
    ApplyBlizzardFont()
    ApplyModules()
end
_G.MSUFSuite_ApplyFontsFromMSUF = S.ApplyGlobalFont

-- One always-loaded painter owns runtime and cold preview font behavior.
S.GlobalFontPath = NS.GlobalFontPath

-- Blizzard's own damage numbers (Your hits in a group) take this global's
-- font once at login: a change shows after the next login, not on /reload.
-- Blizzard_Fonts_Shared GameFonts.xml sets the default on live and Forever,
-- and no Blizzard Lua reads it.
local damageFontProbe
function S.ApplyDamageTextFont()
    -- During ADDON_LOADED the Suite may still point at the previous
    -- character. Read the host's target without activating or editing it.
    local name = NS.HostBridge.ActiveFrameProfileName()
    local target = name and NS.Database.ReadProfile(name)
    local c
    if target then
        local modules = target.suite and target.suite.modules
        c = modules and modules.floatingCombatText
    else
        c = S.Config("floatingCombatText")
    end
    if not (c and c.enabled and c.blizzardDamageFont) then return end
    local path = NS.ResolveFont(c.font) or NS.GlobalFontPath()
    damageFontProbe = damageFontProbe or CreateFrame("Frame"):CreateFontString()
    -- A file the client refuses would leave the numbers without a font.
    if damageFontProbe:SetFont(path, 12, "") == false and not NS.FontFileApplied(damageFontProbe, path) then return end
    _G.DAMAGE_TEXT_FONT = path
end
-- Blizzard builds its shared font objects at startup on every supported client.
local nativeFont
local function NativeFont()
    if not nativeFont then nativeFont = GameFontHighlightSmall:GetFont() end
    return nativeFont
end
S.NativeFontPath = NativeFont

-- Prefer the host's font setter; older hosts set the font natively. A font
-- the client refused falls back to the native font, so a missing external
-- font never leaves a string without any font.
local styledFontState = setmetatable({}, { __mode = "k" })

-- The client loads a font file at its first use in a session. Until then it may refuse the file, or
-- accept it and draw no glyphs. MSUF settles its global font (the cold-start font coordinator in its
-- Runtime/MSUF_FontRuntime.lua) and applies the Suite again. A font a module chose for itself gets the
-- same second look here: a hidden string measures the file a few moments later, and once it measures,
-- every active module draws again.
local settledFonts, coldFonts = {}, {} -- path -> true; path -> S.FontRevision at its last cold use
local SETTLE_DELAYS = { 0.3, 0.7, 1, 2, 4, 8 }
local fontProbe, settleAttempt
local function FontMeasures(path)
    if not fontProbe then
        fontProbe = CreateFrame("Frame"):CreateFontString()
        fontProbe:Hide()
    end
    if fontProbe:SetFont(path, 14, "") == false and not NS.FontFileApplied(fontProbe, path) then return false end
    fontProbe:SetText("ABCabcgjpqy0123")
    return fontProbe:GetStringWidth() > 0
end

local function SettleFonts()
    local redraw
    for path, revision in pairs(coldFonts) do
        if FontMeasures(path) then
            settledFonts[path], coldFonts[path] = true, nil
            -- A full font apply after the last cold use has already drawn the loaded file.
            redraw = redraw or revision == S.FontRevision
        end
    end
    if redraw then
        S.FontRevision = S.FontRevision + 1
        ApplyModules()
        S.MenuChanged()
    end
    settleAttempt = next(coldFonts) and settleAttempt + 1 or nil
    if SETTLE_DELAYS[settleAttempt] then
        C_Timer.After(SETTLE_DELAYS[settleAttempt], SettleFonts)
        return
    end
    -- A file that never loads keeps its fallback and is not measured again this session.
    for path in pairs(coldFonts) do settledFonts[path], coldFonts[path] = true, nil end
    settleAttempt = nil
end

local function WatchFont(path)
    local revision = S.FontRevision
    if coldFonts[path] == revision then return end
    if path == S.GlobalFontPath() or FontMeasures(path) then
        settledFonts[path], coldFonts[path] = true, nil
        return
    end
    coldFonts[path] = revision
    if not settleAttempt then C_Timer.After(SETTLE_DELAYS[1], SettleFonts) end
    settleAttempt = 1
end

local function ApplyFont(fontString, path, size, flags)
    path = path or S.GlobalFontPath()
    flags = flags or ""
    if not settledFonts[path] then WatchFont(path) end
    -- MSUF's setter answers the client's own result on Retail and Forever
    -- (Kernel/MSUF_Libs.lua of the Classic host): false is a refused font,
    -- unless the string shows the requested file anyway (Platform.lua).
    local checked = _G.MSUF_SetFontChecked
    local applied
    if checked and type(checked) == "function" then
        applied = checked(fontString, path, size, flags) ~= false or NS.FontFileApplied(fontString, path)
    else
        applied = fontString:SetFont(path, size, flags) ~= false
    end
    if not applied then
        if fontString:SetFont(NativeFont(), size, flags) == false then
            -- Some clients or font files do not support optional rendering
            -- flags. Keep the text visible with the native font.
            fontString:SetFont(NativeFont(), size, "")
            return "", false
        end
        return flags, false
    end
    return flags, true
end

function S.SetFont(fontString, path, size, flags)
    styledFontState[fontString] = nil
    local appliedFlags = ApplyFont(fontString, path, size, flags)
    return appliedFlags
end

-- Text effects are shared by Suite-owned FontStrings. Slug renders its own
-- crisp edge; WoW does not combine it with thick outlines or drop shadows.
-- rendering is a "Font rendering" choice (NS.FontRendering).
local RENDERING = NS.FontRendering
local sharpFlags = { [""] = "MONOCHROME", OUTLINE = "OUTLINE,MONOCHROME", THICKOUTLINE = "THICKOUTLINE,MONOCHROME" }
function S.FontFlags(outline, rendering)
    outline = outline or ""
    if rendering == RENDERING.SLUG then
        return outline == "" and "SLUG" or "OUTLINE,SLUG"
    end
    if rendering == RENDERING.SHARP then
        local flags = sharpFlags[outline]
        if flags then return flags end
        if not outline:find("MONOCHROME", 1, true) then return outline .. ",MONOCHROME" end
    end
    return outline
end

function S.SetStyledFont(fontString, path, size, outline, rendering, shadow, opacity, distance)
    local resolvedPath = path or S.GlobalFontPath()
    local shadowAlpha, shadowOffset = 0, 0
    if shadow == true and rendering ~= RENDERING.SLUG then
        shadowAlpha, shadowOffset = (opacity or 100) / 100, distance or 1
    end
    local rev = S.FontRevision
    local canVerify = fontString.GetFont and fontString.GetShadowOffset and fontString.GetShadowColor
    local cached = canVerify and styledFontState[fontString]
    if cached and cached[1] == rev and cached[2] == resolvedPath and cached[3] == size
        and cached[4] == outline and cached[5] == rendering
        and cached[6] == shadowAlpha and cached[7] == shadowOffset then
        local curPath, curSize, curFlags = fontString:GetFont()
        if curPath == cached[9] and curSize == cached[10] and curFlags == cached[11] then
            local ox, oy = fontString:GetShadowOffset()
            if ox == cached[12] and oy == cached[13] then
                local sr, sg, sb, sa = fontString:GetShadowColor()
                if sr == cached[14] and sg == cached[15] and sb == cached[16] and sa == cached[17] then
                    return cached[8]
                end
            end
        end
    end
    local flags, applied = ApplyFont(fontString, resolvedPath, size, S.FontFlags(outline, rendering))
    local applyScaleMode = _G.MSUF_ApplyFontScaleAnimationMode
    if applyScaleMode and type(applyScaleMode) == "function" then applyScaleMode(fontString, flags) end
    fontString:SetShadowColor(0, 0, 0, shadowAlpha)
    fontString:SetShadowOffset(shadowOffset, -shadowOffset)
    if applied and canVerify then
        local curPath, curSize, curFlags = fontString:GetFont()
        local ox, oy = fontString:GetShadowOffset()
        local sr, sg, sb, sa = fontString:GetShadowColor()
        if curPath ~= nil and curSize ~= nil and ox ~= nil and oy ~= nil
            and sr ~= nil and sg ~= nil and sb ~= nil and sa ~= nil then
            if not cached then
                styledFontState[fontString] = {
                    rev, resolvedPath, size, outline, rendering, shadowAlpha, shadowOffset, flags,
                    curPath, curSize, curFlags, ox, oy, sr, sg, sb, sa,
                }
            else
                cached[1], cached[2], cached[3], cached[4] = rev, resolvedPath, size, outline
                cached[5], cached[6], cached[7], cached[8] = rendering, shadowAlpha, shadowOffset, flags
                cached[9], cached[10], cached[11] = curPath, curSize, curFlags
                cached[12], cached[13] = ox, oy
                cached[14], cached[15], cached[16], cached[17] = sr, sg, sb, sa
            end
        else
            styledFontState[fontString] = nil
        end
    else
        styledFontState[fontString] = nil
    end
    return flags
end
