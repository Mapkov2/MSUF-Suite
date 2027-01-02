-- Party castbars keep their rows for the session. A changed shared font (or one whose file got ready late) raises
-- S.FontRevision and applies every active module (Core/FontBridge.lua): the names of existing rows have to follow.
local root = assert(arg[1], "repository root required")
for _, forever in ipairs({ false, true }) do
    local fixture = dofile(root .. "/tools/tests/comfort_fixture.lua").New(root, forever)
    local S, NS = fixture.S, fixture.NS
    dofile(root .. "/tools/tests/suite_test_support.lua").QoLStyleFixture(root, S)
    S.OwnedElementLevel = dofile(root .. "/tools/tests/suite_test_support.lua").LayerPlatform(root).OwnedElementLevel
    local font, writes = "First.ttf", 0
    UIParent = fixture.Frame("Frame")
    local function Frame(...)
        local frame = fixture.Frame(...)
        for _, method in ipairs({ "SetStatusBarTexture", "EnableMouse", "SetStatusBarColor", "SetParent",
            "SetMinMaxValues", "SetValue", "SetTimerDuration", "SetTexCoord", "SetSmoothing", "SetFromAlpha", "SetToAlpha",
            "SetDuration", "Play", "Stop" }) do frame[method] = function() end end
        function frame:GetFrameLevel() return self.level or 1 end
        function frame:SetFrameLevel(level) self.level = level end
        frame.GetStatusBarTexture = function(self) return self end
        for _, method in ipairs({ "CreateTexture", "CreateFontString", "CreateAnimationGroup", "CreateAnimation" }) do
            frame[method] = function(self) return Frame("Frame", nil, self) end
        end
        return frame
    end
    S.CreateFrame, S.FontRevision = Frame, 1
    S.SetFont = function(label, path) label.font, writes = path or font, writes + 1 end
    S.PrepareIconTexture, S.QoLShapeBar = function(texture) return texture end, function() end
    S.PublicText = function(value) return value end
    NS.IsSecret = function() return false end
    NS.Safety.CanAnchor = function() return true end
    NS.Client.SupportsEvent = function() return true end
    local anchors = { party1 = Frame("Button") }
    NS.HostBridge = { CastEnhancements = function()
        return { PartyCastAnchor = function(unit) return anchors[unit] end, SetPlayerSpellCastColors = function() end }
    end }
    Enum = { StatusBarTimerDirection = {}, StatusBarInterpolation = {} }
    UnitCastingInfo = function(unit) if anchors[unit] then return "Flash Heal", "", 135907 end end
    UnitChannelInfo = function() end
    UnitCastingDuration = function() return {} end
    fixture:Load("MSUF_Suite_QualityOfLife/PartyCastbars.lua")
    local module = S.instances.castEnhancements
    module.config = { party = true, partyPosition = 1, partyHeight = 13, partyColor = "629bc0", playerColors = "" }
    module.active, module.context = true, fixture:Context()
    module.context.Cancel = function() end
    module:Enable()
    assert(module.rows.party1.label.font == "First.ttf")
    local row = module.rows.party1
    assert(row:GetFrameLevel() == anchors.party1:GetFrameLevel() + 5)
    if S.OwnedElementLevel(30, 0) then
        for _, layer in ipairs({ 30, 1, -1 }) do
            module.config.partyCastLayer = layer
            module:Refresh()
            assert(row:GetFrameLevel() == (S.OwnedElementLevel(layer, 0) or 6), "same anchor retained an old layer")
        end
    end

    font, S.FontRevision = "Second.ttf", 2
    module:Refresh()
    assert(module.rows.party1.label.font == "Second.ttf", "the name of an existing castbar kept the old font")
    local before = writes
    module:Refresh()
    assert(writes == before, "an unchanged font was set again")
    local c = module.config
    c.font, c.fontOutline, c.fontRendering = "Custom.ttf", 3, 2
    c.fontShadow, c.fontShadowOpacity, c.fontShadowDistance = true, 65, 2
    local write = S.SetFont
    S.SetFont = function(label, path, size, outline, rendering, shadow, opacity, distance)
        assert(size == 10 and outline == "THICKOUTLINE" and rendering == 2 and shadow and opacity == 65 and distance == 2)
        write(label, path)
    end
    module:Refresh()
    module:Refresh()
    assert(row.label.font == "Custom.ttf" and writes == before + 1, "an existing party cast label missed its style change")
    S.SetFont, c.font = write, ""
    -- The font can change while the module is off.
    module.active = false
    module:Disable()
    font, S.FontRevision = "Third.ttf", 3
    module.active = true
    module:Enable()
    assert(module.rows.party1.label.font == "Third.ttf", "a font changed while the module was off did not arrive")
end
print("suite_party_castbar_font_contract: ok")
