-- The lock tint of ordinary items in the bag grid. Their lock changes ask for no
-- pass: Blizzard tints the slot, and a scroll paints it again.
local root = assert(arg[1], "repository root required")
local H = dofile(root .. "/tools/tests/suite_bags_harness.lua")

for _, client in ipairs({ "Mainline", "Forever" }) do
    for _, listed in ipairs({ false, true }) do
        local W = H.New(root, { client = client, unprotectedBags = true, config = { inventoryView = 1, mergeStacks = false,
            listView = listed, inventoryRows = 4, inventoryColumns = 8, autoSizeWindow = false } })
        W.sizes[0], W.sizes[1] = 36, 36
        W.Define(10, { name = "Sword", class = 2, equipLoc = "INVTYPE_WEAPON", quality = 3, maxStack = 1 })
        for slot = 1, 36 do
            W.Put(0, slot, 10)
            W.Put(1, slot, 10)
        end
        W.Apply()
        W.OpenBags()
        W.Settle()
        local view = W.P.InventoryView
        local button = view.index.buttons[1]
        -- ContainerFrame_UpdateLockedItem: the whole answer of the native window.
        local function Lock(locked)
            W.Item(0, 1).locked = locked
            W.Fire("ITEM_LOCK_CHANGED", 0, 1)
            W.Native(SetItemButtonDesaturated, button, locked)
            W.Settle()
        end
        local function Scroll()
            W.Insecure(view.MoveScroll, 1)
            W.Insecure(view.MoveScroll, -1)
            W.Settle()
        end
        local function Check(gray, when)
            assert(view.visibleButtons[button] and view.maxScroll > 0, "the slot is not on a page that scrolls")
            assert((button.desaturatedState == true) == gray, client .. (listed and " list: " or " grid: ") .. when)
        end
        local reads, revision = W.calls.info, view.index.revision
        Lock(true)
        Scroll()
        Check(true, "scrolling clears the tint of a held item")
        Scroll()
        assert(W.calls.info == reads + 1 and view.index.revision == revision,
            client .. ": one lock change must cost one slot read and no pass")
        W.Fire("BAG_UPDATE_DELAYED")
        W.Settle()
        Lock(false)
        Scroll()
        Check(false, "scrolling tints a released item")
        assert(#W.errors == 0 and #W.taint == 0, client .. ": the repaint caused an error or taint")
    end
end
print("lock tint of ordinary items kept while scrolling on Mainline and Forever")
