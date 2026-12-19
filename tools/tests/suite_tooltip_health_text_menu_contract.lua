local root = assert(arg[1], "Suite root required")
SUITE_OPTIONS_FIXTURE = true
local fixture = dofile(root .. "/tools/tests/suite_options_menu_contract.lua")
local options, suite = fixture.optionsNS, fixture.S

-- The ID key is a setting of the whole tooltip (pattern v2 registry): its old identity lands on the
-- editor's section, its row writes tooltipIDs and, since it reveals only IDs, follows the IDs switch.
local registry = options.EditorRegistry.Get("tooltipAppearance")
local key = "msufsuite.tooltipIDs.idModifier"
local setting = assert(options.ResolveTooltipMenuTarget("suite_tooltips", { settingKey = key }))
local part, group = registry.PartOf("tooltipIDs:idModifier")
assert(part.key == "tooltip" and setting.settingKey == key and setting.sectionId == registry.SectionId(part, group),
    "the shared detail key is not on the whole tooltip's section")
local rule = options.TooltipsKeys.Rule("tooltipIDs:idModifier")
local control = assert(options.RuleRow("suite_tooltips", "tooltipAppearance", rule))
assert(control.settingKey == key, "the shared detail key lost its saved setting identity")
local ids = suite.Config("tooltipIDs")
assert(not ids.enabled and options.RuleEnabled("tooltipAppearance", rule) == false,
    "the ID key stayed editable while IDs are off")
ids.enabled = true
assert(options.RuleEnabled("tooltipAppearance", rule) ~= false, "the ID key is locked while IDs are on")
control.set(2)
ids.enabled = false
assert(ids.idModifier == 2, "changing the ID key wrote another module")
assert(suite.Availability("tooltipIDs") and suite.Availability("itemCounts"), "the client's tooltip details are unavailable")
assert(options.catalog.tooltipVisibility.rules.inCombat.hidden and options.catalog.tooltipVisibility.rules.inInstances.hidden,
    "the Tooltip page offered a separate combat or instance switch")
-- The cold search: the editor's feed has the detail key on the whole tooltip and a part row per position source.
local rows = {}
assert(options.EditorSearchHost.AppendRows(rows, { key = "suite_tooltips" }, options.catalog.tooltipAppearance))
local result, sourceRows = nil, {}
for _, row in ipairs(rows) do
    if row.label == options.Tr(options.catalog.tooltipIDs.rules.idModifier.label) then result = row end
    if row.kind == "section" then sourceRows[row.label] = row end
end
assert(result and result.sectionId == setting.sectionId, "the cold search sent the detail key elsewhere")
assert(sourceRows[options.Tr("Anchor")], "missing position part in search")
for _, id in ipairs({ "worldUnit", "worldObject", "unitFrame", "uiElement" }) do
    local part, group = registry.PartOf("tooltipDetails:" .. id .. "Anchor")
    local found = false
    -- The setting is Tooltip details' own: its row names that module and its exact setting.
    for _, row in ipairs(rows) do
        if row.suiteModuleId == "tooltipDetails" and row.settingKey == "msufsuite.tooltipDetails." .. id .. "Anchor"
            and row.sectionId == registry.SectionId(part, group) and row.label == options.Tr("Position") then found = true break end
    end
    assert(part.key == "position" and group.id == id and found, "missing source position search entry " .. id)
end
local config = suite.Config("tooltipDetails")
config.enabled, config.anchor = true, 3
local Position = options.TooltipPositionPreview
local tip = { positionSource = "unitFrame" }
assert(Position.Mode(tip) == 3, "the position preview did not inherit the global corner")
config.unitFrameAnchor, config.unitFrameX, config.unitFrameY, config.unitFrameSide = 5, 21, 8, 1
tip.anchorMode, tip.anchorSource = Position.Mode(tip)
assert(tip.anchorMode == 4 and tip.anchorSource.id == "unitFrame", "the position preview used the contents instead of the source")
local function RegionWithPoints(w, h)
    return {
        SetShown = function(self, shown) self.shown = shown end,
        ClearAllPoints = function(self) self.point = nil end,
        SetPoint = function(self, ...) self.point = { ... } end,
        GetWidth = function() return w end,
        GetHeight = function() return h end,
    }
end
tip.stage, tip.frame, tip.positionReference = RegionWithPoints(580, 220), RegionWithPoints(300, 125), RegionWithPoints(24, 16)
Position.Place(tip)
assert(tip.positionReference.shown and tip.frame.point[2] == tip.positionReference and tip.frame.point[3] == "RIGHT",
    "the parent placement preview did not use the selected relative side")
assert(Position.Read(tip) == 21, "the preview read global offsets for a source override")
tip.positionSource = "uiElement"
assert(Position.Mode(tip) == 3, "source override leaked into the next selection")

