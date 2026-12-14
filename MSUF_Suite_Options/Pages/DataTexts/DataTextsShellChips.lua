local _, P = ...
-- The action chips of the DataTexts inspector header (pattern v2 item 4; owner 2026-12-01: the bar
-- and place actions are chips, not rows). The shared editor draws them (adapter.Actions,
-- Menu/EditorChips.lua) as texture buttons left of :::, the outline gear and Layer; the tooltip
-- names each one.
--   Whole data bar (a bar tab)  Apply preset to this bar, Duplicate bar (a bar is deleted from the top
--                               bar's Delete bars only; the bar moves in MSUF Edit Mode)
--   Places (a bar tab)          Add data (the next free place)
--   A place                     Move earlier, Move later, Style the Blizzard Micro Bar (only while the
--                               place holds the Micro menu); its switch (list, header) removes its data
-- meta is each chip's search id (the bar's search rows, DataTextsShell SearchRows, land on it). The
-- editor asks again after every write; nothing per frame.
local ID = "dataTexts"
local Registry = P.DataTextsRegistry
local Chips = {}
P.DataTextsShellChips = Chips
local ICONS = {
    rename = "Interface\\Buttons\\UI-GuildButton-PublicNote-Up",
    preset = "Interface\\Icons\\INV_Misc_Book_09",
    duplicate = "Interface\\Icons\\INV_Misc_Note_01",
    add = "Interface\\Buttons\\UI-PlusButton-Up", earlier = "Interface\\Buttons\\UI-SpellbookIcon-PrevPage-Up",
    later = "Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up", microSkin = "Interface\\Buttons\\UI-Panel-BiggerButton-Up",
}
local TIPS = {
    rename = { "Rename bar", "Gives this bar a custom name for the menu and Edit Mode." },
    preset = { "Apply preset to this bar", "Opens the preset gallery for this bar." },
    duplicate = { "Duplicate bar", "Adds a new bar with this bar's places and settings." },
    add = { "Add data", "Chooses the data of the next free place." },
    earlier = { "Move earlier", "Moves this place one step toward the start of the bar." },
    later = { "Move later", "Moves this place one step toward the end of the bar." },
    microSkin = { "Style the Blizzard Micro Bar", "Opens the Micro Bar skin on the Skinning page." },
}

local function Config() return P.S.Config(ID) end
local function Ready() return not P.Combat() end
local function SlotOf(part) return part and part.row and part.row.index end

local function Action(id, click, enabled, meta)
    return { id = id, icon = ICONS[id], tooltip = TIPS[id], click = click, enabled = enabled, meta = meta }
end

local function BarActions(bar)
    local prefix = "bar" .. bar
    -- Match the search row even if the inspector was last open on a different bar.
    local function BarAction(id, click, enabled, meta)
        local action = Action(id, click, enabled, meta)
        action.sectionId = "suite_dataTexts_" .. prefix
        return action
    end
    return {
        BarAction("rename", function() P.DataTextPage.OpenBarRename(bar) end, Ready, prefix .. ".rename"),
        BarAction("preset", function() P.DataTextPage.OpenGallery(bar) end, Ready, prefix .. ".manage"),
        BarAction("duplicate", function()
            local target = P.Suite.DataTextNextBarID(Config())
            if target then P.DataTextPage.ChangeBars(P.Suite.DataTextDuplicateBarValues(Config(), bar, target), target) end
        end, function()
            return P.Suite.DataTextNextBarID(Config()) ~= nil
        end, prefix .. ".duplicate"),
    }
end

local function PlaceActions(bar, slot)
    local block = "bar" .. bar .. "Slot" .. slot
    local filled = function() return Registry.PlaceSource(bar, slot) ~= nil end
    local list = {
        Action("earlier", function() P.DataTextsShellEditors.MoveSlot(bar, slot, slot - 1) end,
            function() return slot > 1 and filled() end, block .. ".previous"),
        Action("later", function() P.DataTextsShellEditors.MoveSlot(bar, slot, slot + 1) end,
            function() return slot < P.Suite.DataTextSlotLimit and filled() and Registry.PlaceSource(bar, slot + 1) ~= nil end,
            block .. ".next"),
    }
    if Registry.PlaceSource(bar, slot) == "microMenu" then
        list[#list + 1] = Action("microSkin", P.DataTextPage.OpenMicroMenuSkin,
            function() return P.Suite.Client.AddOnEnabled("MSUF_Suite_Skin") end, block .. ".microSkin")
    end
    return list
end

-- adapter.Actions(part, scope): the chips of a part on a scope (none on All bars).
function Chips.Actions(part, scope)
    local bar = Registry.BarOf(scope)
    if not (part and bar) then return {} end
    if part.key == "bar" then return BarActions(bar) end
    if part.key == "places" then
        return { Action("add", function(button) P.DataTextsShell.AddData(button) end, function()
            return Ready() and Registry.FirstFreePlace(bar) ~= nil
        end, "bar" .. bar .. ".addPlace") }
    end
    local slot = SlotOf(part)
    return slot and PlaceActions(bar, slot) or {}
end
