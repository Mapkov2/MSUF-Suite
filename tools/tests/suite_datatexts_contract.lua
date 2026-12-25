local root = assert(arg[1], "repository root required")
local flavor = arg[2] or "Mainline"
local H = dofile(root .. "/tools/tests/suite_minimap_harness.lua")
local reads = { fps = 0, gold = 0, durability = 0, latency = 0 }
local money, fps = 100000, 80
local homeLatency, worldLatency = 30, 50
local function SetupSources(world)
    local G = world.G
    G.GetFramerate = function() reads.fps = reads.fps + 1; return fps end
    G.GetMoney = function() reads.gold = reads.gold + 1; return money end
    -- A German client: Blizzard's coin symbols and short date are localized.
    G.GOLD_AMOUNT_SYMBOL, G.SILVER_AMOUNT_SYMBOL, G.COPPER_AMOUNT_SYMBOL = "G", "S", "K"
    G.FormatShortDate = function(day, month, year) return string.format("%02d.%02d.%d", day, month, year) end
    G.GetInventoryItemDurability = function()
        reads.durability = reads.durability + 1
        return 80, 100
    end
    G.GetGameTime = function() return 14, 3 end
    G.GetServerTime = function() return 1700000000 + world.now end
    G.GetNetStats = function() reads.latency = reads.latency + 1; return 0, 0, homeLatency, worldLatency end
    G.GetPhysicalScreenSize = function() return 1024, 768 end
    G.C_Container = {
        GetContainerNumSlots = function() return 20 end,
        GetContainerNumFreeSlots = function() return 8, 0 end,
    }
    G.UnitLevel = function() return 20 end
    G.UnitXP = function() return 200 end
    G.UnitXPMax = function() return 1000 end
    G.UnitGUID = function() return "Player-1" end
    G.UnitName = function() return "Alice", flavor == "Forever" and "Stone" or nil end
    if flavor == "Forever" then
        G.Constants = G.Constants or {}
        G.Constants.CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " }
    end
    G.GetRealmName = function() return "Realm" end
    G.MSUF_ResolveStatusbarTextureKey = function(key)
        return key == "TestTexture" and "Interface\\AddOns\\Test\\Media\\bar.tga" or nil
    end
    G.MSUF_ResolveFontKeyPath = function(key)
        return key == "TestFont" and "Interface\\AddOns\\Test\\Media\\font.ttf" or nil
    end
end
local W = H.New(root, flavor, { beforeModules = SetupSources })
local G, S = W.G, W.S
local function NativeBagFor(globals)
    local nativeBag = { shown = true }
    function nativeBag:IsShown() return self.shown end
    function nativeBag:Hide() self.shown = false end
    function nativeBag:Show()
        self.shown = true
        if self.onShow then self.onShow(self) end
    end
    function nativeBag:HookScript(script, callback)
        assert(script == "OnShow")
        self.onShow = callback
    end
    globals.BagsBar = nativeBag
    local register, unregister = globals.RegisterStateDriver, globals.UnregisterStateDriver
    globals.RegisterStateDriver = function(frame, kind, driver)
        if frame ~= nativeBag then return register(frame, kind, driver) end
        assert(frame == nativeBag and kind == "visibility" and driver == "hide")
        frame.driver = driver
    end
    globals.UnregisterStateDriver = function(frame, kind)
        if frame ~= nativeBag then return unregister(frame, kind) end
        assert(frame == nativeBag and kind == "visibility")
        frame.driver = nil
    end
    return nativeBag
end
local nativeBag = NativeBagFor(G)
-- MSUF's font comes from the shared media table and money text from the
-- shared helper; DataTexts keeps its own sign characters.
local MEDIA_FONT = "Interface\\AddOns\\Test\\Media\\MSUF.ttf"
W.Suite.MSUFMedia.font = MEDIA_FONT
local sharedMoneyText, moneyTexts = S.MoneyText, 0
S.MoneyText = function(amount)
    moneyTexts = moneyTexts + 1
    return sharedMoneyText(amount)
end
-- The client loads every file of the addon's TOC, Sources.lua included.
W.LoadAddon("MSUF_Suite_DataTexts")
local M = assert(S.instances.dataTexts)
assert(not M.bars[1] and W.Pending() == 0, "dormant DataTexts allocated a visible bar or timer")
-- The shared data timer reuses one task table per owner for every tick.
local probeTicks = 0
local function Probe() probeTicks = probeTicks + 1 end
local firstTask = S.ScheduleDataTick("probe", 1, Probe)
assert(S.ScheduleDataTick("probe", 1, Probe) == firstTask, "a data tick allocated a new task table")
W.Advance(1)
assert(probeTicks == 1 and S.ScheduleDataTick("probe", 1, Probe) == firstTask, "a rescheduled tick allocated")
firstTask:Cancel()
W.Advance(1)
assert(probeTicks == 1 and W.Pending() == 0, "a cancelled data tick still fired or kept its timer")
local defaultLook = 5
assert(S.Config("chat").look == defaultLook
    and S.Config("damageMeter").look == defaultLook
    and S.Config("dataTexts").look == defaultLook,
    "new Suite modules did not share the client default look")
-- The XP strip has a dedicated factory palette after the shared look is applied.
local xpStrip = S.Config("xpBar")
assert(xpStrip.look == 4 and xpStrip.displayStyle == W.Suite.ExperienceBarLayout.SINGLE_ROW
    and xpStrip.customFill == "367693" and xpStrip.separateTextColor and xpStrip.showRested,
    "the factory XP strip lost its single-row style")
local legacyLooks = { suite = { modules = {
    chat = { look = 2, panelColor = "14181b" },
    damageMeter = { look = 3, bgColor = "123456" },
    dataTexts = { look = 2, bar1Look = 2, bar1StyleOverride = true },
    xpBar = { look = 2 },
} } }
S.Normalize(legacyLooks)
assert(legacyLooks.suite.revision == S.MigrationRevision
    and legacyLooks.suite.lookPresetRevision == nil
    and legacyLooks.suite.modules.chat.look == 3
    and legacyLooks.suite.modules.chat.panelColor == "14181b"
    and legacyLooks.suite.modules.damageMeter.look == 4
    and legacyLooks.suite.modules.damageMeter.bgColor == "123456"
    and legacyLooks.suite.modules.dataTexts.look == 3
    and legacyLooks.suite.modules.dataTexts.bar1Look == 3
    and legacyLooks.suite.modules.xpBar.look == 3,
    "old Forever and Custom look numbers were not migrated")
S.Normalize(legacyLooks)
assert(legacyLooks.suite.modules.chat.look == 3
    and legacyLooks.suite.modules.damageMeter.look == 4,
    "look migration changed the same profile twice")
if flavor == "Forever" then
    local footer = S.Config("dataTexts")
    assert(footer.enabled and footer.bar1Point == 9 and footer.bar1X == -20 and footer.bar1Width == 340
        and footer.bar1Layout == 2
        and footer.bar1Slot1 == 3 and footer.bar1Slot2 == 4 and footer.bar1Slot3 == 5,
        "Forever footer defaults are not bags, durability and clock at bottom right")
    local old = { suite = { modules = {
        dataTexts = { bar1Width = 270, bar1Layout = 1, bar1Point = 9,
            bar1X = -20, bar1Y = 20, bar1Slot1 = 3, bar1Slot2 = 4, bar1Slot3 = 5 },
        damageMeter = { windowCount = 2, w1Width = 260, w1Height = 170,
            w1X = -20, w1Y = 20, w2Width = 260, w2Height = 170,
            w2X = -20, w2Y = 210 },
        actionbars = { imported = false, enabled = true },
        chat = { look = 2, inputColor = "1a1a1b" },
        buffReminders = { borderColor = "e8b855" },
        cooldownManager = { bar_barColor = "e8b855" },
    } } }
    local previous = { 1, 1, 4, 1, 4, 6, 6, 6, 6, 6, 1, 1 }
    for i = 1, #previous do
        old.suite.modules.actionbars["bar" .. i .. "Visibility"] = previous[i]
        old.suite.modules.actionbars["bar" .. i .. "ResumeVisibility"] = previous[i] == 6 and 1 or previous[i]
    end
    S.Normalize(old)
    assert(old.suite.revision == S.MigrationRevision
        and old.suite.modules.dataTexts.bar1Width == 340
        and old.suite.modules.dataTexts.bar1Layout == 2
        and old.suite.modules.dataTexts.bar1Point == 9 and old.suite.modules.dataTexts.bar1X == -20
        and old.suite.modules.damageMeter.w1Y == 60
        and old.suite.modules.damageMeter.w2Y == 250
        and old.suite.modules.actionbars.bar1Visibility == 4
        and old.suite.modules.actionbars.bar12Visibility == 4
        and old.suite.modules.actionbars.enabled == true
        and old.suite.modules.chat.inputColor == "111517"
        and old.suite.modules.buffReminders.borderColor == "d8b66a"
        and old.suite.modules.cooldownManager.bar_barColor == "d8b66a",
        "old Forever factory layout was not repaired")
    old.suite.modules.actionbars.enabled = false
    S.Normalize(old)
    assert(old.suite.modules.actionbars.enabled == false,
        "a later ActionBars disable must survive normalization")
    local custom = { suite = { modules = {
        dataTexts = { bar1Width = 300, bar1Layout = 1, bar1Point = 9, bar1X = -20, bar1Y = 20 },
        damageMeter = { windowCount = 2, w1Width = 290, w1Y = 20, w2Y = 210 },
        actionbars = { imported = true, bar1Visibility = 1 },
        chat = { look = 2, inputColor = "222222" },
        buffReminders = { borderColor = "123456" },
        cooldownManager = { bar_barColor = "654321" },
    } } }
    S.Normalize(custom)
    assert(custom.suite.modules.dataTexts.bar1Width == 300
        and custom.suite.modules.dataTexts.bar1Point == 9
        and custom.suite.modules.damageMeter.w1Width == 290
        and custom.suite.modules.actionbars.bar1Visibility == 1
        and custom.suite.modules.chat.inputColor == "222222"
        and custom.suite.modules.buffReminders.borderColor == "123456"
        and custom.suite.modules.cooldownManager.bar_barColor == "654321",
        "custom Forever layout was overwritten")
    -- The remaining contract exercises the shared event-driven FPS path and
    -- gold events with the same data sources on both client families.
    footer.bar1Slot1, footer.bar1Slot3 = 2, 6
    footer.backgroundOpacity = 82
