-- The border of a reminder icon that goes from a shape back to Square: the real addon on MSUF 8.0's real icon shape
-- engine, on both clients. A shape draws the host's ring art tinted by the border color, Square a solid color on the
-- same region, so the tint of the ring must not stay on the solid color.
local root = assert(arg[1], "repository root required")
local hostRoot = root .. "/../MidnightSimpleUnitFrames-8.0/MidnightSimpleUnitFrames/"
local GOLD, BLUE, GREEN = "e8b855", "4080ff", "33cc66"

-- What a texture shows: its solid color (white for art) times the vertex color of the region, which stays when the
-- texture changes. Blizzard colors the solid white nameplate borders this way (Blizzard_NamePlates.xml and .lua).
local vertexWrites = 0
local function Drawing(region)
    local createTexture, createFontString, setTexture = region.CreateTexture, region.CreateFontString, region.SetTexture
    function region:CreateTexture(...) return Drawing(createTexture(self, ...)) end
    function region:CreateFontString(...) return Drawing(createFontString(self, ...)) end
    function region:CreateMaskTexture() return self:CreateTexture() end
    function region:AddMaskTexture(mask) self.mask = mask end
    function region:RemoveMaskTexture() self.mask = nil end
    function region:SetTexture(file, ...)
        self.solid = nil
        return setTexture(self, file, ...)
    end
    function region:SetAtlas(atlas) self.texture, self.solid = atlas, nil end
    function region:SetColorTexture(r, g, b) self.texture, self.solid = nil, { r, g, b } end
    function region:SetVertexColor(r, g, b)
        vertexWrites = vertexWrites + 1
        self.tint = { r, g, b }
    end
    function region:SetIgnoreParentScale() end
    return region
end

local function Drawn(border)
    local solid, tint, bytes = border.solid or { 1, 1, 1 }, border.tint or { 1, 1, 1 }, {}
    for i = 1, 3 do bytes[i] = math.floor(solid[i] * tint[i] * 255 + .5) end
    return ("%02x%02x%02x"):format(bytes[1], bytes[2], bytes[3])
end

local function Shows(title, button, art, color)
    local border = button.border
    assert(border.shown ~= false and not button.reminderAlertBorder, title .. ": the icon does not show its own border")
    assert(border.texture == art and (button.icon.mask ~= nil) == (art ~= nil), title .. ": wrong icon shape")
    assert(Drawn(border) == color, ("%s: border drawn %s instead of %s"):format(title, Drawn(border), color))
end

-- MSUF's icon shapes and their Suite bridge, loaded as the host's TOC does.
local function LoadHost(NS, flavor)
    local A3, shared = { _runtimeConfigGen = 1 }, { iconSkinDefault = {} }
    function A3.EnsureDB() return {}, shared end
    local MSUF = { MSUF_Auras3 = A3, Util = { InCombat = function() return false end },
        Client = { Family = "Mainline", Flavor = "Mainline", IsRetail = true, IsForever = flavor == "Forever" } }
    local providers = { MSUF_PixelLayoutRegion = function(region) return region end,
        MSUF_EventBus_Register = function() end, MSUF_EventBus_Unregister = function() end }
    dofile(root .. "/tools/tests/suite_test_support.lua").HostMediaProviders(providers, MSUF.Util)
    function MSUF.Require(name) return assert(providers[name], "unexpected dependency " .. tostring(name)) end
    for _, file in ipairs({ "Kernel/MSUF_Bootstrap", "Kernel/MSUF_Boundary", "Runtime/MSUF_BorderStyles",
        "Auras3/MSUF_Auras3_IconShape", "Auras3/MSUF_Auras3_IconSkins", "Auras3/MSUF_Auras3_IconSkins_Catalog",
        "Auras3/MSUF_Auras3_IconSkins_Host", "Runtime/MSUF_HostAPI" }) do
        assert(loadfile(hostRoot .. file .. ".lua"))("MidnightSimpleUnitFrames", MSUF)
    end
    MSUF_HostAPI = MSUF.HostAPI
    for _, name in ipairs({ "", "Anchors", "Runtime", "Bars", "Shapes" }) do
        assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge" .. name .. ".lua"))("MSUF_Suite", NS)
    end
    assert(NS.HostBridge.IconShapeArt("CIRCLE") and not NS.HostBridge.IconShapeArt("RECTANGLE"), "the Suite does not see the host's shapes")
end

