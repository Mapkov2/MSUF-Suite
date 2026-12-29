-- "Window artwork" (Appearance > Skinning) shows the chosen image on the
-- window a player sees under that name. Drives the real menu setter, theme,
-- surface painter and public skin API for both clients.
local root = assert(arg[1], "repository root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Noop() end

securecallfunction = function(callback, ...) return callback(...) end
InCombatLockdown = function() return false end
Enum = { UITextureSliceMode = { Stretched = 1 } }
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
C_Timer = { After = function(_, callback) callback() end }
dofile(root .. "/tools/tests/skin_registry_timer_fixture.lua")(C_Timer)

local function Texture()
    local texture = { shown = true, alpha = 1 }
    for _, method in ipairs({ "SetVertexColor", "SetGradient", "ClearTextureSlice", "SetTextureSliceMargins", "SetTextureSliceMode",
        "ClearAllPoints", "SetPoint", "SetAllPoints", "SetDrawLayer", "AddMaskTexture", "SetTexCoord" }) do texture[method] = Noop end
    function texture:SetTexture(asset) self.asset = asset end
    function texture:SetAlpha(alpha) self.alpha = alpha end
    function texture:GetAlpha() return self.alpha end
    function texture:Show() self.shown = true end
    function texture:Hide() self.shown = false end
    function texture:SetShown(shown) self.shown = shown end
    function texture:IsShown() return self.shown end
    return texture
end
local function Target(name)
    local target = { regions = {} }
    function target:GetName() return name end
    function target:IsForbidden() return false end
    function target:IsProtected() return false, false end
    function target:GetObjectType() return "Frame" end
    function target:GetParent() return nil end
    function target:GetWidth() return 400 end
    function target:GetHeight() return 500 end
    function target:CreateTexture()
        local region = Texture()
        self.regions[#self.regions + 1] = region
        return region
    end
    target.CreateMaskTexture = target.CreateTexture
    target.HookScript = Noop
    return target
end
CreateFrame = function()
    local frame = Target()
    for _, method in ipairs({ "EnableMouse", "SetAllPoints", "SetScript", "Show", "Hide", "RegisterEvent" }) do frame[method] = Noop end
    frame.IsVisible = function() return false end
    return frame
end

local IMAGE = "Interface\\AddOns\\MyArt\\picture.tga"
local function Shows(target)
    for _, region in ipairs(target.regions) do
        if region.asset == IMAGE and region.shown then return true end
    end
    return false
end

local function Open(forever)
    local NS = { path = "", Client = { isForever = forever, IsGamepadUI = function() return false end },
        publicAPIMajor = 2, publicAPIMinor = 6, IsCombatLocked = InCombatLockdown, BlizzardYellow = { TrackFrame = Noop },
        CombatGate = { Cancel = Noop }, Cosmetics = { GetOwner = Noop, RestoreOwner = Noop },
        ScrollBarSkin = { GetState = Noop }, IconSkin = { GetOwner = Noop, Disable = Noop, DisableOwner = Noop },
        ControlSkin = { GetOwner = Noop }, WindowActionSkin = { GetOwner = Noop } }
    local function Load(file) assert(loadfile(root .. "/MSUF_Suite_Skin/" .. file))("MSUF_Suite_Skin", NS) end
    Load("Core/Defaults.lua")
    Load("Core/DefaultsLooks.lua")
    NS.DB = NS.CopyValue(NS.Defaults)
    for _, file in ipairs({ "../tools/fixtures/appearance_safety.lua", "Core/Registry.lua", "Core/Theme.lua", "Rendering/Geometry.lua",
        "Rendering/Surface.lua", "Core/SuiteOwnership.lua", "Core/PublicAPIControls.lua", "Core/PublicAPI.lua",
        "Core/PublicAPIMethods.lua" }) do Load(file) end
    NS.SharedMedia = { SolidTexture = function(key) return key end }
    NS.PublicAPI.OnPlayerLogin()
    return NS
end

-- The rows of Appearance > Skinning, as the menu page declares them.
local function OpenMenu(NS, forever)
    local P = { Suite = { Client = { isForever = forever }, IsSecret = function() return false end }, M = {}, W = {}, HM = {},
        Tr = function(text) return text end, SummaryPriority = Noop, RegisterSummary = Noop, Refresh = Noop,
        Meta = function() return {} end, SliderStep = function(_, _, _, step) return step or 1 end,
        Combat = InCombatLockdown, WithHistory = function(_, _, write) return write() end }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/Appearance/AppearanceKit.lua"))("MSUF_Suite_Options", P)
    local rows = {}
    P.SkinPageKit.BuildMaterial({ collect = function(_, list) for _, row in ipairs(list) do rows[row.id] = row end end }, nil, NS)
    return rows
end

-- A player picks the window by its label, then the image.
local function Choose(rows, label)
    for _, choice in ipairs(rows["theme.artWindow"].values()) do
        if choice.text == label then
            rows["theme.artWindow"].set(choice.value)
            rows["theme.artTexture"].set(IMAGE)
            return true
        end
    end
    return false
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do
    local forever = flavor == "Forever"
    local NS = Open(forever)
    local rows = OpenMenu(NS, forever)
    local merchant, mail = Target("MerchantFrame"), Target("MailFrame")
    NS.Surface.Attach(merchant, { role = "shell" })
    NS.Surface.Attach(mail, { role = "shell" })
    Check(Choose(rows, "Merchant") and Shows(merchant) and not Shows(mail), flavor .. ": the image is not on its own window alone")

    -- The Suite's Character window is a frame without a name over Blizzard's.
    local api = assert(NS.PublicAPI.API:RegisterAddon("MSUF_Suite_characterPanel"))
    local character, square, inspect = Target(), Target(), Target()
    Check(api:SkinFrame(character, { role = "shell", ownedArt = true, artWindow = "CharacterFrame" })
        and api:SkinFrame(inspect, { role = "shell", ownedArt = true }), flavor .. ": the authored windows were not skinned")
    Check(not Shows(character), flavor .. ": the Character window shows an image nobody chose")
    Check(Choose(rows, "Character"), flavor .. ": the menu refused the Character window")
    Check(Shows(character) and not Shows(inspect), flavor .. ": the Suite's Character window does not show its image")
    Check(api:SkinFrame(square, { role = "shell", ownedArt = true, shape = "square", artWindow = "CharacterFrame" }) and Shows(square),
        flavor .. ": the square Character window opened without its image")
    Check(api:SkinFrame(inspect, { role = "shell", ownedArt = true, artWindow = "UIParent" }) and not Shows(inspect),
        flavor .. ": an unknown window name reached the painter")

    -- WoW Forever opens the group finder in LFGParentFrame. It has no Adventure Guide.
    local finder = Target(forever and "LFGParentFrame" or "PVEFrame")
    NS.Surface.Attach(finder, { role = "shell" })
    Check(not Shows(finder) and Choose(rows, "Group Finder") and Shows(finder), flavor .. ": the group finder does not show its image")
    Check(NS.DB.theme.windowArt.PVEFrame and not NS.DB.theme.windowArt.LFGParentFrame,
        flavor .. ": the clients no longer share one stored choice")
    Check(Choose(rows, "Adventure Guide") == not forever, flavor .. ": the menu offers a window the client does not have")
    -- A choice another client made survives, and the menu still names it.
    NS.DB.theme.artWindow, NS.DB.theme.windowArt.EncounterJournal = "EncounterJournal", { texture = IMAGE }
    NS.NormalizeWindowArtwork(NS.DB.theme)
    Check(NS.DB.theme.windowArt.EncounterJournal.texture == IMAGE and Choose(rows, "Adventure Guide"),
        flavor .. ": the other client's artwork choice was lost")
end
print("Suite skin window artwork: " .. checks .. " checks passed")