do
    tip.root = { IsVisible = function() return true end }
    tip.anchorMode, tip.anchorSource = Position.Mode(tip)
    assert(not Position.CanMove(tip) and not Position.Write(tip, 10, 10), "editing an inherited anchor overwrote the shared defaults")
    tip.positionSource = "unitFrame"
    tip.anchorMode, tip.anchorSource = Position.Mode(tip)
    local x, y = Position.Drag(tip, 18, 12)
    assert(x > 21 and y > 8 and Position.Write(tip, x, y), "dragging the relative anchor did not save the offsets")
    assert(config.unitFrameX == x and config.unitFrameY == y and Position.Write(tip, 42, -15), "exact offsets did not use the dragged source")
    assert(config.unitFrameX == 42 and config.unitFrameY == -15, "exact X/Y wrote to a different anchor")

    -- What a preview handle's settings open: the part that owns the setting (pattern v2 registry).
    for setting, owner in pairs({ ["tooltipDetails:unitFrameAnchor"] = "position", ["tooltipDetails:unitThreatPercent"] = "lines",
        ["skin:theme.tooltipLayout.rule"] = "header", ["skin:theme.tooltipLayout.unitPower"] = "power",
        ["tooltipVisibility:scale"] = "tooltip" }) do
        local found = registry.PartOf(setting)
        assert(found and found.key == owner, setting .. " is not a setting of " .. owner)
    end
    local adapter = options.EditorRegistry.Module("tooltipAppearance").adapter
    assert(adapter.TargetKey({ settingKey = "msufsuite.skin.theme.tooltipLayout.rule" }) == "skin:theme.tooltipLayout.rule"
        and adapter.TargetKey({ settingKey = "msufsuite.tooltipDetails.unitThreatPercent" }) == "tooltipDetails:unitThreatPercent"
        and adapter.TargetKey({ settingKey = "msufsuite.skin.unitTooltipMode" }) == "general.unitTooltipMode",
        "an old identity does not land on its setting")
    local visibility = suite.Config("tooltipVisibility")
    visibility.enabled = true
    assert(Position.WriteScale(tip, 135) and Position.Scale(tip, true) == 135, "preview scaling did not save the live size")
end

do
    config.target, config.selfTarget, config.unitCombatStatus = true, true, true
    config.unitClassification, config.unitThreatStatus, config.unitThreatPercent = true, true, true
    config.unitTargeters = 3
    local usePanel = options.TooltipPreviewUsesPanel
    options.TooltipPreviewUsesPanel = function() return false end
    local function PreviewText()
        return { SetText = function(self, text) self.text = text end,
            SetTextColor = function(self, r, g, b) self.color = { r, g, b } end }
    end
    local detailPreview = { rows = {}, rowSettings = {} }
    for i = 1, 12 do detailPreview.rows[i] = { PreviewText(), PreviewText() } end
    local enemy = { id = "unit", enemy = true, rows = { { "Level", "56" }, { "", "" }, { "", "" } } }
    local height = options.PaintTooltipPreviewBody(detailPreview, enemy)
    assert(height == 6 * 19 and detailPreview.rows[7][2].text == "!" and detailPreview.rows[7][2].color[1] == 1,
        "the enemy preview clipped or omitted the new status details")
    assert(detailPreview.rows[8][2].text == "100%" and detailPreview.rows[9][1].text == options.Tr("Targeted by"),
        "the enemy preview omitted threat percentage or targeters")
    assert(detailPreview.rowSettings[8] == "unitThreatPercent" and detailPreview.rowSettings[9] == "unitTargeters",
        "the enemy preview rows did not retain their actual setting keys")
    detailPreview.restricted = true
    height = options.PaintTooltipPreviewBody(detailPreview, enemy)
    assert(height == 5 * 19 and detailPreview.rows[8][2].text == "100%" and detailPreview.rows[9][1].text == "",
        "restricted preview lost displayable threat or retained an unavailable targeter count")
    assert(not detailPreview.rowSettings[9], "a hidden row kept the old navigation target")
    options.TooltipPreviewUsesPanel = usePanel
end

-- A detail's sample (threat on the enemy, stack size on the consumable, the mount samples) is now the
-- part's: selecting the part shows it (suite_tooltips_basics_view_contract, real host).

local function Region(visible)
    return { visible = visible, shown = true, IsVisible = function(self) return self.visible end,
        IsShown = function(self) return self.shown end }
end

local text, selector = Region(true), Region(true)
local preview = {
    handles = { healthText = text },
    toolbar = { sample = selector },
    card = { Setting = function() return "" end },
}

local opened, title, items, combat
options.Combat = function() return combat == true end
options.AnchoredContextMenu = function(owner, populate)
    opened, items = owner, {}
    populate(owner, {
        CreateTitle = function(_, label) title = label end,
        CreateButton = function(_, label)
            items[label] = true
            return { CreateRadio = function() end }
        end,
    })
end

local function CheckOwner(expected)
    opened = nil
    assert(options.OpenTooltipHealthTextMenu(preview), "Health text menu did not open")
    assert(opened == expected, "Health text menu chose a hidden or unrelated anchor")
    assert(title == options.Tr("Health text") and items[options.Tr("Format")] and items[options.Tr("Font")],
        "Health text options were lost")
    -- The text's size is the preview's grip and exact field (geometry only in the preview).
    assert(not items[options.Tr("Font size")], "the Health text menu still sets the font size")
end

CheckOwner(text)
text.shown, text.visible = false, false
CheckOwner(selector)
text.shown = true
text.visible = false
CheckOwner(selector)
selector.visible = false
opened = nil
assert(not options.OpenTooltipHealthTextMenu(preview) and opened == nil, "Menu opened without a visible anchor")
selector.visible, combat = true, true
assert(not options.OpenTooltipHealthTextMenu(preview) and opened == nil, "Menu opened in combat")
print("suite tooltip health text menu contract passed")
