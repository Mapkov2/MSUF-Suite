-- The aura timer on Traditional Chinese clients. Blizzard_FrameXMLUtil/Localization.lua sets
-- SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD there alone, and AuraButtonMixin:OnUpdate then writes a font
-- object and a TOP point to the timer of every timed aura on every frame (live and Forever).
local root = assert(arg[1], "repository root required")
local OBJECTS = { GameFontNormalSmall = { "native.ttf", 13, "" }, GameFontHighlightSmall2 = { "native.ttf", 11, "" } }

local function Run(locale, threshold)
    GetLocale = function() return locale end
    SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD = threshold
    arg = { root, "harness" }
    local H = assert(loadfile(root .. "/tools/tests/suite_player_auras_contract.lua"))()
    local button = H.frame.auraFrames[1]
    local timer = button.Duration
    function timer:SetFontObject(name) self.font = { unpack(OBJECTS[name]) } end
    -- The client keeps one anchor per point name.
    function timer:ClearPoint(name)
        for i = #self.points, 1, -1 do if self.points[i][1] == name then table.remove(self.points, i) end end
    end
    function timer:SetPoint(point, relative, relativePoint, x, y)
        timer.ClearPoint(self, point)
        self.points[#self.points + 1] = { point, relative, relativePoint, x or 0, y or 0 }
    end
    timer:SetPoint("TOP", button.Icon, "BOTTOM")
    local native = timer.SetPoint

    local function Frame(left)
        if not SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD then return end
        local small = left > SMALLER_AURA_DURATION_FONT_MIN_THRESHOLD
        timer:SetFontObject(small and "GameFontHighlightSmall2" or "GameFontNormalSmall")
        timer:SetPoint("TOP", button, "BOTTOM", 0, small and -2 or 0)
    end
    local function Shows(font, size, point, step)
        Frame(7200)
        Frame(600)
        assert(timer.font[1] == font and timer.font[2] == size,
            ("%s: the timer shows %s at %d"):format(step, timer.font[1], timer.font[2]))
        assert(#timer.points == 1 and timer.points[1][1] == point, step .. ": the timer is not at its one anchor")
    end

    local config = H.module.config
    local ns, suite = H.private.NS, H.private.Suite
    ns.Suite, ns.GlobalFontPath = suite, suite.GlobalFontPath
    assert(loadfile(root .. "/MSUF_Suite/Core/SuiteCatalog.lua"))("MSUF_Suite", ns)
    assert(loadfile(root .. "/MSUF_Suite/Core/FontBridge.lua"))("MSUF_Suite", ns)
    suite.RGB = dofile(root .. "/tools/tests/suite_test_support.lua").LoadPlatform(root).RGB
    config.fontSize, config.timerAnchor = 22, 2
    H.module:Enable()
    Shows("modern.ttf", 22, "CENTER", "layout")
    H.frame:UpdateAuraButtons()
    Shows("modern.ttf", 22, "CENTER", "refill")
    config.fontSize, config.timerAnchor = 18, 1
    config.timerColor, config.countColor = "00ff00", "0000ff"
    config.fontOutline, config.fontRendering = 3, 2
    config.fontShadow, config.fontShadowOpacity, config.fontShadowDistance = true, 55, 2
    H.module:Refresh()
    Shows("modern.ttf", 18, "BOTTOMLEFT", "new settings")
    assert(timer.font[3] == "THICKOUTLINE,MONOCHROME" and timer.shadow[4] == .55 and timer.shadowOffset[2] == -2)
    assert(timer.color[1] == 0 and timer.color[2] == 1 and button.Count.color[2] == 0 and button.Count.color[3] == 1)
    config.fontRendering = 3
    H.module:Refresh()
    Shows("modern.ttf", 18, "BOTTOMLEFT", "slug")
    assert(timer.font[3] == "OUTLINE,SLUG" and timer.shadow[4] == 0 and timer.shadowOffset[1] == 0)
    assert((timer.SetPoint == native) == (threshold == nil), "the timer's own client hook is on the wrong clients")
    H.module:Disable()
    Shows("native.ttf", threshold and 13 or 10, "TOP", "module off")
    assert(timer.color[1] == 1 and timer.shadow[4] == 1 and timer.shadowOffset[2] == 0, "native timer styling did not return")
    H.module:Enable()
    Shows("modern.ttf", 18, "BOTTOMLEFT", "module on again")
end
Run("enUS")
Run("zhTW", 3600)
print("suite_player_auras_timer_contract: ok")
