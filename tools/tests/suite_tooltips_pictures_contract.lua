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
Has("TooltipsLooks", "PreviewToolbar.NewZoom")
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
local function Count() return tonumber(mod.adapter.HomeValue(homes[5], "unit"):match("%d+")) end
details.target = true
local on = Count()
details.target = false
Check(Count() == on - 1, "line count did not follow Target")
local parent = fixture.Widget("Frame")
local sample = { stage = parent, root = parent, selected = 3, kit = { Selected = function() end } }
options.TooltipPreviewTools.Build(sample)
Check(#sample.chips == 5 and sample.hint:GetText() == "Click a part to change it", "unit controls")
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
