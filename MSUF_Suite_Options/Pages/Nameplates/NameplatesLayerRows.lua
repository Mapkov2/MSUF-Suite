local _, P = ...
-- Every layered part of the nameplates, plate type by plate type, without a preview: the rows MSUF's layer
-- overview lists for them (Menu/LayerProvider.lua). The keys and runtime bases are the preview's
-- (NameplatesEditorGeometry.lua LayerInfo), so the overview, the editor and a search hit name the same rows.
--   Rows.Each(visit)   visit(kind, label, info) for every layer setting the catalog has, in plate type order:
--                      the status items and the castbar foreground by the plate's side, the extra texts, the
--                      aura rows (Blizzard's and the custom ones) and the detached resource bar.
--                      info: Geometry.LayerInfo's table (key, value, base, min, max; toggle, on).
local Rows = {}
P.NameplatesLayerRows = Rows
local Geometry = P.NameplatesEditorGeometry
local Style, Auras, X = P.Suite.NameplateStyle, P.Suite.NameplateAuraDisplay, P.Suite.NameplateExtensions
local Kinds = P.Suite.NameplateKinds
local BASE = Geometry.BASE

-- The stored key of a setting by its legacy name on a plate type (nil where the type has none).
local function Stored(kind, legacy) return P.NameplatesRegistry.Stored(kind, legacy) end

local function EachAura(kind, visit, config)
    local scope = Auras.Scope(kind)
    for _, row in ipairs(Auras.NativeRows) do
        local info = Geometry.Number(Auras.Prefix(scope, row) .. "Layer", BASE.native)
        if info then visit(kind, row.label, info) end
    end
    for _, container in ipairs(Auras.Containers) do
        local prefix = Auras.Prefix(scope, container)
        local info = Geometry.Number(prefix .. "Layer", BASE.custom)
        if info then
            local name = container.kind == "custom" and Auras.CustomName(config, prefix .. "Name")
            if name then info.rawLabel = true end
            visit(kind, name or container.label, info)
        end
    end
end

local function EachStatus(kind, visit)
    local side = Kinds.Side[kind]
    for _, item in ipairs(Style.Status) do
        -- Only Enemy and Friendly plates draw the player items (Status.lua Compile); the NPC types have no copy of them.
        local info = (not item.player or kind == side) and Geometry.Number(Stored(kind, side .. item.key .. "Layer"), BASE.status)
        if info then visit(kind, item.label, info) end
    end
    for source = X.FirstTextSource, X.LastTextSource do
        local item = X.TextIndicators[source]
        local info = item.layer and Geometry.Number(X.TextKey(kind, source) .. "Layer", BASE.text)
        if info then visit(kind, item.label, info) end
    end
end

function Rows.Each(visit)
    local config = P.S.Config("nameplates")
    for _, kind in ipairs(Kinds.List) do
        EachStatus(kind, visit)
        EachAura(kind, visit, config)
        local power = Geometry.Number(Stored(kind, "enemyPowerDetachedLayer"), BASE.power)
        if power then visit(kind, "Resource bar", power) end
        local cast = Geometry.Foreground(Stored(kind, Kinds.Side[kind] .. "CastForeground"))
        if cast then visit(kind, "Castbar", cast) end
    end
end
