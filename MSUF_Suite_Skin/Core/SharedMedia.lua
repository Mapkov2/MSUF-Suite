local _, NS = ...

-- MapkoSkin owns these files and registers them with the process-wide
-- LibSharedMedia catalog. Other loaded SharedMedia packs automatically share
-- the same catalog through LibStub; there is no runtime dependency on MSUF.
-- The library ships in Libs (TOC), so LibStub always has it.
local SharedMedia = {}
NS.SharedMedia = SharedMedia

local LSM = LibStub("LibSharedMedia-3.0")
SharedMedia.library = LSM

local fonts = {
    { "MapkoSkin - Expressway", "Expressway Regular.ttf" },
    { "MapkoSkin - Expressway Semibold", "Expressway SemiBold.ttf" },
    { "MapkoSkin - Expressway Bold", "Expressway Bold.ttf" },
    { "MapkoSkin - Expressway ExtraBold", "Expressway ExtraBold.ttf" },
    { "MapkoSkin - Expressway Condensed Light", "Expressway Condensed Light.otf" },
    { "MapkoSkin - Fritz Soundscape", "Fritz Soundscape.ttf" },
}

local bars = {
    "BetterBlizzard.blp", "Charcoal.tga", "Minimalist.tga",
    "MSUF_ArcanePulse.tga", "MSUF_AuroraSilk.tga", "MSUF_DeepCurrent.tga",
    "MSUF_DragonScale.tga", "MSUF_Dreamy.tga", "MSUF_DreamySoft.tga",
    "MSUF_DreamyUltraSoft.tga", "MSUF_EmberWeave.tga", "MSUF_Foggy.tga",
    "MSUF_ForgedSteel.tga", "MSUF_FrostedQuartz.tga", "MSUF_Glass.tga",
    "MSUF_Lucent_v2.tga", "MSUF_LunarMist.tga", "MSUF_MirroredGlass.tga",
    "MSUF_ObsidianGlass.tga", "MSUF_RunicCircuit.tga", "MSUF_Smooth.tga",
    "Slickrock.tga", "smoother.tga", "Smoothv2.tga",
}

for index = 1, #fonts do
    LSM:Register("font", fonts[index][1], NS.path .. "Media\\Fonts\\" .. fonts[index][2])
end
for index = 1, #bars do
    local file = bars[index]
    local label = file:gsub("%.[^%.]+$", ""):gsub("^MSUF_", "")
    LSM:Register("statusbar", "MapkoSkin - " .. label, NS.path .. "Media\\Bars\\" .. file)
end


local solidKey, solidPath
function SharedMedia.SolidTexture(selected)
    local key = selected or NS.DB.theme.solidTexture
    if not key or key == "" then return nil end
    if key ~= solidKey then
        local kind, name = key:match("^(%a+):(.+)$")
        local path
        if kind then path = LSM:Fetch(kind, name, true)
        elseif NS.IsSolidTextureKey(key) then path = key end
        solidKey = key
        solidPath = (type(path) == "string" and path ~= "" or type(path) == "number") and path or nil
    end
    return solidPath
end

-- A separate slot keeps alternating window/menu paints from evicting each other.
local dropdownKey, dropdownPath
function SharedMedia.DropdownTexture()
    local key = NS.DB.theme.dropdownTexture
    if not key or key == "" then return end
    if key ~= dropdownKey then
        dropdownKey, dropdownPath = key, SharedMedia.SolidTexture(key)
    end
    return dropdownPath
end

local function RefreshDropdownTexture()
    NS.Registry.QueueRefresh("dropdown")
    NS.Registry.NotifyListeners("appearance", "dropdownTexture")
end

local function RefreshSolidTexture()
    if not NS.DB or not NS.DB.theme then return end
    NS.Registry.QueueRefresh()
    NS.Registry.NotifyListeners("appearance", "solidTexture")
end

-- If a selected font is registered after MapkoSkin initializes, reapply it
-- through the normal OOC typography path. The catalog itself is already shared
-- by LibSharedMedia, so unrelated registrations need no runtime work.
function SharedMedia:OnRegistered(_, mediaType, key)
    local theme = NS.DB and NS.DB.theme
    if theme and (mediaType == "background" or mediaType == "statusbar") and type(key) == "string" then
        local selected = mediaType .. ":" .. key
        if theme.dropdownTexture == selected or dropdownKey == selected then
            dropdownKey, dropdownPath = nil, nil
            if solidKey == selected then solidKey, solidPath = nil, nil end
            if theme.dropdownTexture == selected then
                NS.CombatGate.RunOrDefer("skin:dropdown-texture", RefreshDropdownTexture)
            end
        end
        local shared, window = theme.solidTexture == selected, false
        for _, art in pairs(theme.windowArt or {}) do
            if art.texture == selected then window = true break end
        end
        if shared or window then
            solidKey, solidPath = nil, nil
            if window or theme.solidSurfaces then
                NS.CombatGate.RunOrDefer("skin:solid-texture", RefreshSolidTexture)
            end
        end
    end
    if mediaType == "statusbar" and NS.TooltipVitals then
        NS.TooltipVitals.MediaRegistered(key)
        return
    end
    if mediaType == "font" and NS.TooltipVitals then NS.TooltipVitals.FontRegistered(key) end
    -- Older CallbackHandler embeds can dispatch without forwarding event
    -- arguments. In that case the selected key becoming available is still an
    -- exact, bounded signal and avoids rescanning or refreshing other fonts.
    if mediaType == nil and key == nil and NS.DB and NS.DB.typography
        and NS.DB.typography.face == "sharedMedia" then
        local selected = NS.DB.typography.sharedMediaFont
        if type(selected) == "string" and selected ~= "" and LSM:IsValid("font", selected) then
            mediaType, key = "font", selected
        end
    end
    if mediaType ~= "font" or not NS.DB or not NS.DB.enabled
        or not NS.DB.typography or not NS.DB.typography.enabled
        or NS.DB.typography.face ~= "sharedMedia"
        or NS.DB.typography.sharedMediaFont ~= key then
        return
    end
    NS.CombatGate.RunOrDefer("typography:shared-media", function()
        if NS.DB and NS.DB.enabled and NS.DB.typography
            and NS.DB.typography.enabled and NS.DB.typography.face == "sharedMedia"
            and NS.DB.typography.sharedMediaFont == key then
            NS.Typography.ApplyConfigured()
        end
    end)
end

-- Register an explicit function reference. This is compatible with both
-- the bundled CallbackHandler and older process-wide LSM instances whose
-- method-name dispatch contract may already have been embedded.
local function OnRegistered(event, mediaType, key)
    SharedMedia:OnRegistered(event, mediaType, key)
end
LSM.RegisterCallback(SharedMedia, "LibSharedMedia_Registered", OnRegistered)

function SharedMedia.GetLibrary()
    return LSM
end

function SharedMedia.GetFontNames()
    local result = {}
    local list = LSM:List("font")
    for index = 1, #(list or {}) do result[index] = list[index] end
    if #result == 0 then result[1] = "Friz Quadrata TT" end
    return result
end

function SharedMedia.FetchFont(name)
    if type(name) ~= "string" or name == "" then return nil end
    return LSM:Fetch("font", name, true)
end

return SharedMedia