elseif flavor == "Mainline" then
    local footer = S.Config("dataTexts")
    assert(footer.hideBlizzardBagBar == true and footer.bar1Point == 8 and footer.bar1Slot1 == 3,
        "Retail starter bar must provide a bag DataText before hiding Blizzard bags")
    local installed = { suite = { modules = { dataTexts = {
        bar1Point = 9, bar1X = 0, bar1Y = 170,
    } } } }
    S.Normalize(installed)
    assert(installed.suite.modules.dataTexts.bar1Point == 8
        and installed.suite.modules.dataTexts.bar1Y == 170,
        "old Suite DataTexts preset was not centered")
    local older = { suite = { modules = {
        dataTexts = { bar1Slot1 = 2, bar1Slot2 = 5, bar1Slot3 = 6 },
        damageMeter = { bgColor = "000000" },
    } } }
    S.Normalize(older)
    assert(older.suite.modules.dataTexts.hideBlizzardBagBar == false
        and older.suite.modules.damageMeter.look == 4,
        "existing Retail profiles lost bag access or mislabelled a custom meter")
    footer.bar1Slot1, footer.bar1Slot3 = 2, 6
end
do
    -- Every place of every bar once stored the default space around text. It moves to the bar's own (-1); the unused
    -- bars 4 to 12 must not count as customized because of it.
    local data = { barIds = "" }
    for bar = 1, 12 do for slot = 1, 6 do data["bar" .. bar .. "Slot" .. slot .. "Padding"] = 5 end end
    data.bar2Slot3Padding = 9
    local old = { suite = { revision = S.MigrationRevision - 1, modules = { dataTexts = data } } }
    S.Normalize(old)
    assert(table.concat(W.Suite.DataTextBarIDs(data), ",") == "1,2,3", "an old profile shows unused bars")
    assert(data.bar1Slot1Padding == -1 and data.bar2Slot3Padding == 9 and data.bar7Slot2Padding == -1,
        "the stored default of a place still covers its bar's space around text")
end
H.Enable(W, { infoFPS = true, infoClock = false, infoLocation = false })
local before = reads.fps
assert(S.Set("dataTexts", "enabled", true))
if nativeBag then
    assert(nativeBag.shown and nativeBag.driver == nil,
        "DataTexts must retain equipped bag buttons when no Bags replacement is running")
    nativeBag:Show()
    assert(nativeBag.shown, "DataTexts hid the bar without an equipped-bag replacement")
end
assert(S.states.dataTexts.active and M.bars[1].frame:IsShown()
    and M.bars[1].slots[1].text == "Gold: 10G"
    and M.bars[1].slots[2].text == "Durability: 80%"
    and M.bars[1].slots[3].text == "FPS: 80",
    "starter bar did not render its selected sources")
assert(M.bars[1].slots[1].label.font[1] == MEDIA_FONT,
    "DataTexts did not take MSUF's font from the shared media table")
-- Visible FPS places use aligned deadlines, one native reading, and no
-- movement, combat or pointer event reads.
local mapFPS = W.M.infoEntries.FPS
local fpsSlot = M.bars[1].slots[3]
local function TickFPS()
    W.Advance(math.floor(W.now) + 1.001 - W.now)
end
assert(reads.fps == before and W.Pending() == 1 and M.timer and W.M.infoTimer,
    "minimap and DataTexts did not share the sample and native timer")
local fpsRecord = M.values.fps
fps = 40
TickFPS()
assert(reads.fps == before + 1 and fpsSlot.text == "FPS: 40" and mapFPS.label.text == "40 FPS",
    "both displays did not update from one idle sample")
assert(M.values.fps == fpsRecord, "a changed sample allocated a new value record")
for _, context in ipairs({ M.context, W.M.context }) do
    assert(not context.callbacks.PLAYER_STOPPED_MOVING and not context.callbacks.PLAYER_STARTED_MOVING
        and not context.callbacks.UNIT_AURA and not context.frame.scripts.OnUpdate,
        "an FPS display listens to unneeded events or runs per frame")
end
do
    local samples = reads.fps
    fps = 50
    W.Advance(.1)
    W.Event("PLAYER_STARTED_MOVING")
    W.Event("PLAYER_STOPPED_MOVING")
    W.Event("ZONE_CHANGED_NEW_AREA")
    assert(reads.fps == samples and fpsSlot.text == "FPS: 40", "an event sampled visible FPS ahead of its deadline")
    TickFPS()
    assert(reads.fps == samples + 1 and fpsSlot.text == "FPS: 50" and mapFPS.label.text == "50 FPS",
        "both displays did not update while moving")

    -- Other sources pause. FPS stays on its existing shared deadline.
    W.Advance(.2)
    fps = 51
    W.Event("PLAYER_REGEN_DISABLED")
    W.combat = true
    assert(reads.fps == samples + 1, "combat start read FPS before its deadline")
    TickFPS()
    assert(reads.fps == samples + 2 and fpsSlot.text == "FPS: 51" and mapFPS.label.text == "51 FPS",
        "visible FPS places did not keep sampling together during combat")
    assert(M.activeSources.fps and not M.activeSources.durability, "combat resumed other DataText sources")
    W.combat = false
    W.Event("PLAYER_REGEN_ENABLED")
    assert(reads.fps == samples + 2, "combat end re-read a current FPS snapshot")
end
do
    local samples, tip = reads.fps, W.G.GameTooltip
    fps = 60
    W.Advance(.1)
    W.Fire(M.bars[1].frame, "OnEnter")
    W.Fire(fpsSlot, "OnEnter")
    assert(reads.fps == samples and fpsSlot.text == "FPS: 51" and tip.lines[2] == "FPS: 51",
        "hovering a DataText read FPS ahead of its deadline")
    W.Fire(fpsSlot, "OnLeave")
    W.Fire(mapFPS.button, "OnEnter")
    assert(reads.fps == samples and mapFPS.label.text == "51 FPS",
        "hovering the minimap read FPS ahead of its deadline")
    W.Fire(mapFPS.button, "OnLeave")
    W.Fire(M.bars[1].frame, "OnLeave")
    fps = W.secret
    TickFPS()
    assert(reads.fps == samples + 1 and mapFPS.label.text == "--" and fpsSlot.text == "FPS: —",
        "unavailable FPS did not clear visible counters")
    fps = 40
    TickFPS()
    assert(reads.fps == samples + 2 and mapFPS.label.text == "40 FPS" and fpsSlot.text == "FPS: 40",
        "an unavailable reading parked the FPS timer")

    local bar = M.bars[1].frame
    bar:Hide()
    W.Advance(.3)
    bar:Show()
    samples = reads.fps
    fps = 41
    TickFPS()
    assert(reads.fps == samples + 1 and mapFPS.label.text == "41 FPS" and fpsSlot.text == "FPS: 41",
        "a bar shown between minimap ticks lost the shared deadline")
    fps = 40
    TickFPS()
end
-- 2026-11-15: a read rate is compared by the whole number it shows and its severity before any
-- text is built (Standard.SAMPLES, M:UpdateSource). The same number with the same severity formats
-- nothing. The severity follows the raw rate, not the number shown: 29.6 and 30.2 both show 30, and
-- only the first is below the warning (30). A forced update still paints an unchanged value.
do
    local fpsBar, slot = M.bars[1], M.bars[1].slots[3]
    local display, displays = fpsBar.display, 0
    fpsBar.display = function(...)
        displays = displays + 1
        return display(...)
    end
    local samples, shown = reads.fps, slot.display
    local labelWrites, mapWrites = slot.label.textWrites, mapFPS.label.textWrites
    fps = 40.3
    TickFPS()
    assert(reads.fps == samples + 1, "the FPS deadline did not sample once")
    assert(displays == 0 and slot.display == shown and M.values.fps.first == 40 and W.Pending() == 1,
        "an unchanged FPS sample formatted its text again or scheduled another timer")
    assert(slot.label.textWrites == labelWrites and mapFPS.label.textWrites == mapWrites,
        "an FPS event that shows the same number wrote a text again")
    fps = 29.6
    TickFPS()
    local warned = slot.display
    assert(slot.text == "FPS: 30" and displays == 1 and warned ~= shown, "a rate below the warning did not repaint")
    fps = 30.2
    TickFPS()
    assert(slot.text == "FPS: 30" and displays == 2 and slot.display ~= warned,
        "the same whole number above the warning kept the warning colour")
    fps = 30.4
    TickFPS()
    assert(displays == 2 and W.Pending() == 1, "an unchanged FPS sample formatted its text again or scheduled another timer")
    M:UpdateSource("fps", true)
    assert(displays == 3 and slot.text == "FPS: 30", "a forced update skipped an unchanged sampled value")
    fpsBar.display = display
    fps = 40
    TickFPS()
    assert(slot.text == "FPS: 40" and reads.fps == samples + 5, "the FPS place did not follow its next deadline")
end
local bar = M.bars[1]
local textureWrites, fontWrites = 0, 0
local setTexture, setFont = bar.background.SetTexture, bar.slots[1].label.SetFont
function bar.background:SetTexture(...)
    textureWrites = textureWrites + 1
    return setTexture(self, ...)
end
bar.slots[1].label.SetFont = function(self, ...)
    fontWrites = fontWrites + 1
    return setFont(self, ...)
