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

for _, forever in ipairs({ false, true }) do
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