local function Run(flavor)
    local quiet = print
    print = function() end
    local addon = dofile(root .. "/tools/tests/suite_buff_reminders_contract.lua")
    print = quiet
    local module, NS, S, R = addon.module, addon.namespace.NS, addon.namespace.Suite, addon.namespace.BuffReminders
    NS.Client.isForever, NS.Client.modernEquipment = flavor == "Forever", flavor ~= "Forever"
    NS.Client.ForeverBuild = function() return nil end
    C_Item.IsUsableItem = function() return true end
    LoadHost(NS, flavor)
    local createFrame = CreateFrame
    CreateFrame = function(...) return Drawing(createFrame(...)) end
    local family, revision = "square", 0
    NS.Shape.Family = function() return family end
    NS.Shape.Revision = function() return revision end

    local config = {}
    for key, value in pairs(NS.Defaults.suite.modules.buffReminders) do config[key] = value end
    config.spellIDs, config.borderColor = "777", GOLD
    module.config, module.view.host, module.view.layout = config, nil, nil
    module.active = true
    module:Enable()
    local buttons = module.view.buttons
    assert(buttons[1] and buttons[1].shown, "no missing buff shows a live icon")

    -- 1. Icon shape on the live icons: every shape the setting offers, each followed by Square.
    local function Live(title, art, color)
        for index, button in ipairs(buttons) do
            if button.shown then Shows(("%s: %s, live icon %d"):format(flavor, title, index), button, art, color) end
        end
    end
    Live("Square after login", nil, GOLD)
    for index = 2, #NS.IconShapeIds do
        local shape = NS.IconShapeIds[index]
        S.Set("buffReminders", "iconShape", index)
        Live(shape, NS.HostBridge.IconShapeArt(shape), GOLD)
        S.Set("buffReminders", "iconShape", 1)
        Live(shape .. " back to Square", nil, GOLD)
    end
    -- The border color picked afterwards, the highlight color of the border effect, and both changes at once (a profile).
    S.Set("buffReminders", "borderColor", BLUE)
    Live("a new border color on Square", nil, BLUE)
    config.reminderGlowColor = GREEN
    S.Set("buffReminders", "reminderGlow", 2)
    Live("the highlight color on Square", nil, GREEN)
    config.reminderGlow, config.iconShape = 1, 2
    S.Set("buffReminders", "borderColor", GREEN)
    config.iconShape = 1
    S.Set("buffReminders", "borderColor", GOLD)
    Live("a profile with Square and another color", nil, GOLD)

    -- 2. Icons that follow STYLE > Shapes.
    for _, shaped in ipairs({ "rounded", "slanted" }) do
        family, revision = shaped, revision + 1
        module:Refresh()
        assert(buttons[1].reminderBorderArt and buttons[1].icon.mask, flavor .. ": the icons do not follow Shapes " .. shaped)
        family, revision = "square", revision + 1
        module:Refresh()
        Live("Shapes " .. shaped .. " back to Square", nil, GOLD)
    end

    -- 3. A plain border costs no vertex color write: neither an update nor another color, size or reminder list.
    local writes = vertexWrites
    for _ = 1, 3 do module:Update("visual") end
    S.Set("buffReminders", "borderColor", BLUE)
    S.Set("buffReminders", "size", 60)
    S.Set("buffReminders", "spellIDs", "777,778")
    assert(vertexWrites == writes, flavor .. ": repaints of a square icon write the vertex color")
    Live("resized and recolored", nil, BLUE)

    -- 4. The page's preview and the icons of the raid buff overview share the painter.
    config.borderColor = GOLD
    local circle, stage = NS.HostBridge.IconShapeArt("CIRCLE"), CreateFrame("Frame", nil, UIParent)
    local overview = { view = { host = stage }, raid = { rows = { { id = 1459 } } }, config = config }
    for step, shape in ipairs({ 1, 2, 1 }) do
        config.iconShape = shape
        local art, title = shape == 2 and circle or nil, flavor .. ", step " .. step
        S.BuffRemindersDrawPreview(stage, config, true, function() end)
        assert(#stage.buffReminderPreview.view.buttons > 0, "the preview shows no icon")
        for _, button in ipairs(stage.buffReminderPreview.view.buttons) do
            if button.shown then Shows(title .. ", preview", button, art, GOLD) end
        end
        R.LayoutRaidOverview(overview)
        Shows(title .. ", raid buff overview", overview.raid.buttons[1], art, GOLD)
    end
    S.BuffRemindersReleasePreview(stage)
    module:Disable()
end

for _, flavor in ipairs({ "Mainline", "Forever" }) do Run(flavor) end
print("Buff reminder borders: every icon shape back to Square keeps the border color, live, preview and overview passed")
