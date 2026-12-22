local root = assert(arg[1], "repository root required")
-- A pasted Blizzard layout with spells under "Not Displayed" (CatalogImport.lua
-- on the real catalog, both clients). Blizzard's serializer files every moved
-- cooldown under its category number, and the ones the player hid under the
-- pseudo-categories -1 (spells) and -2 (buffs), which
-- CooldownViewerSettingsConstants.lua adds to the client's enum by hand. This
-- contract holds:
--   * such a layout imports: the hidden spells are on no bar, also when only
--     the default order names them, and everything else keeps its place;
--   * the paste puts every cooldown on the bar that it has when the same
--     layout is the active one;
--   * a layout that hides every current cooldown has nothing to import;
--   * any other category, a spell filed twice and a list with holes are
--     still refused.
local World = dofile(root .. "/tools/tests/cdm_data_world.lua")
local BARS = { "ess", "uti", "buf", "bar" }
local INVALID = "This Blizzard cooldown layout could not be read."
local UNKNOWN = "No current Blizzard cooldowns match this layout."
local ORDER = { 12, 11, 21, 32, 31, 41 }
UnitAffectingCombat = function() return false end

local function Load(forever, named)
    local W = World(root)
    local function Info(id, category, flags)
        W.infos[id] = { cooldownID = id, spellID = 1000 + id, linkedSpellIDs = {}, selfAura = false, hasAura = false,
            charges = false, isKnown = true, flags = flags or 0, category = category }
        W.sets[category] = W.sets[category] or {}
        table.insert(W.sets[category], id)
    end
    Info(11, 0) Info(12, 0) Info(13, 0) Info(14, 0, 2) -- 14: Blizzard hides it by default.
    Info(21, 1) Info(31, 2) Info(32, 2) Info(41, 3)
    local category = Enum.CooldownViewerCategory
    category.HiddenActive, category.HiddenPassive = named and -1 or nil, named and -2 or nil
    W.S.Finite, W.S.PublicText, W.S.Dispatch = W.NS.Finite, W.NS.PublicText, W.NS.Dispatch
    W.C.Cold = function() end
    -- The client flag is read once per file, so the catalog loads again with it.
    W.NS.Client.isForever = forever
    for _, file in ipairs({ "Catalog.lua", "CatalogImport.lua", "CatalogSlices.lua" }) do
        assert(loadfile(root .. "/MSUF_Suite_CooldownManager/" .. file))("MSUF_Suite_CooldownManager", W.P)
    end
    W.C.Catalog.Rebuild()
    return W
end

local function Run(W, client)
    local Catalog, tag, saved = W.C.Catalog, W.C.Catalog.SpecTag(), 0
    local function Export(order, moves)
        saved = saved + 1
        W.layouts["LAYOUT" .. saved] = { 5, { [tag] = 1 }, { [tag] = { { order, moves } } }, { "Mine" } }
        return "1|LAYOUT" .. saved
    end
    local function Paste(what, order, moves, want, total)
        local blob = Export(order, moves)
        local bars, reason, count = W.S.CooldownManagerReadBlizzardString(blob)
        assert(bars, client .. ": " .. what .. " was refused: " .. tostring(reason))
        local rows, home = {}, {}
        for i, slot in ipairs(BARS) do
            rows[i] = table.concat(bars[slot], ",")
            for _, key in ipairs(bars[slot]) do home[key] = slot end
        end
        local got = table.concat(rows, " | ")
        assert(got == want and count == total, client .. ": " .. what .. " gave " .. got .. " (" .. tostring(count) .. ")")
        W.layoutBlob = blob
        Catalog.Rebuild()
        for _, rec in pairs(Catalog.records) do
            assert(home[rec.key] == rec.bar, client .. ": " .. what .. " put " .. rec.key .. " elsewhere than the active layout")
        end
        W.layoutBlob = ""
        Catalog.Rebuild()
    end
    local function Refuse(what, order, moves, want)
        local bars, reason = W.S.CooldownManagerReadBlizzardString(Export(order, moves))
        assert(not bars and reason == want, client .. ": " .. what .. " answered " .. tostring(reason))
    end
    Paste("a layout without moves", ORDER, nil, "b12,b11,b13 | b21 | b32,b31 | b41", 7)
    Paste("a hidden spell", ORDER, { [-1] = { 11 } }, "b12,b13 | b21 | b32,b31 | b41", 6)
    Paste("a hidden buff", ORDER, { [-2] = { 32 } }, "b12,b11,b13 | b21 | b31 | b41", 6)
    Paste("a hidden spell outside the saved order", ORDER, { [-1] = { 13 } }, "b12,b11 | b21 | b32,b31 | b41", 6)
    Paste("a layout that only hides", nil, { [-1] = { 12, 21 }, [-2] = { 41 } }, "b11,b13 |  | b31,b32 | ", 4)
    Paste("hidden, shown and moved spells", ORDER, { [-1] = { 12 }, [-2] = { 31 }, [0] = { 14 }, [1] = { 11 }, [3] = { 32 } },
        "b13,b14 | b11,b21 |  | b32,b41", 6)
    Refuse("a layout that hides everything", ORDER, { [-1] = { 11, 12, 13, 21 }, [-2] = { 31, 32, 41 } }, UNKNOWN)
    for _, category in ipairs({ -3, -1.5, 0.5, 88, "-1" }) do
        Refuse("category " .. tostring(category), ORDER, { [-1] = { 13 }, [category] = { 11 } }, INVALID)
    end
    Refuse("a spell both hidden and moved", ORDER, { [-1] = { 11 }, [1] = { 11 } }, INVALID)
    Refuse("a hidden list with holes", ORDER, { [-1] = { [1] = 11, [3] = 12 } }, INVALID)
end

for _, forever in ipairs({ false, true }) do
    -- With the two names in the client's enum, and before Blizzard's file added them.
    for _, named in ipairs({ true, false }) do
        Run(Load(forever, named), forever and "Forever" or "Mainline")
    end
end
print("Pasted layouts with hidden spells validated")
