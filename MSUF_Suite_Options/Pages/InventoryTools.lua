local _, P = ...
local NS = P.Suite
P.InventoryToolGroups = {
    { id = "inventoryArchive", title = "Inventory archive", switch = "enabled", sections = { "inventoryArchive" } },
    { id = "restockPlanner", title = "Stock targets", switch = "enabled", sections = { "restockPlanner" } },
    { id = "craftShopping", title = "Crafting shopping list", switch = "enabled", sections = { "craftShopping" } },
    { id = "inventoryProtection", title = "Never sell items", switch = "enabled", sections = { "inventoryProtection" } },
    { id = "bankTransfer", title = "Bank transfer preview", switch = "enabled", sections = { "bankTransfer" } },
    { id = "mailTemplates", title = "Mail templates", switch = "enabled", sections = { "mailTemplates" } },
    { id = "mailReceipts", title = "Recently sent mail", switch = "enabled", sections = { "mailReceipts" } },
}
local INVENTORY_LABELS = {
    inventoryArchive = "Open inventory archive",
    restockPlanner = "Open stock targets",
    craftShopping = "Open shopping list",
    inventoryProtection = "Open protected items",
    bankTransfer = "Open bank transfer",
    mailTemplates = "Open mail templates",
    mailReceipts = "Recently sent mail",
}
function P.BuildInventoryToolActions(ctx, body, id, section, y, width)
    local label = INVENTORY_LABELS[id]
    if not label then return y end
    P.Button(ctx, body, label, 16, y, width, function()
        local runtime = NS.Suite.instances[id]
        if not P.Combat() and runtime and runtime.active then runtime:Open() end
    end, function()
        local runtime = NS.Suite.instances[id]
        return not P.Combat() and runtime and runtime.active
    end, P.Meta(P.QoLOwners.PageFor(id) or P.catalog[id].page, id, "action.open", "action", section))
    return y - 38
end
