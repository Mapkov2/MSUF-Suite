local root = (arg[1] or ".") .. "/MSUF_Suite_Options/Pages/Appearance/"
local P = { TooltipPositionPreview = {}, Tr = function(s) return s end }
local errors = {}
local function Check(ok, why)
    if not ok then errors[#errors + 1] = why end
end
local function Source(name)
    local file = assert(io.open(root .. name .. ".lua"))
    local source = file:read("*a")
    file:close()
    return source
end
for _, name in ipairs({ "AppearanceTooltipPreview", "TooltipsRegistryData", "TooltipsHomesData" }) do
    assert(loadfile(root .. name .. ".lua"))("", P)
end
local preview = P.TooltipPreview
Check(preview.SAMPLES[preview.KIND_SAMPLES.unit].name() == "Thrynn", "player")
Check(preview.SAMPLES[preview.KIND_SAMPLES.creature].name() == "Boss Enemy", "enemy")
local homes = P.TooltipsHomesData.homes
Check(homes[4].sub == "Color, title, realm, font" and homes[9].sub == "Color, class color, size", "parts wording")
local labels = {}
for _, section in ipairs(P.TooltipsRegistryData) do
    for _, group in ipairs(section({ all=1, item=2, spell=4, unit=8, creature=16, quest=32, loot=64 }, 127)) do
        if group[1] == "lines" and type(group[2]) == "table" then
            for i = 2, #group do
                local entry = group[i]
                if entry.label and type(entry[2]) == "number" and entry[2] % 16 >= 8 then
                    labels[#labels + 1] = entry.label
                    Check(#entry.label <= 16, entry.label)
                end
            end
        end
    end
end
Check(table.concat(labels, ",", 1, 6) == "Item level,Specialization,Target,Guild,Guild rank,Mythic+ score", "tile order")
local function Has(file, fragment)
    Check(Source(file):find(fragment, 1, true), fragment)
end
Has("TooltipsLines", 'tile.value:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -30, -10)')
Has("TooltipsLines", 'tile.box:SetPoint("TOPRIGHT", tile, "TOPRIGHT", -4, -4)')
Has("TooltipsLines", "tile.box, tile.checkFill, tile.tick = T.MenuCheck(tile)")
Has("TooltipsAdapter", "Inspect hovered players for item level")
Has("TooltipsPreviewHooks", 'Page.ui.inspectedKey = "lines"')
Has("TooltipsLines", "function mod.adapter.HomeValue")
Has("TooltipCopy", "Reset Units")
Has("TooltipCopy", "button:SetShown(current ~= ALL_SCOPE)")
Has("TooltipsPreviewTools", "Click a part to change it")
Has("TooltipsPreviewTools", "Show me")
Has("TooltipsPreviewTools", "PreviewSnap.SetEnabled")
Has("AppearanceTooltipPreview", "snapper:Apply")
Has("AppearanceTooltipPreview", "snapper:End()")
Has("TooltipsLooks", "P.PreviewCanvas.ZoomStage(overlay, overlay, overlay.origin)")
Has("TooltipsLooks", "Animate")
Has("TooltipsLooks", "PreviewSnap.SetEnabled")
Has("TooltipsLookPictures", "Versatility")
Has("TooltipsLookPictures", 'key == "minimal"')
Has("TooltipsLookPictures", "CreateInsetVitals")
Has("AppearanceTooltipPreview", "CreateInsetVitals")
for _, value in ipairs({ "642", "Balance", "Swift Cat", "2,814", "Mapko", "Dornogal" }) do
    Has("TooltipPreviewBody", value)
end
Has("TooltipsPreviewHooks", 'key == "itemLevel"')
Has("TooltipsLines", 'titleRole = "section"')
Has("TooltipsLines", 'P.SwitchStepLabel')
Has("TooltipsLines", '"All lines"')
Check(#labels == 17, "unit line lost")
SUITE_OPTIONS_FIXTURE = true
local fixture = dofile(arg[1] .. "/tools/tests/suite_options_menu_contract.lua")
local options = fixture.optionsNS
local mod = options.EditorRegistry.Module("tooltipAppearance")
local inspect = options.TooltipsKeys.Rule("tooltipDetails:inspectHovered")
local row = options.RuleRow("suite_tooltips", "tooltipAppearance", mod.rows.Proxy(inspect))
Check(row.label == "Inspect hovered players for item level", "inspect row")
local details = fixture.S.Config("tooltipDetails")
-- Turning the costly inspect on asks first: Cancel leaves it off, Turn on writes it, turning it off never asks.
do
    local asked
    local confirm = options.Confirm
    options.Confirm = function(_, text, accept, yes) asked = { text = text, accept = accept, yes = yes } end
    details.itemLevel, details.inspectHovered = true, false
    row.set(true)
    Check(asked and asked.text:find("This costs performance", 1, true) and asked.yes == "Turn on"
        and details.inspectHovered == false, "turning inspect on did not ask first")
    if asked then asked.accept() end
    Check(details.inspectHovered == true, "Turn on did not turn inspect on")
    asked = nil
    row.set(false)
    Check(not asked and details.inspectHovered == false, "turning inspect off asked or stayed on")
    options.Confirm = confirm
end
-- The Show me samples tell the truth: item level and spec are yours always, another player's only through the
-- confirmed inspect (which works in combat too); the zone is yours and your group's only.
do
    local function Font()
        local font = { text = "" }
        function font:SetText(value) self.text = value end
        function font:SetTextColor() end
        return font
    end
    local stub = { rows = {}, nativeUnit = true }
    for i = 1, 24 do stub.rows[i] = { Font(), Font() } end
    local samples = {}
    for _, choice in ipairs(options.TooltipPreview.UnitChoices) do samples[choice[1]] = options.TooltipPreview.SAMPLES[choice[2]] end
    local function Shows(name)
        local shown = {}
        options.PaintTooltipPreviewBody(stub, samples[name])
        for _, line in ipairs(stub.rows) do shown[line[1].text] = line[2].text end
        return shown
    end
    details.enabled, details.itemLevel, details.spec, details.unitLocation = true, true, true, true
    details.inspectHovered, stub.restricted = false, false
    local you, group, other = Shows("Player"), Shows("Group member"), Shows("Other player")
    Check(you.Subzone == "The Forgegrounds" and not group.Subzone and not other.Subzone,
        "only your own sample should show a subzone")
    Check(you["Item level"] == "642" and you.Specialization and you.Zone, "your own sample lost item level, spec or zone")
    Check(not group["Item level"] and not group.Specialization and group.Zone == "Dornogal",
        "the group member showed inspect data without inspect, or lost its zone")
    Check(not other["Item level"] and not other.Specialization and not other.Zone,
        "another player showed inspect data without inspect, or a zone")
    details.inspectHovered = true
    group, other = Shows("Group member"), Shows("Other player")
    Check(group["Item level"] == "638" and group.Specialization == "Restoration" and group.Zone,
        "the group member missed the inspected item level or spec")
    Check(other["Item level"] == "638" and other.Specialization == "Restoration" and not other.Zone,
        "another player missed the inspected item level or spec, or showed a zone")
    stub.restricted = true
    local restricted = Shows("Group member")
    Check(restricted.Zone == "Dornogal" and not restricted.Subzone, "restricted group sample should show only the zone")
    Check(Shows("Other player")["Item level"] == "638" and Shows("Player")["Item level"] == "642",
        "combat restrictions dropped the inspected or your own item level")
    details.inspectHovered, stub.restricted = false, false
    local score, label = fixture.S.Config("tooltipMPlusScore"), "Mythic+ score"
    local saved = score.enabled
    score.enabled = true
    if options.Suite.Client.isForever then
        Check(not Shows("Player")[label], "the Retail score appeared on Forever")
    else
        Check(Shows("Player")[label] == "2,814" and Shows("Other player")[label] == "2,503", "missing player score")
        Check(not Shows("NPC")[label], "the NPC sample showed a player score")
        Check(not Shows("Pet")[label], "the pet sample showed a player score")
    end
    score.enabled = saved
    Check(options.TooltipPreview.SAMPLES[options.TooltipPreview.UnitChoices[3][2]].name() == "Kaelith",
        "the Other player sample is not the third Show me chip")
end
local function Count() return tonumber(mod.adapter.HomeValue(homes[5], "unit"):match("%d+")) end
details.target = true
local on = Count()
details.target = false
Check(Count() == on - 1, "line count did not follow Target")
-- The shared zoom controller must move only the layer that holds all four samples.
do
    local overlay, origin = fixture.Widget("Frame"), fixture.Widget("Frame")
    local actions = options.PreviewCanvas.ZoomStage(overlay, overlay, origin)
    local function Run(id)
        for _, action in ipairs(actions) do
            if action.id == id then return action.run() end
        end
        error("missing tooltip zoom action " .. id)
    end
    Run("zoomIn")
    Check(origin:GetScale() > 1, "tooltip overview did not zoom in")
    Run("zoomOut")
    Check(origin:GetScale() == 1, "tooltip overview did not zoom out")
    Run("zoomIn")
    Run("zoomFit")
    Check(origin:GetScale() == 1, "tooltip overview did not fit")
end
local parent = fixture.Widget("Frame")
local sample = { stage = parent, root = parent, selected = 3, kit = { list = {}, Selected = function() end } }
options.TooltipPreviewTools.Build(sample)
Check(#sample.chips == 6 and sample.hint:GetText() == "Click a part to change it", "unit controls")
local snap = options.PreviewSnap.Enabled()
sample.snap:GetScript("OnClick")(sample.snap)
Check(options.PreviewSnap.Enabled() ~= snap, "snap click")
local ctx = { key = "suite_tooltips", refreshers = {}, widgets = {}, sections = {} }
local kinds = options.TooltipKinds
mod.scope = "all"
kinds.Actions(ctx, parent, function() return {} end, {})
Check(not kinds.button:IsShown(), "copy on All")
mod.scope = "unit"
kinds.Refresh()
Check(kinds.button:GetText() == "Copy..." and kinds.reset:IsShown(), "Units header")
options.Set("tooltipDetails", "itemLevel", false)
options.Set("tooltipDetails", "target", false)
kinds.reset:GetScript("OnClick")(kinds.reset)
Check(details.itemLevel and not details.target, "Units reset changed a shared line or missed item level")
for key, count in pairs({ minimal = 0, detailed = 5, default = 3 }) do
    local holder = fixture.Widget("Frame")
    holder:SetSize(250, 160)
    local layout = { preset = key, tint = false, level = true, itemStyle = "custom" }
    local tip = options.TooltipsLookPictures.Paint(holder, layout, "item", key)
    Check(#tip.rows == count and tip.meta:IsShown(), key .. " picture")
end
local edge = fixture.Widget("Frame")
parent:SetHeight(130)
options.TooltipPreview.FitVitals(parent, { parent = edge }, 16)
Check(edge:GetHeight() == 130 and parent:GetHeight() == 154, "inset depth")
assert(#errors == 0, table.concat(errors, ", "))
print("ok tooltip pictures")
