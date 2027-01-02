local _, P = ...
-- The Tooltips page (pattern v2): the shared editor (Menu/EditorShell.lua) with the Tooltips
-- registry (TooltipsRegistry*.lua), its adapter (TooltipsAdapter.lua) and the tooltip preview
-- (AppearanceTooltipPreview.lua) in the preview column. The top bar's tabs are All tooltips, then
-- the tooltip kinds (the tab decides the preview's sample); All tooltips opens on the look cards
-- (TooltipsLooks.lua); Copy settings to sits in the top bar. Without the tooltip engine (in combat, or with
-- MSUF_Suite_Tooltips off) the page is Parts | Inspector. This file also keeps the answers other
-- pages ask of the tooltip page (old section ids, moved rules, the health text menu).
local Kit, Tr, Rows, M = P.SkinPageKit, P.Tr, P.TooltipRows, P.M
local Appearance = P.Suite.TooltipAppearance
local PAGE, ID = Rows.PAGE, "tooltipAppearance"
local mod = P.EditorRegistry.Module(ID)
local adapter, registry = mod.adapter, mod.registry
-- Old section ids: favourites, links and other pages still name them; the registry's legacy
-- table places each on its part and group (TooltipsRegistry.lua).
P.TooltipBasicsSection, P.TooltipTypesSection, P.TooltipLayoutSection = Rows.basicsSection, Rows.typesSection, Rows.layoutSection
local layoutRules = { tooltipDetails = { anchor = true, growth = true }, tooltipVisibility = { scale = true } }
local Page = {}
P.TooltipsPage = Page

function P.TooltipAnchorMode(read)
    if not P.Available("tooltipDetails") or not P.Get("tooltipDetails", "enabled") then return end
    local mode = (read or P.Get)("tooltipDetails", "anchor")
    if mode == 2 or mode == 3 then return mode end
end

function P.UsesSharedTooltipAnchor()
    return P.TooltipDetailsEnabled()
end

local previewSection = PAGE .. "_preview"
local titlePositions = { x = "X", y = "Y" }
local anchorModes = { cursorX = 2, cursorY = 2, fixedX = 3, fixedY = 3 }

-- The section a registry key lives on now (<prefix><part>_<group>), or nil.
local function SectionOf(key)
    local part, group = registry.PartOf(key)
    return part and registry.SectionId(part, group) or nil
end

function P.TooltipPositionTarget(module, key)
    if module == "skin" then
        local axis = key:match("^theme%.tooltipLayout%.([xy])$")
        if axis then
            local meta = Kit.Meta(key, "tooltip_builder")
            meta.sectionId = SectionOf("skin:" .. key) or previewSection
            return meta, titlePositions[axis]
        end
    elseif module == "tooltipDetails" and anchorModes[key] then
        return P.Meta(PAGE, module, key, "setting", SectionOf(module .. ":" .. key) or previewSection),
            P.catalog[module].rules[key].label, anchorModes[key]
    end
end

function P.TooltipLayoutOwnsRule(id, key)
    local fields = layoutRules[id]
    return fields and fields[key] == true
        and P.Suite.Client.AddOnEnabled("MSUF_Suite_Tooltips") and P.Available(id) == true
end

-- An old control identity (a favourite, a link, another page's jump) on the tooltip page: the
-- setting's identity on the section of its part and group now.
function P.ResolveTooltipMenuTarget(page, target)
    if page ~= PAGE and page ~= "suite_skin" and page ~= "suite_qualityOfLife" and page ~= "opt_misc" then return end
    local key = adapter.TargetKey(target)
    if not key and page ~= "suite_qualityOfLife" then
        local control = type(target) == "table" and target.controlId or ""
        if control:match("%.theme%.item%.tooltip%.style$") then key = "itemTooltipStyle" end
    end
    local section = key and SectionOf(key)
    if not section then return end
    local kind, owner, rule = P.TooltipsKeys.Split(key)
    if page == "suite_qualityOfLife" and kind ~= "module" then return end
    if kind == "card" then
        local meta = Kit.Meta("theme.tooltipLayout." .. owner, "tooltip_builder")
        meta.sectionId = section
        return meta
    end
    if kind == "module" or kind == "own" then return P.Meta(PAGE, owner, rule, "setting", section) end
end

------------------------------------------------------------------ health text menu
local function HealthTextFormats()
    return Kit.Values({ "", "off", "percent", "value" },
        { [""] = "Default", off = "Disabled", percent = "Percentage", value = "Current / maximum" })
end

-- Right-click a bar value to change its font. The preview grips edit size and position.
function P.OpenTooltipHealthTextMenu(preview, key)
    if P.Combat() then return false end
    local power = key == "powerText"
    local owner = preview.handles[key or "healthText"]
    if not owner or not owner:IsVisible() then owner = preview.toolbar.sample end
    if not owner or not owner:IsVisible() then return false end
    local skin, card = preview.skin, preview.card
    P.AnchoredContextMenu(owner, function(_, menu)
        menu:CreateTitle(Tr(power and "Power text" or "Health text"))
        local function Options(label, field, choices)
            local group = menu:CreateButton(Tr(label))
            if group.SetScrollMode then group:SetScrollMode(325) end
            for _, entry in ipairs(choices) do
                group:CreateRadio(entry.text, function(value) return card.Setting(field) == value end,
                    function(value) Rows.Edit(skin, label, field, value) end, entry.value)
            end
        end
        if not power then Options("Format", "unitHealthTextFormat", HealthTextFormats()) end
        local font = power and "unitPowerTextFont" or "unitHealthTextFont"
        Options("Font", font, P.FontValues(card.Setting(font), "Blizzard"))
    end)
    return true
end

-- The Skinning page's cold search used to list the tooltip rows; the editor's search feed
-- (EditorSearchHost) lists every tooltip setting now, so this adds nothing.
function P.BuildTooltipSearchRows() end

------------------------------------------------------------------ page
local function CopySource()
    local card, skin = P.TooltipsKeys.Card()
    return card and { card = card, skin = skin } or nil
end

local function BuildPage(ctx)
    local skin = Appearance.Engine()
    Page.preview, Page.looks = nil, nil
    local hasPreview = skin and skin.ItemTooltipCard
    if not hasPreview and P.Combat() then
        Kit.WatchCombatEnd(PAGE)
    end
    -- The fixed corner tooltip moves in MSUF Edit Mode (the menu's own Edit Mode button), with or without the sample.
    Page.ui = P.EditorShell.Attach(ctx, { module = ID, previewMinimum = 320, title = "Tooltips", height = 660, oneRow = true,
        preview = hasPreview and function(shell, parent) return Page.Preview(shell, parent, skin) end or nil,
        actions = function(head, shell)
            if hasPreview then P.TooltipKinds.Actions(ctx, head, CopySource, shell) end
        end })
    -- The All tooltips tab opens on the look cards (TooltipsLooks.lua); they need the tooltip engine.
    if hasPreview then
        Page.looks = P.TooltipsLooks.Attach(Page.ui, mod)
        M.TrackRefresh(ctx, Page.looks.Refresh)
    end
end

-- The card's Reset covers the tooltip look, not the Shape rule beside it in the same module.
local function ResetShape()
    local shape = P.Suite.Presets.PageDefaults()[ID].uiShape
    return P.Get(ID, "uiShape") == shape or P.S.ResetKeys(ID, { uiShape = shape })
end

local function ResetPage()
    if not ResetShape() then return false end
    local skin = Appearance.Engine()
    if skin and skin.ItemTooltipCard and not skin.ItemTooltipCard.Reset() then return false end
    return P.QoLOwners.Reset(PAGE, true)
end

P.RegisterPage({ key = PAGE, label = "Tooltips", title = "Tooltips", build = BuildPage,
    resetPage = ResetPage, icon = { 4, 0 }, nav = "style", navOrder = 2, aliases = { "suite_tooltips", "tooltipids" } })
