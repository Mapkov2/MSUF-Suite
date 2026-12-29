local _, P = ...
local MM, NS, S = P.Minimap, P.NS, P.Suite
local CLICK = NS.MinimapMiddleClick
local cells, order, strip = {}, {}
local function Travel(button)
    if not S.TogglePortalFlyout or not S.TogglePortalFlyout(button) then S.Open("dungeonPortals") end
end
-- Under the Gamepad UI a window opens only through a secure click on Blizzard's own button (MicroMenu.lua).
local function Window(panel, label, action)
    if S.GamepadUI() then MM.OpenWindowFlyout(panel, S.Text(label), action) else S.TogglePanel(panel) end
end
-- { label, icon, click, the action of the flyout it opens }
local actions = {
    { "Micro menu", "INV_Misc_Book_09", function() MM.OpenMicroMenu() end, CLICK.MICRO_MENU },
    { "World map", "INV_Misc_Map_01", function(_, flyout) Window("worldMap", "World map", flyout) end, CLICK.WORLD_MAP },
    { "Equipment", "INV_Chest_Plate04", function(_, flyout) Window("character", "Equipment", flyout) end, "character" },
    { "Quick actions", "INV_Misc_Spyglass_03", function() NS.ToggleQuickActions() end },
}
if not NS.Client.isForever then actions[#actions + 1] = { "Dungeon portals", "Spell_Arcane_TeleportStormWind", Travel } end
local WIDTH, HEIGHT = 4 + #actions * 25, 28

local function Place()
    for i, key in ipairs(order) do
        local cell = cells[key]
        cell:ClearAllPoints()
        cell:SetPoint("LEFT", strip, "LEFT", 3 + (i - 1) * 25, 0)
    end
end

local function Stop(button)
    if not button.moving then return end
    button.moving = nil
    button:StopMovingOrSizing()
    local x = button:GetCenter()
    local left = strip:GetLeft()
    local state = S.ModuleState("minimap")
    if state and not NS.InCombat() and S.Finite(x) and S.Finite(left) then
        local slot = math.max(1, math.min(#order, math.floor((x - left - 2) / 25) + 1))
        for i = 1, #order do
            if cells[order[i]] == button then
                table.insert(order, slot, table.remove(order, i))
                state.quickOrder = table.concat(order, ",")
                break
            end
        end
    end
    Place()
end

local function Cell(key, action)
    local button = S.CreateFrame("Button", nil, strip)
    button:SetSize(22, 22)
    button:SetNormalTexture("Interface\\Icons\\" .. action[2])
    local icon = button:GetNormalTexture()
    S.PrepareIconTexture(icon, true)
    button:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square")
    button:SetMovable(true)
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function()
        if NS.InCombat() then return end
        button.moving = true
        button:StartMoving()
    end)
    button:SetScript("OnDragStop", Stop)
    button:SetScript("OnHide", Stop)
    button:HookScript("OnHide", NS.Safety.HideOwnedTooltip)
    button:SetScript("OnClick", function()
        if not NS.InCombat() then action[3](button, action[4]) end
    end)
    button:SetScript("OnEnter", function()
        if NS.Safety.IsForbidden(GameTooltip) then return end
        GameTooltip:SetOwner(button, "ANCHOR_BOTTOM")
        GameTooltip:SetText(S.Text(action[1]))
        GameTooltip:AddLine(S.Text("Drag to reorder"))
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", NS.Safety.HideOwnedTooltip)
    MM.HookHover(button)
    cells[key] = button
    if action[4] then MM.flyoutCells[action[4]] = button end
end

-- The bar hangs below the map's bottom center; a hovered map must cover it at its current size.
function MM.UpdateStripExtent()
    local c = MM.M.config
    local left, bottom = (MM.width - WIDTH) / 2 + c.quickX, c.quickY - HEIGHT
    MM.SetExtent("strip", math.max(0, -left), math.max(0, left + WIDTH - MM.width),
        math.max(0, c.quickY - MM.height), math.max(0, -bottom))
end

function MM.QuickStrip(c)
    MM.M.stripVisible = c and c.quickStrip
    if not c or not c.quickStrip then
        if strip then strip:Hide() end
        MM.SetExtent("strip", 0, 0, 0, 0)
        return
    end
    if not strip then
        strip = S.CreateFrame("Frame", nil, MM.host)
        strip:SetSize(WIDTH, HEIGHT)
        strip.bg = S.CreateTexture(strip, nil, "BACKGROUND")
        strip.bg:SetAllPoints()
        for key, action in ipairs(actions) do Cell(key, action) end
    end
    NS.MinimapStyle.PaintPlate(strip.bg, NS.MinimapStyle.PlateShape(), .04, .05, .07, .94)
    strip:ClearAllPoints()
    strip:SetPoint("TOP", MM.host, "BOTTOM", c.quickX, c.quickY)
    MM.UpdateStripExtent()
    wipe(order)
    local state, seen = S.ModuleState("minimap"), {}
    local saved = state and state.quickOrder
    for value in (type(saved) == "string" and saved or ""):gmatch("%d+") do
        local k = tonumber(value)
        if cells[k] and not seen[k] then order[#order + 1], seen[k] = k, true end
    end
    for k = 1, #actions do if not seen[k] then order[#order + 1] = k end end
    Place()
    strip:Show()
end
