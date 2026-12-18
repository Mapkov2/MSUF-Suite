local _, P = ...
local NS, S, O = P.NS, P.Suite, P.Objectives
local Read = O.Read

-- Auctionator's native search control lives under the hidden Blizzard tracker.
function O.RecipeSearchAction()
    if NS.Client.isForever then return nil end
    local addon, house = _G.Auctionator, _G.AuctionHouseFrame
    local safety = NS.Safety
    local field = safety.Field
    local search = field(field(addon, "CraftingInfo"), "DoTrackedRecipesSearch")
    if type(search) ~= "function" or not safety.CanAccessFrame(house) then return end
    local shown = field(house, "IsShown")
    if type(shown) ~= "function" or Read(shown, house) ~= true then return end
    local config = field(addon, "Config")
    local get = field(config, "Get")
    local key = field(field(config, "Options"), "CRAFTING_INFO_SHOW")
    if type(get) == "function" and type(key) == "string" and Read(get, key) == true then return search end
end

local function RunRecipeSearch(button)
    if NS.InCombat() or not button:IsVisible() then return end
    local search = O.RecipeSearchAction()
    if search then S.Dispatch(search) end
end

local function OnRecipeSearchEnter(button)
    if not NS.Safety.CanAccessFrame(GameTooltip) then return end
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    GameTooltip:SetText(S.PublicText(_G.AUCTIONATOR_L_SEARCH) or S.BlizzardText("SEARCH", "Search"))
    GameTooltip:Show()
end

local function OnRecipeSearchLeave(button)
    if NS.Safety.CanAccessFrame(GameTooltip) and GameTooltip:IsOwned(button) then GameTooltip:Hide() end
end

local function EnsureRecipeSearch(row)
    if row.recipeSearch then return row.recipeSearch end
    local button = S.CreateFrame("Button", nil, row)
    button:SetSize(20, 18)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", RunRecipeSearch)
    button:SetScript("OnEnter", OnRecipeSearchEnter)
    button:SetScript("OnLeave", OnRecipeSearchLeave)
    button:SetScript("OnHide", OnRecipeSearchLeave)
    local icon = S.CreateTexture(button, nil, "ARTWORK")
    icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    icon:SetSize(15, 15)
    icon:SetPoint("CENTER")
    row.recipeSearch = button
    return button
end

function O.PaintRecipeSearch(row, item, inset)
    if item.recipeSearch then
        local button = EnsureRecipeSearch(row)
        O.AnchorRowWidget(button, row, inset)
        button:Show()
        return inset + 23
    elseif row.recipeSearch then
        row.recipeSearch:Hide()
    end
    return inset
end