end
assert(S.SetMany("dataTexts", {
    backgroundTexture = "TestTexture", font = "TestFont", textOutline = 2, fontRendering = 1,
    customColors = true, backgroundColor = "123456", labelColor = "abcdef", valueColor = "fedcba",
    borderEnabled = false, accentEnabled = false, separatorEnabled = true,
    separatorSize = 2, gap = 6, padding = 8, textAlign = 1,
}))
assert(bar.background.texture == "Interface\\AddOns\\Test\\Media\\bar.tga"
    and bar.background.vertex[1] == 0x12 / 255 and bar.background.vertex[4] == .82
    and not bar.border[1]:IsShown() and not bar.accent:IsShown()
    and bar.dividers[1] and bar.dividers[1]:IsShown() and bar.dividers[1].width == 2
    and bar.slots[1].label.font[1] == "Interface\\AddOns\\Test\\Media\\font.ttf"
    and bar.slots[1].label.font[3] == "THICKOUTLINE"
    and bar.slots[1].label.justify == "LEFT"
    and bar.slots[1].label.text:find("|cffabcdefGold: |r|cfffedcba10G|r", 1, true),
    "custom texture, colors, outline, alignment or dividers were not applied")
-- Divider height is a share of its full length; a class-color switch replaces only its own color.
local fullDivider = bar.dividers[1].height
assert(S.SetMany("dataTexts", { separatorLength = 50, separatorClassColor = true, borderEnabled = true, borderClassColor = true }))
local mageR = tonumber(assert(bar.style.classHex, "no class color in the test world"):sub(1, 2), 16) / 255
assert(bar.dividers[1].height < fullDivider and math.abs(bar.dividers[1].color[1] - mageR) < .01
    and math.abs(bar.border[1].color[1] - mageR) < .01 and bar.background.vertex[1] == 0x12 / 255,
    "divider height or class colors were not applied")
assert(S.SetMany("dataTexts", { separatorLength = 100, separatorClassColor = false, borderEnabled = false, borderClassColor = false }))
assert(bar.dividers[1].height == fullDivider, "divider height did not return to the full length")
assert(S.SetMany("dataTexts", { fontRendering = 2, fontShadow = true,
    fontShadowOpacity = 65, fontShadowDistance = 2 }))
assert(bar.slots[1].label.font[3] == "THICKOUTLINE,MONOCHROME"
    and bar.slots[1].label.shadowColor[4] == 0.65
    and bar.slots[1].label.shadowOffset[1] == 2,
    "DataText Sharp font or shadow was not applied")
assert(S.Set("dataTexts", "fontRendering", 3))
assert(bar.slots[1].label.font[3] == "OUTLINE,SLUG"
    and bar.slots[1].label.shadowColor[4] == 0,
    "DataText Slug retained a shadow")
local pixelBefore = { bar1X = S.Config("dataTexts").bar1X,
    bar1Y = S.Config("dataTexts").bar1Y,
    bar1Width = S.Config("dataTexts").bar1Width,
    bar1Height = S.Config("dataTexts").bar1Height,
    bar1Layout = S.Config("dataTexts").bar1Layout,
    borderEnabled = S.Config("dataTexts").borderEnabled,
    accentEnabled = S.Config("dataTexts").accentEnabled }
G.GetPhysicalScreenSize = function() return 800, 512 end
assert(S.SetMany("dataTexts", { bar1X = 11, bar1Y = 83, bar1Width = 395,
    bar1Height = 26, bar1Layout = 1, borderEnabled = true, accentEnabled = true }))
local pixelBar = M.bars[1]
local _, _, _, px, py = pixelBar.frame:GetPoint()
assert(px == 10.5 and py == 82.5
    and pixelBar.frame.width == 394.5 and pixelBar.frame.height == 25.5
    and pixelBar.border[1].height == 1.5 and pixelBar.accent.height == 1.5,
    ("DataTexts physical grid: x=%s y=%s w=%s h=%s border=%s accent=%s")
        :format(tostring(px), tostring(py), tostring(pixelBar.frame.width),
            tostring(pixelBar.frame.height), tostring(pixelBar.border[1].height),
            tostring(pixelBar.accent.height)))
G.GetPhysicalScreenSize = function() return 1024, 768 end
W.Event("DISPLAY_SIZE_CHANGED")
assert(pixelBar.border[1].height == 1 and pixelBar.accent.height == 1,
    "DataTexts did not refresh pixel strokes after screen resolution changed")
G.UIParent:SetScale(0.5)
W.Event("UI_SCALE_CHANGED")
assert(pixelBar.border[1].height == 2 and pixelBar.accent.height == 2,
    "DataTexts did not refresh pixel strokes after UI scale changed")
G.UIParent:SetScale(1)
W.Event("UI_SCALE_CHANGED")
assert(S.SetMany("dataTexts", pixelBefore))
local styledTextureWrites, styledFontWrites = textureWrites, fontWrites
fps = 41
TickFPS()
assert(M.bars[1].slots[3].text == "FPS: 41" and textureWrites == styledTextureWrites
    and fontWrites == styledFontWrites, "sampled data update repeated cold-path texture or font styling")
fps = 40
TickFPS()
local dataMover = assert(W.movers["MSUFSuite.dataTexts/bar1"], "DataTexts bar is missing in Edit Mode")
assert(not dataMover.centerPopup, "DataTexts popup must leave the centered bar accessible for dragging")
assert(dataMover.label == "Bar 1", "Edit Mode names the bar as the Data Bars page does (its Bar name): " .. tostring(dataMover.label))
assert(S.Set("dataTexts", "bar1Name", "Raid Info"))
S.SetEditMode(true)
assert(W.movers["MSUFSuite.dataTexts/bar1"] and W.movers["MSUFSuite.dataTexts/bar1"].label == "Raid Info",
    "Edit Mode did not pick up the renamed bar label")
assert(S.Set("dataTexts", "bar1Name", "   "))
assert(W.movers["MSUFSuite.dataTexts/bar1"] and W.movers["MSUFSuite.dataTexts/bar1"].label == "Bar 1",
    "clearing bar name broke or emptied the Edit Mode mover label")
assert(S.Set("dataTexts", "bar1Name", "Bar 1"))
S.SetEditMode(false)
dataMover = assert(W.movers["MSUFSuite.dataTexts/bar1"], "DataTexts bar mover missing after rename check")
assert(#dataMover.extraControls == 4
    and dataMover.extraControls[1].id == "bar1X"
    and dataMover.extraControls[2].id == "bar1Y"
    and dataMover.extraControls[3].id == "width"
    and dataMover.extraControls[4].id == "height",
    "DataTexts popup must expose exact position, width and height")
local dataBefore = dataMover.captureState()
assert(dataMover.extraControls[4].set(34) and S.Config("dataTexts").bar1Height == 34
    and dataMover.restoreState(dataBefore)
    and S.Config("dataTexts").bar1Height == dataBefore.values.bar1Height,
    "DataTexts popup height must apply and support undo")
money = 112345
W.Event("PLAYER_MONEY")
assert(M.bars[1].slots[1].text == "Gold: 11G", "gold event did not update the bar")
assert(S.Set("dataTexts", "trackAltGold", true))
-- The account total records into the one gold ledger the Bags share.
local ledger = W.Suite.RootDB.suiteBagGold and W.Suite.RootDB.suiteBagGold.characters
assert(ledger and ledger["Player-1"] and ledger["Player-1"].money == 112345 and ledger["Player-1"].account
    and W.Suite.RootDB.goldLedger == nil, "gold ledger did not capture the current character when enabled")
