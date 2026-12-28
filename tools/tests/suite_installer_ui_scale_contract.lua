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
        Castbars = { Frames = { Get = function() end } }, UF = { Config = {}, ForEachFrame = function() end },
        EditModeController = { Ticker = { RequestIdleSync = function() end } },
        Util = { InCombat = function() return H.combat end }, RunEach = function(list, run, ...)
            for index, item in ipairs(list) do run(index, item, ...) end
        end }
    function ns.ExportPublic(name, value) _G[name] = value return value end
    function ns.Optional(name) return _G[name] end
    function ns.Require(name) return name == "MSUF" and ns or function() end end
    function ns.TryDeserializeNativeCBOR(_, payload) return C_EncodingUtil.DeserializeCBOR(payload) end
    function ns.TryDecompressNativeProfile(_, blob, method) return C_EncodingUtil.DecompressString(blob, method) end
    local api = MSUF_HostAPI
    for _, file in ipairs({ "State/MSUF_ProfileCodec.lua", "Runtime/MSUF_UIScaleRuntime.lua", "Runtime/MSUF_HostAPI.lua" }) do
        assert(loadfile(host .. "/MidnightSimpleUnitFrames/" .. file))("MidnightSimpleUnitFrames", ns)
    end
    api.ApplyUIScaleProfile, MSUF_HostAPI = function(spec)
        H.appliedScales[#H.appliedScales + 1] = spec
        return ns.ApplyUIScaleProfile(spec)
    end, api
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

-- A resolution change is delivered to the installer's own registered listener.
local function ScreenChanges(forever, client, failures)
    local suite = Session(forever)
    local installer = suite.Installer
    local function Screen(height)
        GetPhysicalScreenSize = function() return height * 16 / 9, height end
        UIParent:SetSize(768 * 16 / 9 / SCALE, 768 / SCALE)
    end
    Screen(1440)
    H.combat = true
    assert(not installer.Open() and not installer.IsOpen())
    H.combat = false
    local create, frames = CreateFrame, {}
    CreateFrame = function(...)
        local f = create(...)
        frames[#frames + 1] = f
        return f
    end
    local f = H.Begin(suite, "full")
    CreateFrame = create
    local listener
    for _, frame in ipairs(frames) do
        if frame:IsEventRegistered("DISPLAY_SIZE_CHANGED") and frame:IsEventRegistered("UI_SCALE_CHANGED")
            and frame:IsEventRegistered("ADDON_LOADED") then
            assert(not listener, "two installer screen listeners")
            listener = frame
        end
    end
    assert(listener and listener.scripts.OnEvent and f:IsEventRegistered("PLAYER_REGEN_DISABLED"), "missing installer events")
    local function Event(event)
        assert(listener:IsEventRegistered(event))
        listener.scripts.OnEvent(listener, event)
        H.RunTimers()
    end
    -- A pending refit belongs to the old scene while the new card is still loading.
    local gallery = f.layoutPreview
    assert(gallery.layoutScene and not gallery.loading and not gallery.known.yulu)
    H.Click(f.yulu)
    local job = assert(gallery.loading)
    gallery.refit()
    if gallery.loading ~= job then failures[#failures + 1] = client .. " late viewer refit cancelled card" end
    H.RunTimers()
    if gallery.layoutScene.layout ~= "yulu" or installer.state.selected ~= "yulu" then
        failures[#failures + 1] = client .. " card disagrees with picture"
    end
    for i = 1, 8 do
        if f.scaleToggle:IsVisible() then break end
        H.Click(f.next)
        H.RunTimers()
    end
    local state, panel = installer.state, f.layoutPreview
    local function Check(ok, message)
        if not ok then failures[#failures + 1] = client .. " " .. message end
    end
    local function Near(a, b) return type(a) == "number" and math.abs(a - b) < .00001 end
    local function Inspect(label, height, scale, preset, review)
        local text = (preset == "pixel" and "%.2f%%" or "%.0f%%"):format(100 * scale)
        local screen = ("%d x %d"):format(height * 16 / 9, height)
        local scene, v = panel.layoutScene, panel.viewport
        Check(state.useScale and state.scalePreset == preset and Near(state.scale, scale), label .. " staged scale")
        Check(Near(v.scale, scale) and v.physicalHeight == height and Near(scene.height, 768 / scale)
            and Near(scene.width, 768 * 16 / 9 / scale), label .. " preview")
        if review then
            local shown
            for _, row in ipairs(f.review) do
                if row:IsVisible() and row.title:GetText() == "UI scale" then shown = row.detail:GetText() end
            end
            Check(shown == text, label .. " review " .. tostring(shown))
        else
            Check(f.scaleLabel:GetText() == text and Near(f.scaleSlider:GetValue(), scale), label .. " slider " .. tostring(f.scaleLabel:GetText()))
            Check(f.scaleFacts[1]:GetText() == screen, label .. " screen " .. tostring(f.scaleFacts[1]:GetText()))
        end
    end
    H.Click(f.scaleToggle)
    H.Click(f.presets[3])
    Inspect("medium", 1440, .7, "custom")
    Screen(1080)
    Event("DISPLAY_SIZE_CHANGED")
    Inspect("medium resize", 1080, .7, "custom")
    Screen(1440)
    Event("UI_SCALE_CHANGED")
    f.scaleSlider.scripts.OnMouseDown(f.scaleSlider)
    f.scaleSlider:SetValue(.81)
    Screen(1080)
    Event("UI_SCALE_CHANGED")
    Inspect("drag resize", 1080, .81, "custom")
    f.scaleSlider.scripts.OnMouseUp(f.scaleSlider)
    Screen(1440)
    Event("DISPLAY_SIZE_CHANGED")
    H.Click(f.presets[1])
    Inspect("pixel", 1440, 768 / 1440, "pixel")
    suite.InstallerPreview.FullScreen(f, state.selected)
    local zoom = panel.zoom
    assert(zoom:IsShown() and panel.canvas:GetParent() == zoom)
    Screen(1080)
    Event("DISPLAY_SIZE_CHANGED")
    Check(zoom:IsShown() and panel.canvas:GetParent() == zoom, "resize closed the enlarged preview")
    Check(Near(zoom:GetScale() * f:GetScale(), 1), "enlarged preview no longer fits")
    local picture, viewport = panel.layoutScene, panel.viewport
    Event("UI_SCALE_CHANGED")
    Check(panel.layoutScene == picture and panel.viewport == viewport, "same size projected twice")
    panel.refit()
    Check(zoom:IsShown() and panel.canvas:GetParent() == zoom, "late viewer refit closed zoom")
    Check(panel.layoutScene == picture and panel.viewport == viewport, "late viewer refit projected twice")
    zoom:Hide()
    if panel.canvas:GetParent() == zoom then zoom.scripts.OnHide(zoom) end
    Inspect("pixel resize", 1080, 768 / 1080, "pixel")
    panel.refit()
    Inspect("pixel refit", 1080, 768 / 1080, "pixel")
    Screen(1440)
    Event("UI_SCALE_CHANGED")
    Inspect("pixel return", 1440, 768 / 1440, "pixel")
    H.Click(f.scaleToggle)
    local staged = state.scale
    Screen(1080)
    Event("DISPLAY_SIZE_CHANGED")
    Check(not state.useScale and state.scalePreset == "pixel" and state.scale == staged and not f.scaleSlider:IsEnabled(), "inactive scale")
    H.Click(f.scaleToggle)
    Inspect("reactivated", 1080, 768 / 1080, "pixel")
    Screen(1440)
    H.Click(f.next)
    Inspect("review without event", 1440, 768 / 1440, "pixel", true)
    Screen(1080)
    Event("DISPLAY_SIZE_CHANGED")
    Inspect("review resize", 1080, 768 / 1080, "pixel", true)
    H.combat = true
    Screen(1440)
    local scene, value = panel.layoutScene, state.scale
    Event("UI_SCALE_CHANGED")
    assert(state.scale == value and panel.layoutScene == scene and not installer.Apply() and #H.appliedScales == 0)
    H.StartCombat(f)
    assert(not f:IsShown() and #H.reported == 0, H.reported[1] or "combat did not close the installer")
    H.combat = false
    listener.scripts.OnEvent(listener, "DISPLAY_SIZE_CHANGED")
    assert(state.scale == value and #H.appliedScales == 0 and not f:IsShown(), "hidden installer changed")
end

local function CheckScreens()
    local failures = {}
    ScreenChanges(false, "Retail", failures)
    ScreenChanges(true, "Forever", failures)
    assert(#failures == 0, table.concat(failures, ", "))
end
CheckScreens()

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
                assert(UIParent:GetScale() == SCALE and not payload.general.UIScale.Enabled and not payload.general.globalUiScaleValue
                    and (tonumber(payload.general.msufUiScale) or 1) == 1,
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

    -- Every way through the setup keeps the size of the interface: MSUF's own in the active profile (0.7), or the one
    -- the client chose by itself, which no setting holds (SCALE with "Use UI Scale" off).
    for way, own in pairs({ quick = 0.7, preset = 0.7, ["kept frames"] = 0.7, ["preset without a scale"] = false,
        ["kept frames without a scale"] = false }) do
        Suite = Session(forever)
        GetCVar = function(name) return name == "useUiScale" and "0" or name == "uiScale" and "1" or nil end
        GetCVarBool = function() return false end
        MSUF_DB.general.msufUiScale = 0.9
        assert(not own or MSUF_HostAPI.ApplyUIScaleProfile({ msufScale = 0.9, global = { preset = "custom", scale = own } }))
        local size, kept = own or SCALE, way:find("kept", 1, true) ~= nil
        assert(UIParent:GetScale() == size, "fixture: the interface has another size")
        local installer = Suite.Installer
        assert(installer.Open(nil, false, Suite.InstallerProfiles.DefaultLayout, way == "quick" and { quick = true,
            onBack = function() end, onInstall = function() end, onLater = function() end, onImport = function() end } or nil))
        installer.state.keepFrames = kept
        assert(installer.Apply())
        H.RunTimers()
        local general = MSUF_DB.general
        assert((MSUF_ActiveProfile == "Default") == kept and #H.reported == 0, H.reported[1] or way)
        assert(UIParent:GetScale() == size and (not own or general.UIScale.Enabled and general.UIScale.Scale == own),
            ("%s: %s changed the size of the interface to %s"):format(client, way, UIParent:GetScale()))
        assert((tonumber(general.msufUiScale) or 1) == (kept and 0.9 or 1), client .. ": " .. way .. " has the wrong frame scale")
    end
end
print("OK: setup leaves the UI scale alone on Retail and Forever")
