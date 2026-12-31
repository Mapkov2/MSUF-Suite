local root = assert(arg[1], "repository root required")
local Secure = dofile(root .. "/tools/tests/secure_click.lua")
local combat, created, writes = false, 0, 0
local O, S = {}, {}
S.ApplyHUDLayer = dofile(root .. "/tools/tests/suite_test_support.lua").LoadPlatform(root).ApplyHUDLayer
local function Widget()
    local w = { shown = true, attributes = {} }
    function w:RegisterForClicks(...) self.clicks = { ... } end
    function w:SetAttribute(key, value)
        assert(not combat, "protected quest-item attributes changed in combat")
        writes = writes + 1
        self.attributes[key] = value
    end
    function w:Hide() self.shown = false end
    function w:IsShown() return self.shown end
    function w:Show() self.shown = true end
    function w:SetPoint() end
    function w:SetWidth() end
    function w:SetSize() end
    function w:SetText(text) self.text = text end
    function w:SetTextColor() end
    function w:SetAtlas(asset) self.atlas = asset end
    function w:SetTexture(asset) self.texture = asset end
    return w
end
UIParent = {}
S.CreateFrame = function(kind, name, parent, template)
    created = created + 1
    assert(kind == "Button" and name == "MSUFSuiteQuestItem" and parent == UIParent
        and template == "SecureActionButtonTemplate", "shortcut must use an independent native secure action")
    return Widget()
end
S.CreateFontString, S.CreateTexture = Widget, Widget
S.SetStyledFont = function() end
assert(loadfile(root .. "/MSUF_Suite_HUD/ObjectivesItems.lua"))("MSUF_Suite_Modules", { Suite = S, Objectives = O })
assert(loadfile(root .. "/MSUF_Suite_HUD/ObjectivesDetails.lua"))("MSUF_Suite_Modules", {
    NS = { IsCombatLocked = function() return combat end, HUDTextArgs = function() end }, Suite = S, Objectives = O,
})
local module = { active = true, config = {}, sources = {
    quests = { count = 2, focus = 2,
        { id = 1, group = "quests", itemLink = "item:1" }, { id = 2, group = "focused", itemLink = "item:2" } },
    world = { count = 1, { id = 3, group = "world", itemLink = "item:3" } },
} }
O.UpdateQuestItem(module)
local button = module.questItemShortcut
assert(created == 1 and button.clicks[1] == "AnyDown" and button.clicks[2] == "AnyUp", "the shortcut misses a click edge")
-- A key such as SHIFT-F acts while its modifier is still down.
for _, held in ipairs(Secure.MODIFIERS) do
    assert(Secure.Read(button.attributes, "type", "LeftButton", held) == "item"
        and Secure.Read(button.attributes, "item", "LeftButton", held) == "item:2",
        "focused item must take priority (modifier '" .. held .. "')")
    assert(not Secure.Read(button.attributes, "type", "RightButton", held), "a right click uses the quest item")
end
local function Armed() return Secure.Read(button.attributes, "item") end
local priorWrites = writes
O.UpdateQuestItem(module)
assert(writes == priorWrites and created == 1, "unchanged selection must not rewrite protected state")
module.sources.quests[2].group = "complete"
O.UpdateQuestItem(module)
assert(Armed() == "item:2" and writes == priorWrites,
    "a focused turn-in must keep the focused shortcut after moving to the complete group")
combat = true
module.sources.quests[2].itemLink = "item:4"
O.UpdateQuestItem(module)
assert(Armed() == "item:2", "combat selection must remain the last safe item")
combat = false
O.UpdateQuestItem(module)
assert(Armed() == "item:4" and created == 1, "after combat use current data on the same button")
module.sources.quests[2].itemLink = nil
O.UpdateQuestItem(module)
assert(Armed() == "item:1", "missing focused item must use the first usable tracked item")
module.sources.quests.count = 0
O.UpdateQuestItem(module)
assert(Armed() == "item:3", "world quest item must be a valid fallback")
module.config.showQuestItems = false
O.UpdateQuestItem(module)
assert(Armed() == nil, "disabled quest items must clear the action")
module.config.showQuestItems = true
O.UpdateQuestItem(module)
O.UpdateQuestItem(module, true)
assert(Armed() == nil, "module disable must clear its binding even before active flips")
local row, item, color = {}, { kind = "entry", questID = 1, group = "campaign" }, { 1, 1, 0 }
assert(O.PaintQuestIcon(module, row, item, { questIconStyle = 2 }, color) == 31 and row.questTypeGlyph.text == "C")
item.questIcon, item.questIconAtlas = "CampaignInProgressQuestIcon", true
assert(O.PaintQuestIcon(module, row, item, { questIconStyle = 3 }, color) == 31
    and row.questIcon.atlas == item.questIcon and not row.questTypeGlyph.shown)
item.questIcon, item.questIconAtlas = "Interface/GossipFrame/ActiveQuestIcon", false
O.PaintQuestIcon(module, row, item, { questIconStyle = 3 }, color)
assert(row.questIcon.texture == item.questIcon, "native texture paths must not be treated as atlases")
assert(O.PaintQuestIcon(module, row, item, { questIconStyle = 1 }, color) == 12
    and not row.questIcon.shown and not row.questTypeGlyph.shown, "off must restore ordinary text space")
print("objective shortcut priority, secure lifecycle, reuse and symbol styles passed")
