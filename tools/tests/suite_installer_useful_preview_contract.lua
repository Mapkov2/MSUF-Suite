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
    assert(not panel:IsShown() and frameReads == 0, "the first page already reads a preset")
    H.Way(window, "full") -- layout
    local function Step(index, page)
        window.steps[index].scripts.OnClick(window.steps[index])
        assert(window.step:GetText() == index .. " / 6" and window.pages[page]:IsVisible(), "a step tab opened another step")
    end
    local map = assert(Region(panel, "minimap"), "preview module has no navigation owner")
    assert(map.kind == "Button" and map.scripts.OnClick, "layout elements are still hover-only")
    local plus = window.fullScreen
    assert(plus:IsVisible() and plus.caption:GetText() == Suite.Text("Full screen"), "missing layout zoom")
    Step(4, 4)
    assert(window.moduleScroll:IsVisible() and panel:IsShown(), "the module step has no list or no preview")
    Step(1, 2)
    assert(window.keepFrames:IsVisible(), "the first step tab did not return to the preset")
    map = assert(Region(panel, "minimap"))
    local original, reads, count = panel.canvas:GetWidth(), frameReads, #panel.regions
    local left, top, width = map.point[4], map.point[5], map:GetWidth()
    local special = #UISpecialFrames
    plus.scripts.OnClick()
    local zoom = assert(panel.zoom)
    assert(zoom:IsShown() and panel.canvas:GetWidth() > 1500 and panel.canvas:GetHeight() <= UIParent:GetHeight() - 52)
    assert(panel.canvas:GetParent() == zoom and panel.canvas:GetFrameLevel() > zoom:GetFrameLevel()
        and map:GetFrameLevel() > panel.canvas:GetFrameLevel(), "the dimmer may intercept a click on the enlarged layout")
    -- Close sits in the strip above the scene: no part of the layout can cover it.
    assert(zoom.close:GetParent() == zoom and -zoom.close.point[5] + zoom.close:GetHeight() < -panel.canvas.point[5],
        "the enlarged layout covers its Close button")
    local ratio = panel.canvas:GetWidth() / original
    assert(map == Region(panel, "minimap") and math.abs(map.point[4] - left * ratio) < 1e-5
        and math.abs(map.point[5] - top * ratio) < 1e-5 and math.abs(map:GetWidth() - width * ratio) < 1e-5,
        "magnification detached the clickable area from the minimap")
    map.scripts.OnEnter()
    assert(panel.tag:IsVisible() and panel.info:GetText() == Suite.Text(map.label) and panel.tag.point[2] == map,
        "the element under the pointer is not named at its place")
    map.scripts.OnLeave()
    assert(not panel.tag:IsShown(), "the name of an element stayed after the pointer left it")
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
    -- The small picture of the gallery grows; from the color step on a click opens the step of that part.
    map.scripts.OnClick()
    assert(zoom:IsShown() and window.pages[2]:IsShown(), "clicking the small preview did not enlarge it")
    zoom.close.scripts.OnClick()
    window.next.scripts.OnClick() -- colors
    plus.scripts.OnClick()
    map = assert(Region(panel, "minimap"))
    map.scripts.OnClick()
    assert(not zoom:IsShown(), "the enlarged layout still covers the chosen module")
    assert(window.moduleScroll:IsVisible() and panel:IsShown() and window.moduleFocus == "minimap",
        "clicking the minimap did not navigate to its staged module choice")
    assert(panel.selectedRegion == map and panel.mark:IsVisible() and panel.info:GetText() == panel.selectionText
        and panel.selectionText:find(Suite.Text("On"), 1, true), "the chosen module is not marked in the preview")
    local mapRow = Row(window, "minimap")
    assert(mapRow:IsShown() and mapRow.back:IsShown(), "the clicked module is not identified in the list")
    -- Clicking a preview module while a non-matching filter is active clears the filter and scrolls to it
    -- even if EditBox:SetText fires OnTextChanged after the refresh; a matching filter stays.
    window.moduleFilter:SetText("actionbars")
    window.moduleFilter.scripts.OnTextChanged(window.moduleFilter)
    assert(not mapRow:IsShown(), "non-matching filter did not hide the minimap row")
    map.scripts.OnClick()
    window.moduleFilter.scripts.OnTextChanged(window.moduleFilter)
    assert(mapRow:IsShown() and mapRow.back:IsShown() and window.moduleFilter:GetText() == ""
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
    assert(not Region(panel, "minimap") and not panel.mark:IsShown() and not mapRow.on and mapRow.dot:IsShown()
        and mapRow.back:IsShown() and window.dockTitle:GetText() == mapRow.caption:GetText(),
        "disabled module remains visible or its selected state is lost")
    assert(profile.suite.modules.minimap.enabled, "module selection edited the cached factory")
    mapRow.scripts.OnClick()
    assert(Region(panel, "minimap") and mapRow.on and not mapRow.dot:IsShown(), "reenabled module does not return to the preview")
    -- Focus a row beyond the first viewport; no second module toggle exists.
    local last = window.moduleGroups.modules[#window.moduleGroups.modules]
    assert(Suite.InstallerModules.Focus(window, last.id))
    Suite.Installer.Refresh()
    local scroll = window.moduleScroll
    assert(scroll:GetVerticalScroll() >= 0 and scroll:GetVerticalScroll() <= scroll:GetVerticalScrollRange(),
        "module focus escaped the owned scroll range")
    assert(last.back:IsShown(), "the focused module was not marked")
    Step(5, 5)
    assert(panel:IsShown() and window.scaleToggle:IsVisible(), "scaling lost the decision preview")
    for _ = 1, 4 do window.back.scripts.OnClick() end -- the preset step holds the keep-frames switch
    assert(window.keepFrames:IsVisible(), "the keep-frames switch is not on the preset step")
    window.keepFrames.scripts.OnClick()
    for _ = 1, 4 do window.next.scripts.OnClick() end -- scale
    local player = assert(Region(panel, "frames", "Player"), "current frames were replaced by no data")
    local stage = Suite.InstallerAppearance.STAGE_WIDTH - 1
    local expected = stage / 1920
    assert(math.abs(player.point[4] - 67 * expected) < .000001
        and math.abs(player.point[5] + 81 * expected) < .000001
        and math.abs(player:GetWidth() - 300 * expected) < .000001,
        "Keep current frames still shows factory geometry")
    local before = frameReads
    Suite.Installer.Refresh()
    assert(frameReads == before, "retained frames unnecessarily read a factory")
    local current = MSUF_DB
    MSUF_DB = nil
    Suite.Installer.Refresh()
    assert(not Region(panel, "frames", "Player") and not panel.source.frames and frameReads == before,
        "missing current settings silently substituted a factory")
    MSUF_DB = current
    window.scaleToggle.scripts.OnClick()
    window.scaleSlider:SetValue(.6)
    local small = assert(Region(panel, "actionbars")):GetWidth()
    window.scaleSlider:SetValue(.9)
    assert(assert(Region(panel, "actionbars")):GetWidth() > small * 1.49,
        "changing scale does not change the staged layout")
    -- While the thumb is held only the number follows; letting it go draws the layout once.
    window.scaleSlider.scripts.OnMouseDown(window.scaleSlider)
    window.scaleSlider:SetValue(.6)
    assert(window.scaleLabel:GetText() == "60%" and Region(panel, "actionbars"):GetWidth() > small * 1.49,
        "dragging the scale draws the layout for every step")
    window.scaleSlider.scripts.OnMouseUp(window.scaleSlider)
    assert(Region(panel, "actionbars"):GetWidth() == small, "the layout did not follow the scale that was let go")
    window.scaleSlider:SetValue(.9)
    local viewport = Suite.InstallerPreviewModel.Viewport({ useScale = true, scale = .6 })
    assert(viewport.width == 2560 and viewport.height == 1440,
        "physical pixels were treated as UI units instead of using the actual parent scale")
    UIParent:SetSize(2560, 1080)
    Suite.Installer.Refresh()
    assert(math.abs(panel.canvas:GetWidth() - stage) < .000001 and panel.canvas:GetHeight() < stage / 2.3,
        "wide-screen preview still uses a fixed 16:9 picture")
    UIParent:SetSize(1920, 1080)
    -- The scene is drawn again only for other settings than the ones it shows: each case is another profile.
    local function Redraw()
        MSUF_DB = Copy(MSUF_DB)
        Suite.Installer.Refresh()
    end
    -- Unknown external anchors must be disclosed, never guessed at CENTER.
    MSUF_DB.player.anchorFrameName = "ExternalAddonFrame"
    Redraw()
    assert(not Region(panel, "frames", "Player") and panel.note:GetText():find("Externally anchored", 1, true),
        "external frame anchoring is silently presented as a screen-center position")
    MSUF_DB.player.anchorFrameName = nil
    MSUF_DB.general.anchorName = "ExternalAddonFrame"
    Redraw()
    assert(not Region(panel, "frames", "Player") and panel.note:GetText():find("Externally anchored", 1, true),
        "an inherited external anchor was presented as a screen-relative position")
    MSUF_DB.player.anchorFrameName = "UIParent"
    MSUF_DB.general.anchorToCooldown = true
    Redraw()
    assert(Region(panel, "frames", "Player"), "an explicit screen anchor lost to the inherited global anchor")
    MSUF_DB.player.anchorFrameName, MSUF_DB.general.anchorName, MSUF_DB.general.anchorToCooldown = nil, nil, nil
    MSUF_DB.bars = { showClassPower = true, classPowerAnchorToCooldown = true }
    Redraw()
    assert(Region(panel, "frames", "Player") and not Region(panel, "frames", "Resources")
        and panel.note:GetText():find("Externally anchored", 1, true),
        "retained CDM-anchored resources were shown at a guessed player-relative position")
    MSUF_DB.bars = nil
    Redraw()
    MSUF_DB.player.screenPositionMode, MSUF_DB.player.screenPositionHeight = "relativeHeight", 1080
    window.scaleSlider:SetValue(.6)
    for _, anchor in ipairs({ "GLOBAL", "global", "FREE", "" }) do
        MSUF_DB.player.anchorToUnitframe = anchor
        Redraw()
        assert(math.abs(assert(Region(panel, "frames", "Player")).point[4] - 67 * stage / 2560) < .000001,
            "relative-height adaptation ignored the host's explicit unit-anchor guard")
    end
    MSUF_DB.player.anchorToUnitframe = nil
    Redraw()
    assert(math.abs(assert(Region(panel, "frames", "Player")).point[4] - 67 * 1440 / 1080 * stage / 2560) < .000001,
        "an unanchored relative-height frame lost its supported adaptation")
    MSUF_DB.player.screenPositionMode, MSUF_DB.player.screenPositionHeight = nil, nil
    -- Kept frames keep the current scale even when the native setting differs.
    local cvar = C_CVar.GetCVar
    C_CVar.GetCVar = function(key) return key == "uiScale" and "0.6" or "1" end
    window.scaleToggle.scripts.OnClick()
    assert(panel.viewport.scale == .8 and window.scaleFacts[2]:GetText() == "80%"
        and window.dockText:GetText():find("Install leaves it at 80%", 1, true),
        "kept frames incorrectly projected the native scale")
    assert(UIParent:GetEffectiveScale() == .8 and C_CVar.GetCVar("uiScale") == "0.6",
        "preview wrote the parent scale or Blizzard CVars")
    C_CVar.GetCVar = cvar
    window.next.scripts.OnClick() -- review
    assert(panel:IsShown() and window.review[1]:IsVisible(), "review lost the final staged preview")
    assert(window.review[1].detail:GetText():find(Suite.Text("With your current MSUF frames"), 1, true),
        "the review does not name the retained frames")
    local modulesRow
    for _, row in ipairs(window.review) do
        if row:IsShown() and row.title:GetText() == Suite.Text("Modules") then modulesRow = row end
    end
    for _, open in ipairs({ assert(modulesRow), assert(Region(panel, "minimap")) }) do
        open.scripts.OnClick(open)
        assert(window.moduleScroll:IsVisible() and panel:IsShown(), "review cannot return to module choices")
        assert(window.next.caption:GetText() == Suite.Text("Back to review"))
        window.back.scripts.OnClick()
        assert(window.review[1]:IsVisible(), "Back from a module shortcut discarded the review step")
    end
    assert(Equal(MSUF_DB, saved) and Equal(Suite.RootDB, savedSuite) and Equal(profile, cached),
        "preview navigation changed saved settings or a factory")
    local otherLoads = {}
    for name in pairs(H.loaded) do
        if name ~= "MSUF_Suite_Presets" then otherLoads[#otherLoads + 1] = name end
    end
    assert(#H.appliedScales == 0 and #otherLoads == 0 and #H.reported == 0,
        "preview applied a scale, loaded an optional addon or raised an error")
    Suite.Installer.Open()
    assert(not window.moduleFocus and not panel.selectedModule and scroll:GetVerticalScroll() == 0,
        "reopened setup retained another session's selection or scroll")
end

-- Keep the screen, the profile scale and the next login's native scale independent.
local function CheckDeck(forever, quick, own, native, expected, keep, chosen)
    local Suite = H.Setup({ root = root, forever = forever, uiWidth = 1366 / .6, uiHeight = 1280,
        uiScale = .6, physicalWidth = 1366, physicalHeight = 768, addons = { MSUF_Suite_Chat = true } })
    MSUF_DB.general.UIScale = { Enabled = own ~= nil, Scale = own or 1 }
    MSUF_DB.general.msufUiScale = .83
    MSUF_DB.player = { width = 319, height = 57 }
    local reads = 0
    if native then
        MSUF_HostAPI.GetBlizzardUiScale = function()
            reads = reads + 1
            return native
        end
    end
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
    local window = H.Open(Suite, nil, keep, "deck", quick and { quick = true } or nil)
    local firstReads = reads
    if not quick then
        window.steps[5].scripts.OnClick(window.steps[5])
        if chosen then
            window.scaleToggle.scripts.OnClick()
            window.scaleSlider:SetValue(chosen)
        end
    end
    local scene = window.layoutPreview.layoutScene
    local width, height = 1366 / expected, 768 / expected
    assert(math.abs(scene.width - width) < .001 and math.abs(scene.height - height) < .001, "wrong Deck preview scale")
    if not quick then
        assert(window.scaleFacts[2]:GetText() == "60%", "the actual UI scale was replaced by the target")
        local title, hint = window.dockTitle:GetText(), window.dockText:GetText()
        if chosen then
            assert(title == "UI scale: 80%" and hint:find("Install sets it to 80%", 1, true), "missing explicit scale")
        elseif expected ~= .6 then
            assert(title == ("UI scale: %.0f%%"):format(expected * 100) and hint == "", "misleading scale projection")
        else
            assert(hint:find("Install leaves it at 60%", 1, true), "unchanged scale lost its hint")
        end
    end
    assert(UIParent:GetEffectiveScale() == .6 and #H.appliedScales == 0)
    H.combat = true
    assert(not Suite.Installer.Apply() and #H.appliedScales == 0)
    H.combat = false
    local before = reads
    assert(Suite.Installer.Apply())
    local applied = chosen or not keep and own
    assert(#H.appliedScales == (applied and 1 or 0) and #H.reported == 0, H.reported[1])
    if applied then assert(H.appliedScales[1].global.scale == applied) end
    if keep then assert(not frameView and MSUF_DB.player.width == 319 and MSUF_DB.general.msufUiScale == .83) end
    if native and not (keep or applied) then
        assert(firstReads == 1, "preloading the Deck preset read the native scale")
        assert(before == (quick and 1 or 2), "the scale page must reuse its preview for the hint")
        assert(reads == before + 1, "read the native target once when preparing the install")
    else
        assert(reads == 0, "native scale must not override a preserved or chosen scale")
    end
    local preset = Suite.DB.suite.resetPreset
    assert(preset.width == scene.width and preset.height == scene.height and (keep or frameView.height == preset.height))
    assert(Suite.RootDB.installation.uiScaleEnabled == (chosen ~= nil))
    local chat, reset = Suite.DB.suite.modules.chat, Suite.Presets.PageDefaults().chat
    for _, key in ipairs({ "windowY", "windowWidth", "windowHeight" }) do
        assert(chat[key] == scene.chat.config[key] and reset[key] == chat[key], "Deck reset mismatch: " .. key)
    end
    assert(chat.windowY >= 0 and chat.windowY + chat.windowHeight <= height, "Deck chat clipped")
    if expected == 1 then assert(chat.windowY == 496 and chat.windowWidth == 411 and chat.windowHeight == 214) end
end

-- Pixel perfect follows the current display, including changes while the setup stays open.
local function CheckPixel(forever)
    local screen = { root = root, forever = forever, uiScale = .8, uiWidth = 960 * 16 / 9, uiHeight = 960,
        physicalWidth = 2560, physicalHeight = 1440 }
    local Suite = H.Setup(screen)
    local saved, reads = MSUF_GetPixelPerfectScale, 0
    MSUF_GetPixelPerfectScale = function()
        reads = reads + 1
        local _, height = GetPhysicalScreenSize()
        return 768 / height
    end
    local window = H.Open(Suite, nil, false, "deck")
    local tile, tab = window.presets[1], window.steps[5]
    local row = window.review[forever and 5 or 6]
    local function CheckView(review)
        local expected = 768 / screen.physicalHeight
        local label = ("%.2f%%"):format(100 * expected)
        assert(window.layoutPreview.viewport.scale == expected and
            math.abs(window.layoutPreview.layoutScene.height - screen.physicalHeight) < .001, "stale pixel viewport")
        assert(tab.detail:GetText() == label, "pixel step and preview disagree")
        if review then
            assert(row:IsVisible() and row.detail:GetText() == label, "review retained the previous screen's pixel scale")
        else
            assert(window.scaleLabel:GetText() == label and window.scaleSlider:GetValue() == expected, "stale pixel slider")
            assert(tile.value:GetText() == ("%.0f%%"):format(100 * expected), "stale pixel tile")
            assert(window.dockTitle:GetText() == "UI scale: " .. label and
                window.dockText:GetText():find("Install sets it to " .. label, 1, true), "stale pixel hint")
        end
        assert(#H.appliedScales == 0 and UIParent:GetScale() == .8, "pixel preview wrote the scale")
    end
    assert(reads == 0, "inactive pixel scale read on the preset step")
    H.Click(tab)
    H.Click(window.scaleToggle)
    local before = reads
    H.Click(tile)
    CheckView(false)
    local selectionReads = reads - before
    screen.physicalWidth, screen.physicalHeight = 1920, 1080
    before = reads
    H.Click(window.next)
    CheckView(true)
    assert(reads == before + 1 and selectionReads == 1, "pixel selection or review read the screen more than once")
    before = reads
    H.Click(window.back)
    CheckView(false)
    assert(reads == before + 1, "returning to the scale page must resolve pixel scale once")
    screen.physicalWidth, screen.physicalHeight = 1280, 768
    before = reads
    Suite.Installer.Refresh()
    CheckView(false)
    assert(reads == before + 1, "refresh must resolve pixel scale once")
    H.Click(window.next)
    CheckView(true)
    screen.physicalWidth, screen.physicalHeight = 2560, 1440
    before = reads
    assert(Suite.Installer.Apply())
    assert(reads == before + 1 and #H.appliedScales == 1 and #H.reported == 0, "Apply must resolve pixel scale once")
    local spec, receipt = H.appliedScales[1].global, Suite.RootDB.installation
    assert(spec.preset == "pixel" and spec.scale == 768 / 1440 and receipt.uiScale == spec.scale
        and receipt.uiScalePreset == "pixel" and Suite.DB.suite.resetPreset.height == 1440, "Apply used a stale pixel scale")
    MSUF_GetPixelPerfectScale = saved
end

for _, forever in ipairs({ false, true }) do
    for _, quick in ipairs({ false, true }) do
        CheckDeck(forever, quick, nil, 1, 1)
        CheckDeck(forever, quick, .6, 1, .6)
        CheckDeck(forever, quick, .8, 1, .8)
        CheckDeck(forever, quick, .8, nil, .8)
        CheckDeck(forever, quick, nil, nil, .6)
    end
    CheckDeck(forever, false, .6, 1, .6, true)
    CheckDeck(forever, false, .6, 1, .8, false, .8)
    CheckPixel(forever)
end
print("useful installer preview: navigation, module choices, retained frames, staged scale, review and read-only state passed")
