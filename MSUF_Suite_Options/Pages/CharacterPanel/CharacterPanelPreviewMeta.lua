local _, P = ...
-- Preview geometry of the Character Panel tab (Suite pattern v2). Data only, built on the first call;
-- CharacterPanelGrips.lua feeds the header fields to Pages/HUD/HUDPreviewGeometry.lua (grips + exact values).
-- Field format: Pages/HUD/HUDPreviewMeta.lua.
-- The window is the real runtime view (MSUF_Suite_CharacterPanel/Preview.lua); the header fields and the tab
-- buttons already are handles (CharacterPreviewHandles.lua SelectField / SelectTab, CharacterPanelEditor.lua).
-- Motion: none. The 3D PlayerModel idles by itself (MSUF_Suite_CharacterPanel/View.lua:671); nothing is
-- timer-driven, so this tab never arms the animation driver.
local Meta = {}
P.CharacterPanelPreviewMeta = Meta

-- Header fields clamp their offsets with Header.DragOffsets (MSUF_Suite/Core/CharacterHeader.lua:46-60).
local FIELD_LIMITS = "Header.DragOffsets (MSUF_Suite/Core/CharacterHeader.lua) for x/y; catalog for size"

local function Field(part, prefix, font)
    return { part = part, move = { x = prefix .. "X", y = prefix .. "Y" }, resize = { size = prefix .. "Size" },
        font = font or nil, grow = font and "LEFT" or "TOPLEFT", limits = FIELD_LIMITS }
end

local function Handles()
    local list = {
        panel = { part = "panel", note = "empty window space selects the whole window (CharacterPanelEditor.lua)" },
        outline = { part = "outline", new = true, note = "windowOutline stays a choice (Off / Thin / Strong): line thickness" },
        header = { part = "header", order = "headerOrder", note = "headerOrder: legacy order, reset chip only" },
        tabBar = { part = "tabs", note = "the tab bar's free space selects it" },
        reputationBars = { part = "reputationBars", new = true, resize = { height = "reputationBarHeight" },
            grow = "TOPLEFT", limits = "catalog (2-8)",
            note = "2-8 px inside the reputation rows: a line thickness, so a number field (no grip)" },
        portrait = Field("portrait", "headerPortrait", false),
    }
    for _, spec in ipairs({ { "name", "headerName" }, { "level", "headerLevel" }, { "class", "headerClass" },
        { "specialization", "headerSpecialization" }, { "guild", "headerGuild" }, { "zone", "headerZone" },
        { "itemLevel", "headerItemLevel" } }) do
        list[spec[1]] = Field(spec[1], spec[2], true)
    end
    -- Tab buttons reorder (drag or arrows); own and inspect keep separate orders.
    for _, id in ipairs({ "overview", "gear", "reputation", "attributes", "skills", "pvp", "currency", "statistics" }) do
        list[id] = { part = id, order = "tabOrder", scope = "own" }
    end
    for _, id in ipairs({ "overview", "gear" }) do list[id].inspectOrder = "inspectTabOrder" end
    list.compare = { part = "compare", order = "inspectTabOrder", scope = "inspect" }
    -- One handle per custom tab (its id); cards and rows keep their offsets inside customTabs
    -- (Suite.CharacterTabs.ClampPosition); Alt-drag / arrows / selection bar set them (owner question Q3).
    list.customTab = { part = "customTab", dynamic = true, order = "tabOrder", offsets = "customTabs",
        limits = "Suite.CharacterTabs.ClampPosition (MSUF_Suite/Core/CharacterTabs.lua)" }
    -- The screen reputation bar has no sample: Edit Mode line + numbers.
    list.reputationBar = { part = "reputationBar", new = true, move = { x = "reputationBar:x", y = "reputationBar:y" },
        screen = true, editModeOnly = true, limits = "catalog" }
    return list
end

local built
function Meta.Handles()
    built = built or Handles()
    return built
end

function Meta.Motion() return nil end