if flavor == "Forever" then assert(ledger["Player-1"].name:find("Alice Stone", 1, true)) end
-- Bag places open the bags with Blizzard's own bag buttons, clicked from
-- secure code: bags generated in the Suite's call leave their item buttons
-- tainted, and the next right-click on an item is refused.
local bagClicks = {}
G.OpenAllBags = function() error("OpenAllBags ran from the addon's code") end
for _, name in ipairs({ "MainMenuBarBackpackButton", "CharacterReagentBag0Slot", "CharacterBag0Slot" }) do
    W.New("Button", name, W.UIParent):SetScript("OnClick", function()
        assert(W.secure, name .. " was clicked from the addon's code")
        bagClicks[#bagClicks + 1] = name
    end)
end
local ALL_BAGS = "MainMenuBarBackpackButton CharacterReagentBag0Slot CharacterBag0Slot"
local function BagClicks(place, mouse)
    bagClicks = {}
    W.Fire(place, "OnEnter")
    local overlay = W.private.DataTextActions.overlay
    assert(overlay and overlay.shown and overlay.owner == place, "a bag place has no secure overlay")
    W.HardwareClick(overlay, mouse)
    W.Fire(overlay, "OnLeave")
    return table.concat(bagClicks, " ")
end
do
    local gold = M.bars[1].slots[1]
    assert(BagClicks(gold) == ALL_BAGS and BagClicks(gold, "RightButton") == ALL_BAGS, "the gold place did not open every bag")
    G.C_CVar.SetCVar("combinedBags", "1")
    assert(BagClicks(gold) == "MainMenuBarBackpackButton CharacterReagentBag0Slot",
        "the combined window was opened and closed again by an equipped bag's button")
    G.C_CVar.SetCVar("combinedBags", "0")
    -- The bag buttons toggle, put a held item away and follow modifiers.
    for _, case in ipairs({ "bagOpen", "cursorItem" }) do
        W[case] = true
        assert(BagClicks(gold) == "", "a bag place clicked a bag button with " .. case)
        W[case] = nil
    end
    W.modifiers.shift = true
    assert(BagClicks(gold) == "", "a shift-click on a bag place reached a bag button")
    W.modifiers.shift = nil
    assert(BagClicks(gold) == ALL_BAGS, "a refused click left the bag place dead")
end
-- A slot opens Blizzard's matching window out of combat (the character sheet
-- for durability; FPS has none) and explains its value.
-- Without Blizzard's character micro button the durability place opens the
-- window through the panel manager: ToggleCharacter would run
-- CharacterFrame's tab code inside the addon's call.
do
    local slots = M.bars[1].slots
    bagClicks = {}
    W.G.ToggleCharacter = function() error("ToggleCharacter ran from the addon's code") end
    for i = 1, 3 do W.Fire(slots[i], "OnClick", "LeftButton") end
    local panel = W.panelCalls[#W.panelCalls]
    assert(#bagClicks == 0 and #W.panelCalls == 1 and panel.frame == W.G.CharacterFrame
        and panel.shown and W.G.CharacterFrame.shown, "a DataText click did not open the durability window alone")
    W.Fire(slots[2], "OnClick", "LeftButton")
    assert(#W.panelCalls == 2 and not W.panelCalls[2].shown and not W.G.CharacterFrame.shown,
        "a second durability click did not close the character window")
    W.gameRules[W.G.Enum.GameRule.CharacterPanelDisabled] = true
    W.Fire(slots[2], "OnClick", "LeftButton")
    W.gameRules[W.G.Enum.GameRule.CharacterPanelDisabled] = nil
    assert(#W.panelCalls == 2, "the durability place opened a character window the game rules disable")
    W.combat = true
    W.Fire(slots[1], "OnClick", "LeftButton")
    W.Fire(slots[2], "OnClick", "LeftButton")
    W.combat = false
    assert(#bagClicks == 0 and #W.panelCalls == 2, "a DataText click opened a window in combat")
    local tip = W.G.GameTooltip
    W.Fire(slots[1], "OnEnter")
    assert(tip.shown and tip.owner == slots[1] and tip.lines[1] == W.Suite.DataTextSources[slots[1].sourceIndex]
        and tip.lines[2] == "Current | 11G 23S 45K", "the gold DataText tooltip did not show the full amount")
    assert(tip.lines[#tip.lines] == "Left-click: Open bags", "the gold DataText does not say what a click does: " .. tostring(tip.lines[#tip.lines]))
    W.Fire(slots[1], "OnLeave")
    assert(not tip.shown, "leaving a DataText kept its tooltip")
    local original = G.GetInventoryItemDurability
    G.GetInventoryItemDurability = function(slot)
        if slot == 1 then return 0, 100 end
        if slot == 3 then return 10, 40 end
        if slot == 5 then return 50, 50 end
        if slot == 16 then return W.secret, 100 end
    end
    G.GetInventoryItemID = function(_, slot) if slot == 1 then return 123 end end
    G.C_Item = G.C_Item or {}
    G.C_Item.GetItemNameByID = function(id) if id == 123 then return "Cracked Helm" end end
    W.Fire(slots[2], "OnEnter")
    local details = table.concat(tip.lines, "\n")
    assert(tip.owner == slots[2] and details:find("Cracked Helm | 0%", 1, true)
        and details:find("Equipment slot 3 | 25%", 1, true) and not details:find("100%", 1, true)
        and tip.lines[#tip.lines] == "Left-click: Open character",
        "Durability should identify broken and worn gear and skip new or unreadable items")
    W.Fire(slots[2], "OnLeave")
    assert(not tip.shown, "leaving Durability left its tooltip pinned")
    W.Fire(slots[2], "OnEnter")
    W.Fire(slots[2], "OnHide")
    assert(not tip.shown, "hiding Durability without OnLeave left its tooltip pinned")
    W.Fire(slots[2], "OnEnter")
    S.Apply("dataTexts")
    assert(not tip.shown, "moving or refreshing Durability left its tooltip pinned")
    G.GetInventoryItemDurability = original
    local config = M.config
    config.bar1FullScreen, config.bar2Enabled, config.bar2Slot1 = true, true, 4
    S.Apply("dataTexts")
    assert(M.bars[1].frame:GetFrameStrata() == "LOW" and M.bars[2].frame:GetFrameStrata() == "MEDIUM",
        "a full-screen bar can intercept a floating bar's hover")
    config.bar1Layer = 12
    S.Apply("dataTexts")
    assert(M.bars[1].frame:GetFrameStrata() == "MEDIUM", "auto priority overrode the explicit bar layer")
    config.bar1FullScreen, config.bar1Layer, config.bar2Enabled = false, -1, false
    S.Apply("dataTexts")
end
do
    -- A hidden place leaves the bar and keeps its data; showing it again brings the same data back.
    local slots, choice = M.bars[1].slots, M.config.bar1Slot2
    assert(S.Set("dataTexts", "bar1Slot2Hidden", true))
    assert(not slots[2]:IsShown() and slots[2].source == nil and M.config.bar1Slot2 == choice
        and slots[1]:IsShown() and slots[3]:IsShown(), "hiding a place did not take only that place off the bar")
    assert(S.Set("dataTexts", "bar1Slot2Hidden", false))
    assert(slots[2]:IsShown() and slots[2].source == "durability", "showing a hidden place did not bring its data back")
end
money = W.secret
W.Event("PLAYER_MONEY")
assert(M.bars[1].slots[1].text == "Gold: —", "secret gold was formatted")
assert(W.Suite.RootDB.suiteBagGold.characters["Player-1"].money == 112345,
    "secret gold was stored in the account ledger")
-- Before the first world entry there is no session yet.
money = 100000
W.Suite.RootDB.suiteGold = { ["Player-1"] = 999999 }
W.Suite.loginKind, W.Suite.goldSessionCaptured = nil, false
assert(S.Set("dataTexts", "bar1Slot4", 11))
assert(M.bars[1].slots[4].text == "Session: —", "session gold was shown before the first world entry")
-- An unreadable login capture: the stale saved amount is never the baseline;
-- the first public amount becomes it, stored for the Bags and a /reload.
W.Suite.loginKind = "login"
W.Event("PLAYER_MONEY")
assert(M.bars[1].slots[4].text == "Session: 0K" and W.Suite.RootDB.suiteGold["Player-1"] == 100000
    and W.Suite.goldSessionCaptured == true, "saved gold of an earlier session became the login baseline")
money = 112345
W.Event("PLAYER_MONEY")
assert(M.bars[1].slots[4].text == "Session: +1G 23S 45K",
    "session gold lost silver or copper")
money = 99901
W.Event("PLAYER_MONEY")
assert(M.bars[1].slots[4].text == "Session: −99K", "session gold loss was formatted incorrectly")
assert(moneyTexts > 0, "session gold did not use the shared S.MoneyText")
money = 100000
G.UnitGUID = function() return W.secret end
W.Event("PLAYER_MONEY")
assert(M.bars[1].slots[4].text == "Session: —", "secret character ID was inspected")
G.UnitGUID = function() return "Player-1" end
W.Event("PLAYER_MONEY")
assert(S.SetMany("dataTexts", { bar2Enabled = true, bar2Slot1 = 7, bar2Slot2 = 8 }))
S.SetEditMode(true)
assert(M.bars[2].frame:IsShown() and W.movers["MSUFSuite.dataTexts/bar2"],
    "second bar did not become movable")
S.SetEditMode(false)
assert(M.bars[2].style.valueColor == "fedcba", "second bar did not inherit the shared style")
assert(S.SetMany("dataTexts", { bar2StyleOverride = true, bar2CustomColors = true,
    bar2ValueColor = "00ff00", bar2BorderEnabled = true }))
assert(M.bars[2].style.valueColor == "00ff00" and M.bars[2].border[1]:IsShown()
    and M.bars[1].style.valueColor == "fedcba", "own bar style changed another bar")
assert(S.Set("dataTexts", "bar1Visibility", 4))
assert(M.bars[1].frame.alpha == 0, "mouseover bar was still visible")
assert(S.Set("dataTexts", "bar2Enabled", false))
assert(S.Set("minimap", "infoFPS", false))
assert(W.Pending() == 0, "hidden bars kept a sampled data timer")
-- Hidden FPS displays drop their refresh events and read nothing.
local hiddenReads = reads.fps
assert(not M.context.callbacks.PLAYER_STOPPED_MOVING and not M.context.callbacks.PLAYER_STARTED_MOVING
    and not W.M.context.callbacks.PLAYER_STOPPED_MOVING and not W.M.context.callbacks.PLAYER_REGEN_ENABLED,
    "hidden FPS displays kept their refresh events")
fps = 45
TickFPS()
W.Event("ZONE_CHANGED_NEW_AREA")
assert(reads.fps == hiddenReads, "a hidden FPS place was read")
W.Fire(M.bars[1].frame, "OnEnter")
assert(M.bars[1].frame.alpha == 1 and W.Pending() == 1 and reads.fps == hiddenReads + 1
    and M.bars[1].slots[3].text == "FPS: 45" and not M.context.callbacks.PLAYER_STOPPED_MOVING,
    "mouse entry did not read the frame rate once and arm the timer")
local rebinds, rebind = 0, M.Rebind
M.Rebind = function(...) rebinds = rebinds + 1; return rebind(...) end
M.bars[1].frame.mouseOver = true
W.Fire(M.bars[1].slots[1], "OnEnter")
W.Fire(M.bars[1].slots[1], "OnLeave")
W.Fire(M.bars[1].slots[2], "OnEnter")
W.Fire(M.bars[1].slots[2], "OnLeave")
M.bars[1].frame.mouseOver = nil
M.Rebind = rebind
assert(rebinds == 0 and M.bars[1].frame.alpha == 1 and W.Pending() == 1,
    "moving between slots of a hovered bar rebound its data sources")
W.Fire(M.bars[1].frame, "OnLeave")
assert(M.bars[1].frame.alpha == 0 and W.Pending() == 0 and not M.context.callbacks.PLAYER_STOPPED_MOVING,
    "mouse exit did not release the frame rate events")
fps = 40
-- A same-width FPS change should repaint its text without moving the bar.
do
    local savedFPS, config = fps, S.Config("dataTexts")
    local visibility, layout = config.bar1Visibility, config.bar1Layout
    assert(S.SetMany("dataTexts", { bar1Visibility = 1, bar1Layout = W.Suite.DataTextLayout.FIT }))
    local bar = M.bars[1]
    local button
    for _, slot in ipairs(bar.slots) do
        if slot.source == "fps" then button = slot break end
    end
    assert(button, "Fit-width fixture needs an FPS slot")
    local setPoint, width = button.SetPoint, button.label.GetUnboundedStringWidth
    local moves, readsWidth, size = 0, 0, 30
    button.SetPoint = function(self, ...)
        moves = moves + 1
        return setPoint(self, ...)
    end
    button.label.GetUnboundedStringWidth = function()
        readsWidth = readsWidth + 1
        return size
    end
    fps = fps + 1
    for i = 1, 3 do
        S.InvalidateSharedData("fps")
        M:UpdateSource("fps")
        fps = fps + 1
    end
    print(("Fit text, three equal widths: %d moves / %d width reads"):format(moves, readsWidth))
    assert(moves <= 1 and readsWidth == 3, "equal-width changes moved an unchanged slot")
    moves, readsWidth, size = 0, 0, 200
    S.InvalidateSharedData("fps")
    M:UpdateSource("fps")
    assert(moves == 1 and readsWidth == 1, "a new width failed to move the slot or was measured twice")
    moves, readsWidth, size = 0, 0, 250
    W.Event("PLAYER_REGEN_DISABLED")
    W.combat = true
    fps = 105
    TickFPS()
    assert(button.text == "FPS: 105" and moves == 0 and readsWidth == 0, "the combat tick changed layout or froze FPS")
    W.combat = false
    W.Event("PLAYER_REGEN_ENABLED")
    assert(moves == 1 and readsWidth == 1, "combat end did not apply the pending FPS width")
    button.SetPoint, button.label.GetUnboundedStringWidth = setPoint, width
    fps = savedFPS
    S.InvalidateSharedData("fps")
    assert(S.SetMany("dataTexts", { bar1Visibility = visibility, bar1Layout = layout }))
end

-- Auto-layout bars can relayout on value changes, so the relayout itself
-- must not allocate. The widgets are allocation-free stand-ins here.
do
    local Layout
    for index = 1, 60 do
        local name, value = debug.getupvalue(M.UpdateSource, index)
        if not name or name == "Layout" then
            Layout = value
            break
        end
    end
    assert(type(Layout) == "function", "DataTexts relayout function not found")
    local function Quiet() end
    local function Label() return 30 end
    local function Widget()
        return { ClearAllPoints = Quiet, SetPoint = Quiet, SetSize = Quiet, Show = Quiet, Hide = Quiet,
            GetStringWidth = Label, GetUnboundedStringWidth = Label }
    end
    local config = S.Config("dataTexts")
    local layout = config.bar1Layout
    local bar = { prefix = "bar1", widthKey = "bar1Width", heightKey = "bar1Height", layoutKey = "bar1Layout",
        style = { gap = 6, padding = 8, separatorEnabled = true, separatorSize = 2, separatorLength = 100 },
        frame = { GetWidth = function() return config.bar1Width end, SetWidth = Quiet },
        slots = {}, dividers = {} }
    for slot = 1, 6 do
        local button = Widget()
        button.source, button.label = "fps", Widget()
        bar.slots[slot], bar.dividers[slot] = button, Widget()
    end
    for _, mode in ipairs({ 1, 2 }) do
        config.bar1Layout = mode
        Layout(bar)
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 200 do Layout(bar) end
        local grown = collectgarbage("count") - before
        collectgarbage("restart")
        assert(grown < 1, "a DataTexts relayout allocated tables (" .. grown .. " KB for 200 relayouts)")
    end
    config.bar1Layout = layout
end
-- "Space around text" of all bars or of a bar's own style reaches every place without its own value.
do
    local config, saved = S.Config("dataTexts"), {}
    for _, key in ipairs({ "padding", "bar1Padding", "bar1StyleOverride", "bar1Layout", "bar1Width", "bar1Slot1Padding",
        "bar1Slot2", "bar1Slot2Currency" }) do saved[key] = config[key] end
    local currency = G.C_CurrencyInfo
    G.C_CurrencyInfo = { GetCurrencyInfo = function() return { name = "Honor", quantity = 120, iconFileID = 1455894, discovered = true } end }
    assert(S.SetMany("dataTexts", { padding = 5, bar1StyleOverride = false, bar1Layout = W.Suite.DataTextLayout.FIT, bar1Width = 180,
        bar1Slot2 = W.Suite.DataTextSourceIndex.currency, bar1Slot2Currency = 1191 }))
    local bar = M.bars[1]
    local slot, narrow = bar.slots[1], bar.frame:GetWidth()
    assert(slot.layoutPadding == 5 and slot.labelInset == 5, "the default space around text changed")
    assert(S.Set("dataTexts", "padding", 15))
    assert(slot.layoutPadding == 15 and slot.labelInset == 15 and bar.frame:GetWidth() > narrow,
        "the shared space around text did not reach a place")
    assert(bar.slots[2].extra.padding == 15, "a place with icons ignored the shared space around text")
    local preview = { Suite = W.Suite, Tr = function(text) return text end }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/DataTexts/DataTextsPreviewData.lua"))("MSUF_Suite_Options", preview)
    local entries = { { block = "bar1Slot1", textWidth = 400 } }
    preview.DataTextsPreviewData.Layout(entries, config, 1, W.Suite.DataTextEffectiveStyle(config, 1), 1, 1000)
    assert(entries[1].length == 430, "the preview ignored the shared space around text")
    assert(S.SetMany("dataTexts", { bar1StyleOverride = true, bar1Padding = 12 }))
    assert(slot.layoutPadding == 12, "a bar's own space around text did not reach a place")
    for _, own in ipairs({ 9, 0 }) do
        assert(S.Set("dataTexts", "bar1Slot1Padding", own))
        assert(slot.layoutPadding == own, "a place lost its own space around text")
    end
    assert(S.SetMany("dataTexts", saved))
    G.C_CurrencyInfo = currency
end
assert(S.Set("dataTexts", "enabled", false))
if nativeBag then
    assert(nativeBag.shown and not nativeBag.driver,
        "disabling DataTexts did not restore Blizzard's bag bar")
end
assert(not M.bars[1].frame:IsShown() and not M.bars[2].frame:IsShown()
    and not M.context.callbacks.PLAYER_MONEY,
    "disabling DataTexts left a frame or money event active")
assert(W.Pending() == 0, "disabled information displays kept a timer")
-- New choices append to the existing index table so saved slot selections
-- retain their meaning. The date and combined place share one timer.
G.date = function(format)
    assert(format == "*t", "the Date place did not read the local date parts")
    return { day = 26, month = 9, year = 2026, hour = 15, min = 3, sec = 20 }
end
assert(S.SetMany("dataTexts", { bar1Slot1 = 12, bar1Slot2 = 13,
    bar1Slot3 = 1, bar1Visibility = 1, valueClassColor = true }))
assert(S.Set("dataTexts", "enabled", true))
assert(M.bars[1].slots[1].text == "Date: 26.09.2026"
    and M.bars[1].slots[2].text == "FPS / World: 40 / 50 ms"
    and M.bars[1].style.valueColor == "3366cc"
    and W.Pending() == 1, "date, combined FPS/latency or class-color DataText failed")
do
    local netReads, fpsReads = reads.latency, reads.fps
    fps, worldLatency = 52, 65
    TickFPS()
    assert(reads.fps == fpsReads + 1 and reads.latency == netReads
        and M.bars[1].slots[2].text == "FPS / World: 52 / 50 ms", "the combined counter did not refresh FPS alone")
    W.Event("PLAYER_STARTED_MOVING")
    assert(reads.fps == fpsReads + 1 and reads.latency == netReads + 1
        and M.bars[1].slots[2].text == "FPS / World: 52 / 65 ms", "a latency event also sampled FPS")
    fps, worldLatency = 40, 50
    W.Advance(.1)
end
assert(S.Set("dataTexts", "enabled", false) and W.Pending() == 0,
    "new sampled sources remained active after disable")
-- The optional antique strip owns its style and values without changing the
-- other bars. Its toggles repaint in the current session on both clients.
do
    local c = S.Config("dataTexts")
    local bar1Width = c.bar1Width
    assert(S.SetMany("dataTexts", W.Suite.DataTextAntiqueFooterValues(2, c)))
    local ornate = M.bars[2]
    assert(c.bar1Width == bar1Width and c.bar2StyleOverride and c.bar2Width == 380
        and c.bar2Height == 36 and c.bar2FontSize == 11 and c.bar2BagBadgeSize == 38
        and c.bar2Slot1 == 3 and c.bar2Slot2 == 4 and c.bar2Slot3 == 5
        and ornate.frame:IsShown() and ornate.badge:IsShown() and ornate.gradient:IsShown()
        and not ornate.background:IsShown(), "antique footer did not apply to bar 2 alone")
    assert(ornate.slots[1].text == "Bags 60%" and ornate.slots[2].text == "Durability 80%"
        and ornate.slots[3].text == "14:03",
        "antique footer labels, used-bag percent or clock did not render")
    assert(ornate.slots[1].points[1][4] == 46 and ornate.accent.points[1][1] == "TOPLEFT"
        and ornate.dividers[1]:IsShown() and ornate.dividers[2]:IsShown(),
        "antique footer badge spacing, top line or separators did not render")
    assert(BagClicks(ornate.badge) == ALL_BAGS and ornate.badge.text == "Bags 60%",
        "antique footer badge did not open bags or show the current usage")
    -- On WoW Forever a right-click on the bags then lists the cheapest items.
    local listed
    local previous = S.instances.cheapestItem
    S.instances.cheapestItem = { active = true, OpenCandidates = function() listed = #bagClicks end }
    assert(BagClicks(ornate.slots[1]) == ALL_BAGS and not listed, "a left-click listed the cheapest items")
    assert(BagClicks(ornate.slots[1], "RightButton") == ALL_BAGS and listed == (flavor == "Forever" and #bagClicks or nil),
        "a right-click on the bags did not list the cheapest items of the opened bags on Forever alone")
    S.instances.cheapestItem = previous
    assert(S.Set("dataTexts", "bar2Slot1", 1))
    assert(M.activeSources.bags and ornate.badge.text == "Bags 60%",
        "bag badge stopped updating after its text slot was removed")
    assert(S.Set("dataTexts", "bar2Slot1", 3))
    assert(S.Set("dataTexts", "bar2BagsPercent", false))
    assert(ornate.slots[1].text == "Bags 40/100", "bag percent toggle did not repaint")
    assert(S.Set("dataTexts", "bar2BagsPercent", true))
    assert(ornate.slots[1].text == "Bags 60%", "bag percent toggle did not restore")
    assert(S.Set("dataTexts", "bar2LabelColon", true))
    assert(ornate.slots[1].text == "Bags: 60%" and ornate.slots[2].text == "Durability: 80%",
        "label punctuation toggle did not repaint")
    assert(S.Set("dataTexts", "bar2LabelColon", false))
    assert(ornate.slots[1].text == "Bags 60%", "label punctuation toggle did not restore")
    assert(S.Set("dataTexts", "bar2ClockLabel", true))
    assert(ornate.slots[3].text == "Time 14:03", "clock label toggle did not repaint")
    assert(S.Set("dataTexts", "bar2ClockLabel", false))
    assert(ornate.slots[3].text == "14:03", "clock label toggle did not restore")
    assert(S.Set("dataTexts", "bar2BagBadge", false))
    assert(not ornate.badge:IsShown() and ornate.slots[1].points[1][4] == 0,
        "bag medallion toggle did not release its layout space")
    assert(S.Set("dataTexts", "bar2BagBadge", true))
    assert(ornate.badge:IsShown() and ornate.slots[1].points[1][4] == 46,
        "bag medallion toggle did not restore its layout space")
    assert(S.Set("dataTexts", "bar2BagBadgeSize", 80))
    assert(ornate.badge.width == 80 and ornate.slots[1].points[1][4] == 88,
        "bag medallion size did not resize the icon and its content inset")
    assert(S.Set("dataTexts", "bar2BagBadgeSize", 38))
    assert(S.Set("dataTexts", "bar2BackgroundGradient", false))
    assert(not ornate.gradient:IsShown() and ornate.background:IsShown(),
        "background fade toggle did not reveal the plain background")
    assert(S.Set("dataTexts", "bar2BackgroundGradient", true))
    assert(ornate.gradient:IsShown() and not ornate.background:IsShown(),
        "background fade toggle did not restore the gradient")
    assert(S.Set("dataTexts", "bar2BackgroundFadeColor", "224466"))
    assert(ornate.gradient.gradient[2][1] == 0x22 / 255,
        "background fade color did not repaint")
    assert(S.Set("dataTexts", "bar2SeparatorEnabled", false))
    assert(not ornate.dividers[1]:IsShown() and not ornate.dividers[2]:IsShown(),
        "separator toggle did not hide the dividers")
    assert(S.Set("dataTexts", "bar2SeparatorEnabled", true))
    assert(ornate.dividers[1]:IsShown() and ornate.dividers[2]:IsShown(),
        "separator toggle did not restore the dividers")
    assert(S.Set("dataTexts", "bar2AccentPosition", 1))
    assert(ornate.accent.points[1][1] == "BOTTOMLEFT", "accent position toggle did not repaint")
    assert(S.Set("dataTexts", "bar2AccentPosition", 2))
    assert(ornate.accent.points[1][1] == "TOPLEFT", "accent position toggle did not restore")
    assert(S.Set("dataTexts", "bar2Enabled", false))
end
-- A minimap footer can reserve space for both performance values while
-- keeping the map edge and separators stationary.
do
    local ns = W.Suite
    assert(S.SetMany("dataTexts", { bar1Width = 250, bar1Layout = 1, bar1StyleOverride = true,
        bar1BagBadge = false, bar1Gap = 0, bar1Slot1 = ns.DataTextSourceIndex.gold,
        bar1Slot2 = ns.DataTextSourceIndex.durability, bar1Slot3 = ns.DataTextSourceIndex.bags,
        bar1Slot4 = ns.DataTextSourceIndex.fpsLatency, bar1Slot5 = 1, bar1Slot6 = 1,
        bar1Slot1Weight = 80, bar1Slot2Weight = 75, bar1Slot3Weight = 100, bar1Slot4Weight = 145 }))
    local footer = M.bars[1]
    local slots = footer.slots
    assert(math.abs(footer.frame:GetWidth() - 250) <= 1 and slots[4]:GetWidth() > 88
        and slots[1]:GetWidth() < 53 and slots[3]:GetWidth() < slots[4]:GetWidth(),
        "fixed width did not reserve room for the performance values")
    local widths = ns.DataTextMoveSlotValues(S.Config("dataTexts"), 1, 4, 2)
    assert(widths.bar1Slot2Weight == 145 and widths.bar1Slot4Weight == 100,
        "moving a place left its relative width behind")
    assert(S.SetMany("dataTexts", { bar1Slot1Weight = 100, bar1Slot2Weight = 100, bar1Slot3Weight = 100,
        bar1Slot4Weight = 100 }))
    assert(math.abs(slots[1]:GetWidth() - slots[4]:GetWidth()) <= 1,
        "ordinary fixed width places no longer share the space evenly")
end
-- Reference strip: independent Home/World samples, trusted symbols and gold FPS.
assert(S.SetMany("dataTexts", { enabled = true, bar1Enabled = true, bar1StyleOverride = true,
    bar1Layout = 2, bar1Visibility = 1, bar1CustomColors = true, bar1ValueColor = "ffffff",
    bar1AccentColor = "ffd54a", bar1ValueClassColor = false, bar1ShowLabels = false,
    bar1SourceIcons = true, bar1FpsAccent = true,
    bar1Slot1 = W.Suite.DataTextSourceIndex.homeLatency, bar1Slot2 = 7, bar1Slot3 = 6,
    bar1Slot4 = 9, bar1Slot5 = 4, bar1Slot6 = 1 }))
local strip = M.bars[1].slots
assert(strip[1].text == "30 ms" and strip[2].text == "50 ms", "Home and World latency were conflated")
assert(strip[1].display:find("Home.tga", 1, true) and strip[2].display:find("World.tga", 1, true))
assert(strip[3].display:find("|cffffd54a", 1, true) and strip[3].display:find(" fps", 1, true))
assert(strip[4].display:find("Location.tga", 1, true) and strip[5].display:find("Durability.tga", 1, true))
assert(not strip[1].extra and not strip[2].extra, "standard source clicks changed to broker actions")
-- Latency has no timer either: Home and World share one client read per event
-- and warn from their own value.
do
    local netReads, fpsReads, limit = reads.latency, reads.fps, S.Config("dataTexts").latencyWarning
    homeLatency, worldLatency = limit - 1, limit
    W.Advance(600)
    assert(reads.latency == netReads and reads.fps == fpsReads + 1 and strip[1].text == "30 ms" and W.Pending() == 1,
        "idle latency places read the client alongside the FPS deadline")
    W.Event("PLAYER_STARTED_MOVING")
    assert(reads.latency == netReads + 1 and reads.fps == fpsReads + 1,
        "a movement event did not read only one latency sample for every latency place")
    assert(strip[1].text == (limit - 1) .. " ms" and strip[2].text == limit .. " ms"
        and M.values.homeLatency.severity == nil and M.values.latency.severity == "bad",
        "latency places did not follow the event or lost their own warning")
    homeLatency, worldLatency = 30, 50
    W.Advance(.1)
    W.Fire(strip[2], "OnEnter")
    assert(reads.latency == netReads + 2 and strip[1].text == "30 ms" and strip[2].text == "50 ms"
        and M.values.latency.severity == nil, "the pointer on a latency place did not read it")
    W.Fire(strip[2], "OnLeave")
end
assert(S.Set("dataTexts", "bar1SourceIcons", false))
assert(not M.bars[1].slots[1].display:find("|T", 1, true), "old icon markup remained after disabling")
assert(S.Set("dataTexts", "enabled", false) and W.Pending() == 0)
-- Today's source observes the recorded day after PLAYER_MONEY dispatch.
do
    local NS, start = W.Suite, W.now
    local beforeMidnight = os.time({ year = 2026, month = 11, day = 7, hour = 23, min = 59, sec = 58 })
    G.date, G.time = os.date, os.time
    G.GetServerTime = function() return beforeMidnight + math.floor(W.now - start) end
    assert(NS.ClearCharacterGold())
    local package = { NS = NS, Suite = S, BagsModule = { active = true, config = { showGoldHistory = true } } }
    setfenv(assert(loadfile(root .. "/MSUF_Suite_Bags/Finance.lua")), G)("MSUF_Suite_Bags", package)
    local finance = package.BagFinance
    money = 100000
    finance.Record()
    NS.GoldLedger.SetHistoryRecording(true)
    assert(S.SetMany("dataTexts", { enabled = true, trackAltGold = false, bar1Slot1 = NS.DataTextSourceIndex.todayGold,
        bar1Slot2 = 1, bar1Slot3 = 1, bar1Slot4 = 1, bar1Slot5 = 1, bar1Slot6 = 1 }))
    local slot = M.bars[1].slots[1]
    assert(slot.text == "0K", "Today did not use the current character's local day")
    local recorder = G.CreateFrame("Frame")
    recorder:SetScript("OnEvent", finance.Record)
    recorder:RegisterEvent("PLAYER_MONEY")
    money = 95900
    W.Event("PLAYER_MONEY")
    W.Advance(0.1)
    assert(slot.text == "−41S" and M.values.todayGold.severity == "bad", "Today lost the first purchase or its loss color")
    W.Fire(slot, "OnEnter")
    local tooltip = table.concat(G.GameTooltip.lines, "\n")
    assert(tooltip:find("Earned today | 0K", 1, true) and tooltip:find("Spent today | 41S", 1, true)
        and tooltip:find("Net today | −41S", 1, true), "the tooltip did not separate earnings, spending and net gold")
    W.Fire(slot, "OnLeave")
    money = 112345
    W.Event("PLAYER_MONEY")
    money = 110000
    W.Event("PLAYER_MONEY")
    W.Advance(0.1)
    assert(slot.text == "+1G", "Today did not subtract the full day's spending")
    W.Advance(2)
    W.Advance(0.1)
    assert(slot.text == "0K", "Today kept yesterday's gold across idle midnight")
    money = 110001
    W.Event("PLAYER_MONEY") -- Queue a refresh immediately before combat.
    W.Event("PLAYER_REGEN_DISABLED")
    W.combat = true
    local goldReads, paints = reads.gold, moneyTexts
    money = 110002
    W.Event("PLAYER_MONEY")
    W.Advance(0.1)
    assert(reads.gold == goldReads + 1 and moneyTexts == paints and W.Pending() == 0 and slot.text == "0K",
        "Today did work in combat beyond the existing gold recorder")
    W.combat = false
    W.Event("PLAYER_REGEN_ENABLED")
    W.Advance(0.1)
    assert(slot.text == "+2K", "Today lost combat gold at regen")
    finance.observed, money = nil, 111000
    W.Event("PLAYER_MONEY")
    W.Advance(0.1)
    assert(slot.text == "+2K", "Today lost saved income or counted a balance change while logged out")
    local stamp = os.time({ year = 2026, month = 11, day = 8, hour = 23, min = 59, sec = 59 })
    G.GetServerTime = function() return stamp end
    W.Event("PLAYER_REGEN_DISABLED")
    W.combat = true
    money = 111005
    W.Event("PLAYER_MONEY")
    stamp, money = stamp + 1, 111008
    W.Event("PLAYER_MONEY")
    assert(slot.text == "+2K", "the display changed during a fight across midnight")
    W.combat = false
    W.Event("PLAYER_REGEN_ENABLED")
    W.Advance(0.1)
    assert(slot.text == "+3K", "the gold recorder merged gains across midnight in combat")
    NS.GoldLedger.SetHistoryRecording(false)
    assert(slot.text == "—" and W.Pending() == 0, "Today kept a value or timer with history disabled")
    assert(S.Set("dataTexts", "enabled", false))
    recorder:UnregisterAllEvents()
end
-- The shared painter keeps the preview's already-formatted bag percentage.
do
    local preview = { Suite = W.Suite, Tr = function(text) return text end }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/DataTexts/DataTextsPreviewData.lua"))("MSUF_Suite_Options", preview)
    local style = W.Suite.DataTextEffectiveStyle(S.Config("dataTexts"), 1)
    style.bagsPercent = true
    local text = preview.DataTextsPreviewData.Text("bags", style, {}, "bar1Slot1")
    assert(text:find("60%", 1, true), "bag preview replaced its sample with the missing-value mark")
    local dynConfig = { bar1Slot1TextColorMode = W.Suite.DataTextPlaceColorMode.DYNAMIC }
    local dynPreview = preview.DataTextsPreviewData.Text("bags", style, dynConfig, "bar1Slot1")
    assert(dynPreview:find("|cff4cd964", 1, true) and dynPreview:find("60%", 1, true),
        "bag preview lost its dynamic color in percent mode: " .. tostring(dynPreview))
    local dynStyle = W.Suite.DataTextSlotStyle(style, dynConfig, "bar1Slot1")
    for _, case in ipairs({ { 31, "4cd964" }, { 30, "ffd447" }, { 16, "ffd447" }, { 15, "ff5252" } }) do
        local raw, pct = case[1] .. "/100", (100 - case[1]) .. "%"
        local _, colored = W.Suite.FormatDataText("Bags", raw, nil, dynStyle, "bags", pct)
        assert(colored:find("|cff" .. case[2] .. pct, 1, true),
            ("bag percent %s lost dynamic color %s: %s"):format(pct, case[2], tostring(colored)))
    end
    local plain = W.Suite.FormatDataText("Bags", "unknown", nil, style, "bags")
    assert(plain == "\226\128\148", "unknown bag values lost the existing missing-value mark")
    -- Each place decides its own data name, whatever the bar's Labels and the clock's "Time" say.
    local SHOW, HIDE = W.Suite.DataTextPlaceLabelMode.SHOW, W.Suite.DataTextPlaceLabelMode.HIDE
    local Text = preview.DataTextsPreviewData.Text
    style.showLabels, style.clockLabel = true, false
    assert(Text("fps", style, {}, "bar1Slot1"):find("FPS", 1, true), "bar names stopped showing by default")
    assert(not Text("fps", style, { bar1Slot1LabelMode = HIDE }, "bar1Slot1"):find("FPS", 1, true), "Hide kept the name")
    assert(Text("clock", style, { bar1Slot1LabelMode = SHOW }, "bar1Slot1"):find("Time", 1, true), "Show lost the clock's name")
    style.showLabels = false
    assert(Text("fps", style, { bar1Slot1LabelMode = SHOW }, "bar1Slot1"):find("FPS", 1, true), "Show lost to the bar's Labels")
    assert(W.Suite.DataTextPlaceShowsName(style, { bar1Slot1LabelMode = SHOW }, "bar1Slot1", "fps")
        and not W.Suite.DataTextPlaceShowsName(style, {}, "bar1Slot1", "fps"), "the switch shows the wrong state")
    assert(W.Suite.DataTextSlotStyle(style, { bar1Slot1LabelMode = HIDE }, "bar1Slot1").textColorMode == nil,
        "a name choice switched the place off the bar colors")
    -- Separate FPS/latency labels follow a place's explicit Hide without affecting sibling places.
    style.performanceLabels, style.showLabels = true, false
    local splitConfig = { bar1Slot1LabelMode = HIDE }
    local hiddenSlot = W.Suite.DataTextSlotStyle(style, splitConfig, "bar1Slot1")
    local siblingSlot = W.Suite.DataTextSlotStyle(style, splitConfig, "bar1Slot2")
    local hiddenPlain = W.Suite.FormatDataText("FPS / World", "80 / 50 ms", nil, hiddenSlot, "fpsLatency")
    local siblingPlain = W.Suite.FormatDataText("FPS / World", "80 / 50 ms", nil, siblingSlot, "fpsLatency")
    assert(not hiddenPlain:find("FPS", 1, true) and not hiddenPlain:find("MS:", 1, true),
        "Hide kept separate FPS/latency labels: " .. tostring(hiddenPlain))
    assert(siblingPlain == "FPS: 80 MS: 50" and style.performanceLabels == true,
        "Hide on place 1 altered the bar or sibling place: " .. tostring(siblingPlain))
    assert(not Text("fpsLatency", style, splitConfig, "bar1Slot1"):find("FPS", 1, true)
        and Text("fpsLatency", style, splitConfig, "bar1Slot2"):find("FPS:", 1, true),
        "preview did not follow Hide on a separate-labels FPS/latency place")
    assert(not W.Suite.DataTextPlaceShowsName(style, splitConfig, "bar1Slot1", "fpsLatency")
        and W.Suite.DataTextPlaceShowsName(style, splitConfig, "bar1Slot2", "fpsLatency")
        and W.Suite.DataTextPlaceShowsName(style, { bar1Slot1LabelMode = SHOW }, "bar1Slot1", "fpsLatency"),
        "Show data name switch disagreed with separate FPS/latency labels")
end
-- An unlocked Forever reload builds the saved bars and samples once. The
-- same bars bind their live sources at combat end without a second layout.
if flavor == "Forever" then
    local cold = H.New(root, flavor, { beforeModules = SetupSources })
    NativeBagFor(cold.G)
    cold.G.C_CVar.SetCVar("combinedBags", "1")
    cold.LoadAddon("MSUF_Suite_DataTexts")
    local core, controller = cold.Suite, cold.S
    local module = controller.instances.dataTexts
    for _, id in ipairs(core.SuiteOrder) do controller.Config(id).enabled = false end
    local config = controller.Config("dataTexts")
    config.enabled, config.bar1Enabled, config.bar2Enabled = true, true, true
    config.hideBlizzardBagBar = true
    local bags = controller.Config("bags")
    bags.enabled, bags.inventoryView = true, core.BagsView.ALL
    controller.instances.bags = { Enable = function(self) self.combinedBagConfigured = true end,
        Refresh = function() end }
    config.bar1Slot1, config.bar2Slot1 = core.DataTextSourceIndex.fps, core.DataTextSourceIndex.fps
    config.bar2LoadCondHideNoTarget = true
    local register = cold.G.RegisterStateDriver
    cold.G.RegisterStateDriver = function(frame, kind, expression)
        register(frame, kind, expression)
        if expression == "[@target,noexists] hide; show" then frame:Hide() end
    end
    cold.G.UnitAffectingCombat = function() return true end
    core.startingBeforeLockdown = true
    controller.Start()
    core.startingBeforeLockdown = nil
    assert(cold.G.BagsBar:IsShown() and cold.G.BagsBar.driver == nil,
        "DataTexts altered the native bag buttons during combat reload")
    local bar = module.bars[1]
    assert(bar and bar.frame:IsShown() and bar.slots[1].text and bar.slots[1].text:find(tostring(fps), 1, true),
        "combat reload did not lay out and paint DataTexts")
    assert(module.paused and module.activeSources.fps and module.timer and cold.Pending() == 1,
        "combat reload did not start only the visible FPS timer")
    local targetBar = module.bars[2]
    assert(not targetBar.frame:IsShown(), "no-target fixture did not hide its bar")
    cold.combat = true
    cold.Blizzard(function() targetBar.frame:Show() end)
    assert(targetBar.slots[1].text and targetBar.slots[1].text:find(tostring(fps), 1, true),
        "a secure visibility change revealed an unsampled bar during combat")
    local clears, clear = 0, bar.frame.ClearAllPoints
    bar.frame.ClearAllPoints = function(frame)
        clears = clears + 1
        clear(frame)
    end
    cold.G.UnitAffectingCombat = function() return false end
    cold.combat = false
    local shownFPS = fps
    fps = fps + 7
    cold.Advance(1)
    cold.Event("PLAYER_REGEN_ENABLED")
    assert(not module.paused and module.activeSources.fps and module.timer and clears == 0,
        "DataTexts did not resume live samples from the first layout")
    assert(bar.slots[1].text:find(tostring(fps), 1, true) and not module.context.callbacks.PLAYER_STOPPED_MOVING
        and module.due.fps, "combat visibility did not keep the FPS deadline")
    fps = shownFPS
end

-- Docking keeps the normal screen position as a fallback and publishes the
-- lowest enabled map bar to the objective tracker.
do
    local world = H.New(root, flavor, { beforeModules = SetupSources })
    world.LoadAddon("MSUF_Suite_DataTexts")
    local controller = world.S
    local config = controller.Config("dataTexts")
    config.enabled, config.bar1Enabled, config.bar2Enabled = true, true, true
    config.bar1MinimapDock, config.bar2MinimapDock = true, true
    config.bar2MinimapDockGap = 7
    H.Enable(world, { captured = true })
    world.Step()
    local module = controller.instances.dataTexts
    local first, second = module.bars[1].frame, module.bars[2].frame
    local point, relative, edge, _, gap = second:GetPoint()
    assert(point == "TOPRIGHT" and relative == first and edge == "BOTTOMRIGHT" and gap == -7)
    local _, map = first:GetPoint()
    assert(map == world.MM.host and controller.MinimapDock.Anchor(true) == second)
    assert(controller.Set("minimap", "x", -95))
    local _, moved = first:GetPoint()
    assert(moved == map, "moving the minimap broke its live footer anchor")
    assert(controller.Set("minimap", "enabled", false))
    local _, screen = first:GetPoint()
    assert(screen == world.G.UIParent and not controller.MinimapDock.Anchor(true), "undocked bars kept a released map")
    assert(controller.Set("minimap", "enabled", true))
    world.Step()
    assert(controller.MinimapDock.Anchor(true) == second)
    assert(controller.Set("dataTexts", "enabled", false))
    assert(controller.MinimapDock.Anchor(true) == world.MM.host, "disabled bars remained the tracker anchor")
end

-- Retail extra places (Mythic+ rating, Keystone, Great Vault) use their bare kind for dynamic rating/difficulty
-- colors while keeping separate bindings and styles across multiple copies.
if flavor == "Mainline" then
    local world = H.New(root, flavor, { beforeModules = function(w)
        SetupSources(w)
        w.G.C_ChallengeMode = {
            GetOverallDungeonScore = function() return 2850 end,
            GetDungeonScoreRarityColor = function() return nil end,
            GetKeystoneLevelRarityColor = function() return nil end,
            GetMapUIInfo = function() return "Ara-Kara" end,
        }
        w.G.C_MythicPlus = {
            GetOwnedKeystoneLevel = function() return 12 end,
            GetOwnedKeystoneChallengeMapID = function() return 503 end,
        }
        w.G.C_WeeklyRewards = {
            HasAvailableRewards = function() return false end,
            GetActivities = function() return { { progress = 1, threshold = 1, type = 1, index = 1 } } end,
        }
        local hasAddOn = w.Suite.Client.HasAddOn
        w.Suite.Client.HasAddOn = function(name) return name == "Blizzard_WeeklyRewards" or hasAddOn(name) end
    end })
    world.LoadAddon("MSUF_Suite_DataTexts")
    local controller, NS = world.S, world.Suite
    local idx, mode = NS.DataTextSourceIndex, NS.DataTextPlaceColorMode
    H.Enable(world, { infoFPS = false, infoClock = false, infoLocation = false })
    assert(controller.SetMany("dataTexts", {
        enabled = true, showLabels = false, valueColor = "f5f5f5",
        bar1Slot1 = idx.mythicRating, bar1Slot1TextColorMode = mode.DYNAMIC,
        bar1Slot2 = idx.keystone, bar1Slot2TextColorMode = mode.DYNAMIC,
        bar1Slot3 = idx.vault, bar1Slot3TextColorMode = mode.DYNAMIC,
        bar1Slot4 = idx.mythicRating, bar1Slot4TextColorMode = mode.BAR_DEFAULT,
        bar1Slot5 = idx.none, bar1Slot6 = idx.none,
    }))
    local bar = controller.instances.dataTexts.bars[1]
    local slots = bar.slots
    local _, expectRating = bar.display(nil, "2850", nil, slots[1].slotStyle, "mythicRating")
    local _, expectKey = bar.display(nil, "+12 Ara-Kara", nil, slots[2].slotStyle, "keystone")
    local _, expectVault = bar.display(nil, slots[3].text, nil, slots[3].slotStyle, "vault")
    assert(slots[1].display == expectRating and slots[1].display:find("|cffa335ee", 1, true),
        "Mythic+ rating dynamic color ignored: " .. tostring(slots[1].display))
    assert(slots[2].display == expectKey and slots[2].display:find("|cffff8000", 1, true),
        "Keystone dynamic color ignored: " .. tostring(slots[2].display))
    assert(slots[3].display == expectVault and slots[3].display:find("|cff1eff00", 1, true),
        "Great Vault dynamic color ignored: " .. tostring(slots[3].display))
    assert(slots[4].display:find("|cfff5f5f5", 1, true),
        "second Mythic+ rating copy did not keep its own bar-default color: " .. tostring(slots[4].display))
    assert(controller.Set("dataTexts", "enabled", false))
end

-- Dynamic color mode for Session gold and Gold today paints losses in dynamic
-- red (ff5252), not the bar's warningColor, while preserving non-dynamic mode.
do
    local NS = W.Suite
    local dynStyle = { showLabels = false, valueColor = "f5f5f5", warningColor = "ed8d80", dynamicColor = true }
    local plainStyle = { showLabels = false, valueColor = "f5f5f5", warningColor = "ed8d80" }
    for _, key in ipairs({ "sessionGold", "todayGold" }) do
        local _, lossDyn = NS.FormatDataText(nil, "\226\136\1461G", "bad", dynStyle, key)
        local _, lossPlain = NS.FormatDataText(nil, "\226\136\1461G", "bad", plainStyle, key)
        local _, gainDyn = NS.FormatDataText(nil, "+1G", nil, dynStyle, key)
        local _, zeroDyn = NS.FormatDataText(nil, "0K", nil, dynStyle, key)
        assert(lossDyn == "|cffff5252\226\136\1461G|r", key .. " dynamic loss fell back to warningColor: " .. lossDyn)
        assert(lossPlain == "|cffed8d80\226\136\1461G|r", key .. " non-dynamic loss lost warningColor: " .. lossPlain)
        assert(gainDyn == "|cff4cd964+1G|r", key .. " dynamic gain color wrong: " .. gainDyn)
        assert(zeroDyn == "|cfff5f5f50K|r", key .. " dynamic zero color wrong: " .. zeroDyn)
    end
end

-- Gold today alone requests the WoW Token market price once when enabled,
-- shows it in its tooltip once available, and adding Gold does not re-request.
if flavor == "Mainline" then
    local requests, tokenPrice = 0, nil
    local world = H.New(root, flavor, { beforeModules = function(w)
        SetupSources(w)
        w.G.C_WowTokenPublic = {
            GetCommerceSystemStatus = function() return true end,
            UpdateMarketPrice = function() requests = requests + 1 end,
            GetCurrentMarketPrice = function() return tokenPrice end,
        }
    end })
    world.LoadAddon("MSUF_Suite_DataTexts")
    local controller, NS = world.S, world.Suite
    local idx = NS.DataTextSourceIndex
    H.Enable(world, { infoFPS = false, infoClock = false, infoLocation = false })
    assert(controller.SetMany("dataTexts", {
        enabled = true, showTokenPrice = true,
        bar1Slot1 = idx.todayGold, bar1Slot2 = idx.none, bar1Slot3 = idx.none,
        bar1Slot4 = idx.none, bar1Slot5 = idx.none, bar1Slot6 = idx.none,
    }))
    assert(requests == 1, "Gold today alone did not request the WoW Token price: " .. requests)
    tokenPrice = 2500000000
    local slot = controller.instances.dataTexts.bars[1].slots[1]
    world.Fire(slot, "OnEnter")
    local tooltip = table.concat(world.G.GameTooltip.lines, "\n")
    assert(tooltip:find("250000G", 1, true), "Gold today tooltip omitted the WoW Token price: " .. tooltip)
    world.Fire(slot, "OnLeave")
    assert(controller.Set("dataTexts", "bar1Slot2", idx.gold))
    assert(requests == 1, "adding Gold requested the WoW Token price a second time: " .. requests)
    assert(controller.Set("dataTexts", "enabled", false))
end

-- Retail and WoW Forever always have the APIs DataTexts calls. The one
-- client-specific hook target (Forever's MainActionBar_InitializeMKB) is a
-- plain existence check, not a type guard.
do
    local parts = {}
    for _, name in ipairs({ "DataTexts", "Bars", "Visibility", "Movers" }) do
        local file = assert(io.open(root .. "/MSUF_Suite_DataTexts/" .. name .. ".lua", "rb"))
        parts[#parts + 1] = file:read("*a")
        file:close()
    end
    local source = table.concat(parts, "\n")
    local guarded = source:match("type%(([^)]*)%)%s*[~=]=%s*\"function\"")
    assert(not guarded, "DataTexts guards " .. tostring(guarded) .. " as if a client lacked it")
    assert(not source:find("C_Housing and", 1, true), "DataTexts guards C_Housing as if a client lacked it")
    -- GameTooltip and FontString:GetUnboundedStringWidth exist on both clients.
    local code = source:gsub("%-%-[^\n]*", "")
    local probe = code:match("(GameTooltip) and") or code:match("not (GameTooltip) or")
        or code:match("%.(GetUnboundedStringWidth) or")
    assert(not probe, "DataTexts probes " .. tostring(probe) .. " as if a client lacked it")
    -- Per-bar setting names are built once (BAR_KEYS); the event paths that
    -- sync events and visibility read them instead of concatenating keys.
    local _, enabledKeys = code:gsub('%.%. "Enabled"', "")
    local _, hideKeys = code:gsub('%.%. "LoadCondHideIn', "")
    assert(enabledKeys == 1 and hideKeys == 2, "DataTexts concatenates per-bar setting keys outside BAR_KEYS")
end
print("Suite DataTexts: starter bars, live FPS, event-driven latency, shared samples, combat, Edit Mode and disable passed: " .. flavor)
