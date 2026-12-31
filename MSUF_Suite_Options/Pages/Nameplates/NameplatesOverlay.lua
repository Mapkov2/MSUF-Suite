local _, P = ...
-- The wide overlay over the parts list and the inspector for the big
-- nameplate editors (registry editor "overlay:<id>": visibility rules,
-- stacking and distance, click area and range, text style, spell lists,
-- spell emphasis, the personal display, DoT health colors): the shared
-- editor overlay (Menu/EditorOverlay.lua). The nameplate parts: a custom aura
-- row's spell list and the DoT health colors are drawn by their own editors,
-- one spell list per plate type (every type keeps its own lists; DoT colors
-- are drawn for enemy plates), and the range spell picker is one row.
local ID = "nameplates"
local mod = P.EditorShell.Module(ID)
local Overlay = P.EditorOverlay.New(mod)
P.NameplatesOverlay = Overlay
local Rows = P.NameplatesSettingRows
local A = mod.adapter

-- The overview has no active plate type. Use the same controls as the detail
-- panels, including both stacking switches, without selecting the last plate.
local OverlayKeys = Rows.OverlayKeys
function Rows.OverlayKeys(part, overlay, scope)
    if overlay ~= "allPlates" then return OverlayKeys(part, overlay, scope) end
    local keys = { "nativeSize", "nameplates.fontOverride", "nameplates.fontKey" }
    for _, key in ipairs(OverlayKeys(part, "stackingDistance", "enemy")) do
        keys[#keys + 1] = key
        if key == "plateStackEnemy" then keys[#keys + 1] = "plateStackFriendly" end
    end
    return keys
end

function Overlay.OpenAll(ui)
    local content = Overlay.Open(ui, "allPlates", "plate")
    if content then P.SetTranslatedText(Overlay.frame.title, P.Tr("For all nameplates")) end
end

-- A custom aura row's spell list on one plate type (NameplatesAdvancedAuras.lua; the type is the last argument).
local function SpellList(ui, content, plate, y, width)
    local Model = P.Suite.NameplateAuraDisplay
    local container
    for _, entry in ipairs(Model.Containers) do
        if entry.element == content.part.key then container = entry end
    end
    local scope = Model.Scope(plate)
    if not (container and scope and P.NameplatesAdvancedAuras.SpellList) then return y end
    local function Resize(bottom)
        content.frame:SetHeight(math.max(40, -bottom + 8))
        content.layout()
    end
    return P.NameplatesAdvancedAuras.SpellList(ui.ctx, content.frame, y, width, scope, container, plate, Resize)
end

-- DoT health colors (NameplatesAuraColors.lua); it grows with its list.
local function DotColors(ui, holder, plate, _, width)
    local function Resize(bottom)
        holder.frame:SetHeight(math.max(40, -bottom + 12))
        if holder.layout then holder.layout() end
    end
    return P.NameplatesAuraUI.Build(ui.ctx, holder.frame, width, Resize, plate)
end

A.Overlays = { spellList = SpellList, dotColors = DotColors }
function A.OverlayVariant(overlay, scope)
    if overlay == "dotColors" and scope ~= "neutral" then return "enemy" end
    return scope or "enemy"
end

-- The range spell picker (NameplatesExtensions.RangeSpell) as one row.
local function RangeSpellRow(env, row, spec)
    local rule = Rows.Rule(spec.keys[1])
    local y, entries = P.NameplatesExtensions.RangeSpell(env.ctx, row.frame, 0, env.controlWidth, env.sectionId, rule)
    for _, entry in ipairs(entries or {}) do row.widgets[#row.widgets + 1] = entry.widget end
    return y
end
Rows.EDITORS.rangeSpell = RangeSpellRow

local distance = { "plateMaxDistanceMode", "plateMaxDistance" }
local occluded = { "plateOccludedMode", "plateOccludedPercent" }
local rangeSliders = { [distance[1]] = distance, [distance[2]] = distance, [occluded[1]] = occluded, [occluded[2]] = occluded }

function A.OverlayRowSpec(key, spec)
    local keys = rangeSliders[key]
    if keys then
        spec.id, spec.keys, spec.editor, spec.mode = keys[2], keys, "sliderOff", true
        spec.record = P.NameplatesRegistry.Setting(keys[2])
    elseif key == "nameplates.fontKey" then
        spec.editor = "hostNameplateFont"
    elseif key:find("RangeSpell$") then
        spec.editor = "rangeSpell"
    end
end
