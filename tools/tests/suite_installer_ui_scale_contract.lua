-- A setup without a scale choice leaves the size of the game's interface alone. MSUF applies the UI scale of a frame
-- profile as soon as that profile is active, so no bundled frame string may bring one along. Every bundled string is read
-- with MSUF's own codec and handed to MSUF's own scale code, and the first-login quick setup installs its preselected
-- preset through the real installer. Real Suite core and host 8.0, Retail and Forever.
-- usage: lua suite_installer_ui_scale_contract.lua <root>
local root = assert(arg[1], "suite root required"):gsub("\\", "/")
local host = root .. "/../MidnightSimpleUnitFrames-8.0"
local H = dofile(root .. "/tools/tests/suite_installer_harness.lua")
local Emulator = assert(loadfile(host .. "/tools/tests/encoding_util_emulator.lua"))()
local SCALE = 0.9 -- Blizzard's own "Use UI Scale" slider

-- MSUF's profile codec and scale code on the client model the installer harness left in the globals.
local function LoadHost()
    Enum = { CompressionMethod = Emulator.CompressionMethod, CompressionLevel = Emulator.CompressionLevel }
    C_EncodingUtil = Emulator.New()
    local ns = { Client = { MaxArenaOpponents = 3 }, PublicGlobals = {}, Chat = function() end,
        Castbars = { Frames = { Get = function() end } }, UF = { Config = {}, ForEachFrame = function() end } }
    function ns.ExportPublic(name, value) _G[name] = value return value end
    function ns.Optional(name) return _G[name] end
    function ns.Require(name) return name == "MSUF" and ns or function() end end
    function ns.TryDeserializeNativeCBOR(_, payload) return C_EncodingUtil.DeserializeCBOR(payload) end
    function ns.TryDecompressNativeProfile(_, blob, method) return C_EncodingUtil.DecompressString(blob, method) end
    for _, file in ipairs({ "State/MSUF_ProfileCodec.lua", "Runtime/MSUF_UIScaleRuntime.lua" }) do
        assert(loadfile(host .. "/MidnightSimpleUnitFrames/" .. file))("MidnightSimpleUnitFrames", ns)
    end
end

local function Session(forever)
    MSUFSuiteInstallFrame, UIParent_UpdateScale = nil, nil
    local Suite = H.Setup({ root = root, forever = forever, uiScale = SCALE, uiHeight = 768 / SCALE, uiWidth = 1366 / SCALE })
    GetCVar = function(name) return name == "useUiScale" and "1" or name == "uiScale" and tostring(SCALE) or nil end
    GetCVarBool = function(name) return name == "useUiScale" end
    LoadHost()
    -- MSUF's import as far as the scale goes: the string's profile becomes active and its scale is applied.
    MSUF_Profiles_ImportIntoNewProfile = function(name, text)
        local envelope = assert(MSUF_TryDecodeCompactString(text), "MSUF cannot read the frames")
        MSUF_ActiveProfile, MSUF_DB = name, envelope.msuf6 and envelope.msuf6.payload or envelope.payload
        MSUF_GlobalDB.profiles[name] = MSUF_DB
        MSUF_ApplyCurrentProfileGlobalUiScale()
        return true
    end
    return Suite
end

