local _, NS = ...
local B = NS.CatalogBuild.ForAddon("MSUF_Suite_QualityOfLife")
local ID, SECTION, TITLE = "xpBar", "xp_bar", "Experience Bar"
local anchors = { "Automatic" }
for _, label in ipairs(NS.AnchorLabels) do anchors[#anchors + 1] = label end
B.Add(ID, B.Texture("barTexture", "Foreground texture"), SECTION, TITLE)
B.Add(ID, B.Texture("backgroundTexture", "Background texture"), SECTION, TITLE)
B.Add(ID, B.Number("trackOpacity", "Track opacity (%)", 98, 0, 100), SECTION, TITLE)
B.Add(ID, B.Number("panelOpacity", "Panel opacity (%)", 94, 0, 100), SECTION, TITLE)
B.Add(ID, B.Texture("panelTexture", "Panel texture"), SECTION, TITLE)
local framed = { key = "displayStyle", values = { [1] = true } }
local rules = NS.SuiteCatalog[ID].rules
B.Section(ID, SECTION, TITLE, {
    B.Bool("showPetXP", "Pet XP bar", false),
    B.Bool("petText", "Current XP", true),
    B.Color("petColor", "Bar color", "9970c8"),
    B.Number("petWidth", "Bar width", 240, 80, 800, 5),
    B.Number("petHeight", "Bar height", 16, 8, 40),
    B.Choice("petPoint", "Anchor on screen", 2, NS.AnchorLabels),
    B.FrameAnchor("petFrameAnchor"),
    B.Number("petX", "Horizontal position", 0, -4000, 4000),
    B.Number("petY", "Vertical position", -64, -3000, 3000),
})
B.SurfaceGradient(ID, SECTION, TITLE, { requiresChoice = framed })
rules.panelOpacity.requiresChoice, rules.panelTexture.requiresChoice = framed, framed

for _, spec in ipairs(NS.ExperienceBarLayout.Texts) do
    local prefix = spec.prefix
    local function Label(pattern) return NS.Text(pattern):format(NS.Text(spec.label)) end
    local function Add(rule)
        rule.xpTextRole = spec.id
        B.Add(ID, rule, SECTION, TITLE)
    end
    Add(B.Font(prefix .. "Font", Label("%s: Font")))
    Add(B.Tooltip(B.Number(prefix .. "Size", Label("%s: Size"), 0, 0, 40), "0 = automatic."))
    Add(B.Choice(prefix .. "Outline", Label("%s: Outline"), 1, { "Automatic", "None", "Outline", "Thick outline" }))
    B.AddTextStyle(Add, prefix, nil, false)
    Add(B.Color(prefix .. "Color", "Text color", "", function()
        local c = NS.Suite.Config(ID)
        if c.look == 4 then return NS.RGB(c.separateTextColor and c.customText or c.customBorder) end
        local shared = NS.ChatLookPresets[c.look]
        return NS.RGB(spec.toggle and shared.tabInactiveColor or shared.tabActiveColor)
    end))
    Add(B.Choice(prefix .. "Anchor", Label("%s: Anchor"), 1, anchors))
    Add(B.Number(prefix .. "X", Label("%s: Horizontal position"), 0, -1000, 1000))
    Add(B.Number(prefix .. "Y", Label("%s: Vertical position"), 0, -1000, 1000))
    if not spec.toggle then
        Add(B.Choice(prefix .. "Visibility", Label("%s: Visibility"), 1, { "Automatic", "Shown", "Hidden" }))
    end
    if spec.id == "percent" then
        Add(B.Choice(prefix .. "Format", Label("%s: Format"), 1,
            { "Automatic", "0 decimals", "1 decimal", "2 decimals" }))
    elseif spec.id == "xp" then
        Add(B.Choice(prefix .. "Format", Label("%s: Format"), 1,
            { "Automatic", "Current / maximum", "Current XP", "Remaining XP" }))
    else
        local formats = { "Automatic", "With label", "Value only" }
        if spec.id == "level" then formats[4] = "Level and XP" end
        Add(B.Choice(prefix .. "Format", Label("%s: Format"), 1, formats))
    end
    if spec.id ~= "percent" and spec.id ~= "eta" and spec.id ~= "levelTime" then
        Add(B.Choice(prefix .. "Numbers", Label("%s: Number format"), 1,
            { "Automatic", "Short numbers", "Full numbers" }))
    end
end
