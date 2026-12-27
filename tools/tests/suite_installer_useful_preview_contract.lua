local root = assert(arg[1], "repository root required")
local H = assert(loadfile(root .. "/tools/tests/suite_installer_harness.lua"))()
local function Copy(value)
    if type(value) ~= "table" then return value end
    local out = {}
    for key, item in pairs(value) do out[key] = Copy(item) end
    return out
end
local function Equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for key, value in pairs(a) do if not Equal(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
local function Region(panel, module, label)
    for _, region in ipairs(panel.regions) do
        if region:IsShown() and region.module == module and (not label or region.label == label) then return region end
    end
end
local function Row(window, id)
    for _, row in ipairs(window.moduleRows) do if row.id == id then return row end end
    error("module row missing: " .. id)
end

for _, forever in ipairs({ false, true }) do
    local Suite = H.Setup({ root = root, forever = forever, uiWidth = 1920, uiHeight = 1080,
        uiScale = .8, physicalWidth = 3840, physicalHeight = 2160 })
    local modules = {}
    for _, id in ipairs(Suite.SuiteOrder) do
        modules[id] = Copy(Suite.Defaults.suite.modules[id] or {})
        modules[id].enabled = true
    end
    modules.actionbars.bar1Size, modules.actionbars.bar1Buttons = 40, 12
    modules.actionbars.bar1Point, modules.actionbars.bar1Y = 8, 40
    local profile = { suite = { modules = modules } }
    Suite.ProfileIO.PrepareProfile = function() return profile end
    local factory = { player = { width = 275, height = 40, offsetX = -326, offsetY = -180 } }
    local frameReads = 0
    Suite.HostBridge.FactoryFramePreview = function()
        frameReads = frameReads + 1
        return factory
    end
    MSUF_DB.player = { enabled = true, point = "TOPLEFT", relativePoint = "TOPLEFT",
        offsetX = 67, offsetY = -81, width = 300, height = 60 }
    local saved, savedSuite, cached = Copy(MSUF_DB), Copy(Suite.RootDB), Copy(profile)
    assert(Suite.Installer.Open())
    local window = assert(MSUFSuiteInstallFrame)
    local panel = assert(window.layoutPreview)
    assert(not panel:IsShown(), "welcome must remain compact")
    window.next.scripts.OnClick() -- layout
    local map = assert(Region(panel, "minimap"), "preview module has no navigation owner")
    assert(map.kind == "Button" and map.scripts.OnClick, "layout elements are still hover-only")
    local plus = assert(rawget(panel, "zoomIn"), "missing layout zoom")
    panel.modules.scripts.OnClick()
    assert(window.moduleScroll:IsShown() and not panel.modules:IsShown(), "modules shortcut links to itself")
    window.back.scripts.OnClick()
    assert(window.keepFrames:IsShown(), "Back from the module shortcut did not return to the preset")
    plus.scripts.OnEnter()
    assert(panel.info:GetText() == Suite.Text("Zoom in"))
    plus.scripts.OnLeave()
    assert(panel.info:GetText() == panel.selectionText)
    local original, reads, count = panel.canvas:GetWidth(), frameReads, #panel.regions
    local left, top, width = map.point[4], map.point[5], map:GetWidth()
    local special = #UISpecialFrames
    plus.scripts.OnClick()
    local zoom = assert(panel.zoom)
    assert(zoom:IsShown() and panel.canvas:GetWidth() > 1500 and panel.canvas:GetHeight() <= UIParent:GetHeight() - 52)
    assert(panel.canvas:GetParent() == zoom and panel.canvas:GetFrameLevel() > zoom:GetFrameLevel()
        and map:GetFrameLevel() > panel.canvas:GetFrameLevel() and zoom.close:GetFrameLevel() > zoom:GetFrameLevel(),
        "the dimmer may intercept a click on the enlarged layout")
    local ratio = panel.canvas:GetWidth() / original
    assert(map == Region(panel, "minimap") and math.abs(map.point[4] - left * ratio) < 1e-5
        and math.abs(map.point[5] - top * ratio) < 1e-5 and math.abs(map:GetWidth() - width * ratio) < 1e-5,
        "magnification detached the clickable area from the minimap")
    map.scripts.OnEnter()
    assert(zoom.info:GetText() == Suite.Text(map.label))
    map.scripts.OnLeave()
    assert(zoom.info:GetText() == panel.selectionText)
    local propagated, focus
    GetCurrentKeyBoardFocus = function() return focus end
    function zoom:SetPropagateKeyboardInput(value) propagated = value end
    focus = { IsObjectType = function(_, kind) return kind == "EditBox" end }
    zoom.scripts.OnKeyDown(zoom, "ESCAPE")
    assert(propagated and zoom:IsShown(), "Escape was stolen from an input")
    focus = nil
    zoom.scripts.OnKeyDown(zoom, "ESCAPE")
    assert(not propagated and not zoom:IsShown() and window:IsShown() and panel.canvas:GetWidth() == original,
        "Escape left setup instead of returning to the same step")
    assert(panel.canvas:GetParent() == panel and map:GetFrameLevel() == panel:GetFrameLevel() + 2,
        "the thumbnail retained the zoom layer")
    plus.scripts.OnClick()
    zoom.close.scripts.OnClick()
    assert(panel.zoom == zoom and not zoom:IsShown() and frameReads == reads and #panel.regions == count
        and #UISpecialFrames == special and not zoom.scripts.OnUpdate, "zoom rebuilt the profile or left work behind")
    plus.scripts.OnClick()
    map.scripts.OnClick()
    assert(not zoom:IsShown(), "the enlarged layout still covers the chosen module")
    assert(window.moduleScroll:IsShown() and panel:IsShown() and window.moduleFocus == "minimap",
        "clicking the minimap did not navigate to its staged module choice")
    local mapRow = Row(window, "minimap")
    assert(mapRow:IsShown() and mapRow.focus:IsShown(), "the clicked module is not identified in the list")
    -- Clicking a preview module while a non-matching filter is active clears the filter and scrolls to it
    -- even if EditBox:SetText fires OnTextChanged after the refresh; a matching filter stays.
    window.moduleFilter:SetText("actionbars")
    window.moduleFilter.scripts.OnTextChanged(window.moduleFilter)
    assert(not mapRow:IsShown(), "non-matching filter did not hide the minimap row")
    map.scripts.OnClick()
    window.moduleFilter.scripts.OnTextChanged(window.moduleFilter)
    assert(mapRow:IsShown() and mapRow.focus:IsShown() and window.moduleFilter:GetText() == ""
        and window.moduleFilterText == "" and rawget(window, "moduleFocusPending") == nil,
        "a non-matching filter hid the module chosen in the preview")
    window.moduleFilter:SetText("mini")
    window.moduleFilter.scripts.OnTextChanged(window.moduleFilter)
    map.scripts.OnClick()
    assert(window.moduleFilter:GetText() == "mini" and mapRow:IsShown(),
        "a matching filter was cleared by a preview click")
    window.moduleFilter:SetText("")
    window.moduleFilter.scripts.OnTextChanged(window.moduleFilter)
    mapRow.scripts.OnClick()
    assert(not Region(panel, "minimap") and panel.info:GetText():find("Off", 1, true),
        "disabled module remains visible or its selected state is lost")
    assert(profile.suite.modules.minimap.enabled, "module selection edited the cached factory")
    mapRow.scripts.OnClick()
    assert(Region(panel, "minimap"), "reenabled module does not return to the preview")
    -- Focus a row beyond the first viewport; no second module toggle exists.
    local last = window.moduleGroups.modules[#window.moduleGroups.modules]
    assert(Suite.InstallerModules.Focus(window, last.id))
    Suite.Installer.Refresh()
    local scroll = window.moduleScroll
    assert(scroll:GetVerticalScroll() >= 0 and scroll:GetVerticalScroll() <= scroll:GetVerticalScrollRange(),
        "module focus escaped the owned scroll range")
    assert(last.focus:IsShown(), "the focused module was not marked")
    window.next.scripts.OnClick() -- scale
    assert(panel:IsShown() and window.scaleToggle:IsShown(), "scaling lost the decision preview")
    for _ = 1, 3 do window.back.scripts.OnClick() end -- the preset step holds the keep-frames switch
    assert(window.keepFrames:IsShown(), "the keep-frames switch is not on the preset step")
    window.keepFrames.scripts.OnClick()
    for _ = 1, 3 do window.next.scripts.OnClick() end -- scale
    local player = assert(Region(panel, "frames", "Player"), "current frames were replaced by no data")
    local expected = 312 / 1920
    assert(math.abs(player.point[4] - 67 * expected) < .000001
        and math.abs(player.point[5] + 81 * expected) < .000001
        and math.abs(player:GetWidth() - 300 * expected) < .000001,
        "Keep current frames still shows factory geometry")
    assert(panel.frameSource:GetText() == "Current MSUF frames")
    local before = frameReads
    Suite.Installer.Refresh()
    assert(frameReads == before, "retained frames unnecessarily read a factory")
    local current = MSUF_DB
    MSUF_DB = nil
    Suite.Installer.Refresh()
    assert(not Region(panel, "frames", "Player") and panel.frameSource:GetText() == "MSUF frame preview unavailable"
        and frameReads == before, "missing current settings silently substituted a factory")
    MSUF_DB = current
    window.scaleToggle.scripts.OnClick()
    window.scaleSlider:SetValue(.6)
    local small = assert(Region(panel, "actionbars")):GetWidth()
    window.scaleSlider:SetValue(.9)
    assert(assert(Region(panel, "actionbars")):GetWidth() > small * 1.49,
        "changing scale does not change the staged layout")
    local viewport = Suite.InstallerPreviewModel.Viewport({ useScale = true, scale = .6 })
    assert(viewport.width == 2560 and viewport.height == 1440,
        "physical pixels were treated as UI units instead of using the actual parent scale")
    UIParent:SetSize(2560, 1080)
    Suite.Installer.Refresh()
    assert(panel.canvas:GetWidth() == 312 and panel.canvas:GetHeight() < 132,
        "wide-screen preview still uses a fixed 16:9 picture")
    UIParent:SetSize(1920, 1080)
    -- Unknown external anchors must be disclosed, never guessed at CENTER.
    MSUF_DB.player.anchorFrameName = "ExternalAddonFrame"
    Suite.Installer.Refresh()
    assert(not Region(panel, "frames", "Player") and panel.note:GetText():find("Externally anchored", 1, true),
        "external frame anchoring is silently presented as a screen-center position")
    MSUF_DB.player.anchorFrameName = nil
    MSUF_DB.general.anchorName = "ExternalAddonFrame"
    Suite.Installer.Refresh()
    assert(not Region(panel, "frames", "Player") and panel.note:GetText():find("Externally anchored", 1, true),
        "an inherited external anchor was presented as a screen-relative position")
    MSUF_DB.player.anchorFrameName = "UIParent"
    MSUF_DB.general.anchorToCooldown = true
    Suite.Installer.Refresh()
    assert(Region(panel, "frames", "Player"), "an explicit screen anchor lost to the inherited global anchor")
    MSUF_DB.player.anchorFrameName, MSUF_DB.general.anchorName, MSUF_DB.general.anchorToCooldown = nil, nil, nil
    MSUF_DB.bars = { showClassPower = true, classPowerAnchorToCooldown = true }
    Suite.Installer.Refresh()
    assert(Region(panel, "frames", "Player") and not Region(panel, "frames", "Resources")
        and panel.note:GetText():find("Externally anchored", 1, true),
        "retained CDM-anchored resources were shown at a guessed player-relative position")
    MSUF_DB.bars = nil
    Suite.Installer.Refresh()
    MSUF_DB.player.screenPositionMode, MSUF_DB.player.screenPositionHeight = "relativeHeight", 1080
    window.scaleSlider:SetValue(.6)
    for _, anchor in ipairs({ "GLOBAL", "global", "FREE", "" }) do
        MSUF_DB.player.anchorToUnitframe = anchor
        Suite.Installer.Refresh()
        assert(math.abs(assert(Region(panel, "frames", "Player")).point[4] - 67 * 312 / 2560) < .000001,
            "relative-height adaptation ignored the host's explicit unit-anchor guard")
    end
    MSUF_DB.player.anchorToUnitframe = nil
    Suite.Installer.Refresh()
    assert(math.abs(assert(Region(panel, "frames", "Player")).point[4] - 67 * 1440 / 1080 * 312 / 2560) < .000001,
        "an unanchored relative-height frame lost its supported adaptation")
    MSUF_DB.player.screenPositionMode, MSUF_DB.player.screenPositionHeight = nil, nil
    -- Retained frames stay on the active overlay even with a different Blizzard scale.
    MSUF_HostAPI.GetBlizzardUiScale = function() error("kept frames requested a reset") end
    local cvar = C_CVar.GetCVar
    C_CVar.GetCVar = function(key) return key == "uiScale" and "0.6" or "1" end
    window.scaleToggle.scripts.OnClick()
    assert(panel.viewport:GetText():find("Current UI scale 80%", 1, true)
        and not window.scaleHint:IsShown(),
        "scaling Off promises the current overlay as the later Blizzard setting")
    assert(UIParent:GetEffectiveScale() == .8 and C_CVar.GetCVar("uiScale") == "0.6",
        "preview wrote the parent scale or Blizzard CVars")
    C_CVar.GetCVar = cvar
    window.next.scripts.OnClick() -- review
    assert(panel:IsShown() and window.review[1]:IsShown(), "review lost the final staged preview")
    panel.modules.scripts.OnClick()
    assert(window.moduleScroll:IsShown() and panel:IsShown(), "review cannot return to module choices")
    window.back.scripts.OnClick()
    assert(window.review[1]:IsShown(), "Back from a module shortcut discarded the review step")
    assert(Equal(MSUF_DB, saved) and Equal(Suite.RootDB, savedSuite) and Equal(profile, cached),
        "preview navigation changed saved settings or a factory")
    local otherLoads = {}
    for name in pairs(H.loaded) do
        if name ~= "MSUF_Suite_Presets" then otherLoads[#otherLoads + 1] = name end
    end
    assert(#H.appliedScales == 0 and #otherLoads == 0 and #H.reported == 0,
        "preview applied a scale, loaded an optional addon or raised an error")
    MSUF_HostAPI.GetBlizzardUiScale = nil
    Suite.Installer.Open()
    assert(rawget(window, "moduleFocus") == nil and rawget(panel, "selectedModule") == nil and scroll:GetVerticalScroll() == 0,
        "reopened setup retained another session's selection or scroll")
end

local function CheckScaleOptions(Suite, window, panel)
    for _ = 1, 4 do window.next.scripts.OnClick() end
    assert(window.scaleToggle:IsShown())
    MSUF_HostAPI.GetBlizzardUiScale = nil
    Suite.Installer.Refresh()
    assert(window.scaleHint:IsShown() and window.scaleHint:GetText():find("This preview uses the current UI scale.", 1, true))
    MSUF_HostAPI.GetBlizzardUiScale = function() return 1 end
    window.scaleToggle.scripts.OnClick()
    window.scaleSlider:SetValue(.8)
    assert(panel.layoutScene.height == 960, "explicit scale lost to the Blizzard default")
    window.scaleToggle.scripts.OnClick()
end

-- A replacement profile releases the outgoing overlay. Fit the Deck chat,
-- the frame payload and page resets in the same post-install coordinates.
local function CheckDeck(forever, previous, quick)
    local Suite = H.Setup({ root = root, forever = forever, uiWidth = 1366 / previous, uiHeight = 768 / previous,
        uiScale = previous, physicalWidth = 1366, physicalHeight = 768,
        -- Activating the bundled frames releases the overlay even without an explicit scale request.
        afterImport = function()
            UIParent:SetScale(1)
            UIParent:SetSize(1366, 768)
        end })
    MSUF_DB.general.UIScale = { Enabled = previous ~= 1, Scale = previous }
    MSUF_HostAPI.GetBlizzardUiScale = function() return 1 end
    local prepare = Suite.ProfileIO.PrepareProfile
    Suite.ProfileIO.PrepareProfile = function(...)
        local profile = assert(prepare(...))
        local chat = profile.suite.modules.chat
        chat.enabled, chat.lockWindowSize, chat.lockWindowPosition, chat.inputTop = true, true, true, false
        chat.windowWidth, chat.windowHeight, chat.padding = 535, 278, 4
        return profile
    end
    local compact, frameView = Suite.HostBridge.LayoutFrameCompact
    Suite.HostBridge.LayoutFrameCompact = function(layout, view)
        frameView = view
        return compact(layout, view)
    end
    assert(Suite.Installer.Open(nil, false, "deck", quick and { quick = true } or nil))
    local window = MSUFSuiteInstallFrame
    local panel = window.layoutPreview
    if not quick then CheckScaleOptions(Suite, window, panel) end
    local preview, hint, label = panel.layoutScene, window.scaleHint:IsShown(), panel.viewport:GetText()
    assert(UIParent:GetEffectiveScale() == previous and #H.appliedScales == 0)
    H.combat = true
    assert(not Suite.Installer.Apply() and #H.appliedScales == 0)
    H.combat = false
    assert(Suite.Installer.Apply())
    assert(UIParent:GetHeight() == 768 and UIParent:GetScale() == 1, "Deck activation did not release the overlay")
    if quick then
        assert(#H.appliedScales == 0, "Quick Setup explicitly applied a scale")
        assert(Suite.DB.suite.modules.chat.windowY == 496, "Quick Setup fitted chat to the outgoing overlay")
        assert(Suite.Database.Initialize(Suite.CopyValue(Suite.RootDB)))
        assert(Suite.SuiteProfiles.SyncActive(MSUF_ActiveProfile, true))
        Suite.Suite.Normalize(Suite.DB)
        Suite.SuiteProfiles.EnsureDeckLayout()
    else
        assert(#H.appliedScales == 1 and not H.appliedScales[1].global)
    end
    assert(not Suite.RootDB.installation.uiScaleEnabled)
    local data = Suite.DB.suite
    local chat, reset = data.modules.chat, Suite.Presets.PageDefaults().chat
    assert(chat.windowY == 496 and chat.windowWidth == 411 and chat.windowHeight == 214,
        "Deck chat fitted to outgoing scale " .. previous .. " at y=" .. tostring(chat.windowY))
    assert(reset.windowY == chat.windowY and reset.windowHeight == chat.windowHeight, "Deck page reset lost the target viewport")
    assert(math.abs(frameView.width - 1366) < .001 and frameView.height == 768 and data.resetPreset.height == 768,
        "Deck frame import or reset recorded the outgoing viewport")
    assert(not hint and math.abs(preview.width - 1366) < .001 and preview.height == 768 and label:find("UI scale 100%", 1, true))
    if not quick and previous ~= 1 then
        MSUF_DB.general.UIScale = { Enabled = true, Scale = previous }
        UIParent:SetScale(previous)
        UIParent:SetSize(1366 / previous, 768 / previous)
        MSUF_DB.player, MSUF_DB.general.msufUiScale = { width = 319, height = 57 }, .83
        assert(Suite.Installer.Open(nil, true, "deck") and Suite.Installer.Apply())
        assert(MSUF_DB.player.width == 319 and MSUF_DB.player.height == 57 and MSUF_DB.general.msufUiScale == .83
            and Suite.DB.suite.resetPreset.height == 1280 and #H.appliedScales == 1, "kept frames lost their own size")
    end
end
for _, forever in ipairs({ false, true }) do
    CheckDeck(forever, .6)
    CheckDeck(forever, 1)
    CheckDeck(forever, .6, true)
    CheckDeck(forever, 1, true)
end
print("useful installer preview: navigation, module choices, retained frames, staged scale, review and read-only state passed")