local function CheckPixelResize(forever)
    local Suite = Session(forever)
    local width, height = 2560, 1440
    GetPhysicalScreenSize = function() return width, height end
    UIParent:SetSize(width * 768 / height / SCALE, 768 / SCALE)
    H.combat = true
    assert(not Suite.Installer.Open(nil, true))
    H.combat = false
    assert(Suite.Installer.Open(nil, true))
    local window = MSUFSuiteInstallFrame
    local panel = window.layoutPreview
    for _ = 1, 6 do
        if window.scaleToggle:IsShown() then break end
        window.next.scripts.OnClick()
    end
    assert(window.scaleToggle:IsShown())
    window.scaleToggle.scripts.OnClick()
    window.presets[3].scripts.OnClick()
    width, height = 1920, 1080
    panel.refit()
    assert(window.scaleSlider:GetValue() == .7 and window.scaleLabel:GetText() == "70%")
    assert(math.abs(panel.layoutScene.height - 768 / .7) < .001)
    width, height = 2560, 1440
    window.presets[1].scripts.OnClick()
    assert(window.scaleLabel:GetText() == "53.33%")
    width, height = 1920, 1080
    panel.refit()
    assert(window.scaleLabel:GetText() == "71.11%" and window.scaleSlider:GetValue() == 768 / height,
        "pixel-perfect controls retained the previous screen height")
    assert(panel.viewport:GetText():find("1920 x 1080 - UI scale 71%", 1, true))
    assert(math.abs(panel.layoutScene.height - height) < .001)
    window.scaleToggle.scripts.OnClick()
    width, height = 3840, 2160
    panel.refit()
    assert(not window.scaleSlider:IsShown() and math.abs(panel.layoutScene.height - 768 / SCALE) < .001)
    window.scaleToggle.scripts.OnClick()
    assert(window.scaleLabel:GetText() == "35.56%" and window.scaleSlider:GetValue() == 768 / height)
    width, height = 1920, 1080
    window.next.scripts.OnClick() -- No refit event before Review.
    assert(window.review[1]:IsShown() and math.abs(panel.layoutScene.height - height) < .001)
    assert(panel.viewport:GetText():find("1920 x 1080 - UI scale 71%", 1, true))
    H.combat = true
    assert(not Suite.Installer.Apply() and #H.appliedScales == 0)
    H.combat = false
    assert(Suite.Installer.Apply())
    local applied = H.appliedScales[1].global
    assert(applied.preset == "pixel" and applied.scale == 768 / height)
    assert(math.abs(Suite.DB.suite.resetPreset.height - height) < .001 and #H.reported == 0)
end

for _, forever in ipairs({ false, true }) do
    CheckPixelResize(forever)
    local client = forever and "Forever" or "Retail"
    local Suite, strings = Session(forever), 0
    assert(Suite.Presets.Load(), "fixture: the setup presets did not load")
    for key, text in pairs(Suite) do
        if type(text) == "string" and text:sub(1, 6) == "MSUF3:" and key:find("Frames") then
            strings = strings + 1
            local envelope = assert(MSUF_TryDecodeCompactString(text), key .. " cannot be read")
            for part, payload in pairs({ payload = envelope.payload, msuf6 = envelope.msuf6 and envelope.msuf6.payload }) do
                MSUF_DB = payload
                UIParent:SetScale(SCALE)
                MSUF_ApplyCurrentProfileGlobalUiScale()
                assert(UIParent:GetScale() == SCALE and not payload.general.UIScale.Enabled and not payload.general.globalUiScaleValue,
                    ("%s: %s (%s) sets the UI scale to %s"):format(client, key, part, tostring(UIParent:GetScale())))
            end
        end
    end
    assert(strings >= 13, "fixture: only " .. strings .. " frame strings were found")

    Suite = Session(forever)
    assert(Suite.Installer.Open(nil, false, Suite.InstallerProfiles.DefaultLayout, { quick = true, onBack = function() end,
        onInstall = function() end, onLater = function() end, onImport = function() end }))
    for _ = 1, 9 do
        if MSUF_ActiveProfile == "Default" then MSUFSuiteInstallFrame.next.scripts.OnClick() end
    end
    assert(MSUF_ActiveProfile ~= "Default" and #H.reported == 0, H.reported[1] or "the quick setup installed nothing")
    assert(#H.appliedScales == 0 and UIParent:GetScale() == SCALE,
        client .. ": the quick setup changed the UI scale to " .. tostring(UIParent:GetScale()))
end
print("OK: setup leaves the UI scale alone on Retail and Forever")
