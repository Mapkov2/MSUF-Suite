local _, P = ...
-- The layer entry of the Suite previews (pattern v2 item 8: layer order is
-- edited on the selected element in the preview). One layer system for the
-- whole addon: MSUF's 1-30 layer overview (HM.ShowLayers). The
-- selected part and the parts that overlap it go there as descriptors, so
-- the overview lists them next to MSUF's own layers and edits the numbers;
-- the Suite draws no popup of its own on such a host. Parts the game orders
-- (no layer setting) have no number on that scale and are not listed.
--
-- A host without the overview (older MSUF) keeps the Suite's own menu: it
-- lists the parts that overlap the selected one, front first (a click selects
-- that part, also one hidden behind another), and offers Bring to front /
-- Bring forward / Send backward / Send to back. Fixed parts list but cannot
-- move, with the reason.
--
-- The legacy overlap menu uses relative runtime ranks. The shared overview
-- edits the actual 1-30 setting. Adding native parent levels there would
-- clip the top end, changing a saved 30 even on an unchanged Enter.
--
--   P.PreviewLayerMenu.Open(owner, opts)   the overview (or the old menu) for opts.selected
--   P.PreviewLayerMenu.Focus(options)      the focus of a layer button: options() -> opts | nil
--   P.PreviewLayerMenu.Descriptor(args)    one part as the overview's row (the provider rows too)
--   P.PreviewLayerMenu.Stored(info, layer) the value to store for a number typed in the overview
--   P.PreviewLayerMenu.Plan(opts)          the old menu's model, without a menu
--     -> { rows = { { handle, rank, value, fixed, selected }, ... } (front first),
--          front, forward, backward, back = new values or nil (disabled),
--          reason = why a fixed part cannot move, reasons = { [move] = why that
--          move is off }, current = value }
--   P.PreviewLayerMenu.Overlap(a, b)       whether two regions' screen rects meet
-- opts:
--   selected        the selected handle
--   candidates()    the handles shown in the same sample
--   layer(handle)   nil for a fixed part, else { key = the stored setting key, value = n | bool,
--                   base = n, toggle = true for a two-state foreground switch, min = 1, max = 30,
--                   on = rank while on (toggle), auto = true while the value means Auto (false: the
--                   part has an Auto and it is not used now; nil: no Auto) }
--   module          the catalog module of the keys (the overview row id is suite.<module>.<key>; its
--                   area is Menu.AREA[module])
--   scope(handle)   the instance the part belongs to ("Window 1", "Bar 3", a plate type)
--   label(handle)   the part's name; fixedReason: text for fixed parts (old menu)
--   write(handle, value)   one P.SetMany (one history step)
--   select(handle)  (old menu)
-- Performance: computed only when the overview or the menu opens (a rectangle
-- test per shown handle); nothing is kept.
local Menu = {}
P.PreviewLayerMenu = Menu
local Tr, HM = P.Tr, P.HM
local MAX_LAYER = 30
local AUTO = -1
local FIXED = "Blizzard sets this part's order"
-- The overview groups provider rows and preview shortcuts by the same area as their settings page.
Menu.AREA = { cooldownManager = "Suite Cooldown Manager", actionbars = "Suite Action Bars",
    dataTexts = "Suite DataTexts", damageMeter = "Suite Damage Meter", xpBar = "Suite HUD",
    minimap = "Suite Minimap", nameplates = "Suite Nameplates" }

local function Rect(region)
    return P.PreviewResize.ScreenRect(region)
end

-- Legacy profiles use both zero and -1 for Auto. All editors step from
-- the effective parent layer and write only the owner's Auto or 1..30.
function Menu.Number(key, stored, parent)
    local auto = stored <= 0
    return { key = key, value = auto and (parent or 0) or stored, auto = auto, base = 0, min = 1, max = MAX_LAYER }
end

function Menu.Overlap(a, b)
    local al, ab, aw, ah = Rect(a)
    local bl, bb, bw, bh = Rect(b)
    if not (al and bl) then return false end
    return al < bl + bw and bl < al + aw and ab < bb + bh and bb < ab + ah
end

local function Rank(info)
    if not info then return nil end
    if info.toggle then return info.base + (info.value and (info.on or 10) or 0) end
    return info.base + (info.auto and math.max(0, info.value) or info.value)
end

local function Rows(opts, selected)
    local rows = {}
    for _, handle in ipairs(opts.candidates()) do
        if handle == selected or handle:IsVisible() and Menu.Overlap(handle, selected) then
            local info = opts.layer(handle)
            rows[#rows + 1] = { handle = handle, info = info, rank = Rank(info), fixed = info == nil,
                value = info and info.value, selected = handle == selected }
        end
    end
    table.sort(rows, function(a, b)
        if a.fixed ~= b.fixed then return not a.fixed end
        if a.rank ~= b.rank then return (a.rank or 0) > (b.rank or 0) end
        return a.selected and not b.selected
    end)
    return rows
end

local function Clamp(info, value)
    return math.max(1, info.min or 1, math.min(info.max or 30, value))
end

local function Moves(plan, info, rank, others)
    local inFront, behind, highest, lowest
    for _, row in ipairs(others) do
        if row.rank >= rank and (not inFront or row.rank < inFront) then inFront = row.rank end
        if row.rank <= rank and (not behind or row.rank > behind) then behind = row.rank end
        highest = math.max(highest or row.rank, row.rank)
        lowest = math.min(lowest or row.rank, row.rank)
    end
    local alone = #others == 0
    local function Value(target) return target and Clamp(info, target - info.base) end
    plan.front = Value(alone and rank + 1 or inFront and highest + 1)
    plan.forward = Value(alone and rank + 1 or inFront and inFront + 1)
    plan.backward = Value(alone and rank - 1 or behind and behind - 1)
    plan.back = Value(alone and rank - 1 or behind and lowest - 1)
    for _, move in ipairs({ "front", "forward", "backward", "back" }) do
        if plan[move] == info.value then plan[move] = nil end
    end
    if info.value <= 1 then plan.backward, plan.back = nil, nil end
    -- Why a move is off: the end of the range, or nothing overlapping on that side.
    local front = info.value >= (info.max or 30) and Tr("Already at layer %d"):format(info.value) or Tr("Already in front")
    local back = info.value <= 1 and Tr("Already at layer %d"):format(info.value) or Tr("Already at the back")
    plan.reasons = { front = front, forward = front, backward = back, back = back }
end

function Menu.Plan(opts)
    local selected = opts.selected
    local plan = { rows = selected and Rows(opts, selected) or {} }
    local info = selected and opts.layer(selected)
    if not info then
        plan.reason = Tr(opts.fixedReason or FIXED)
        return plan
    end
    plan.current = info.value
    if info.toggle then
        -- A two-state foreground switch: in front, or with the plate.
        if info.value then
            plan.backward, plan.back = false, false
        else
            plan.front, plan.forward = true, true
        end
        local why = Tr(info.value and "Already in front" or "Already behind")
        plan.reasons = { front = why, forward = why, backward = why, back = why }
        return plan
    end
    local others = {}
    for _, row in ipairs(plan.rows) do
        if not row.selected and not row.fixed and (not info.key or row.info.key ~= info.key) then others[#others + 1] = row end
    end
    Moves(plan, info, Rank(info), others)
    return plan
end

local function RowText(opts, row)
    local value = row.fixed and Tr("fixed") or row.info.toggle and Tr(row.value and "In front" or "Behind")
        or row.info.auto and Tr("Auto") or tostring(row.value)
    return Tr("%s (%s)"):format(opts.label(row.handle), value)
end

local MOVES = { { "front", "Bring to front" }, { "forward", "Bring forward" }, { "backward", "Send backward" },
    { "back", "Send to back" } }

local function Disabled(entry, why)
    if entry.SetEnabled then entry:SetEnabled(false) end
    if why and entry.SetTooltip then entry:SetTooltip(function(tooltip) tooltip:SetText(why) end) end
end

-- The Suite's own menu (a host without MSUF's layer overview).
local function OpenMenu(owner, opts)
    local plan = Menu.Plan(opts)
    P.AnchoredContextMenu(owner, function(_, menu)
        menu:CreateTitle(Tr("Layer (front to back)"))
        for _, row in ipairs(plan.rows) do
            menu:CreateRadio(RowText(opts, row), function() return row.selected end, function()
                if not P.Combat() then opts.select(row.handle) end
            end)
        end
        menu:CreateDivider()
        for _, move in ipairs(MOVES) do
            local value = plan[move[1]]
            local entry = menu:CreateButton(Tr(move[2]), function()
                if value ~= nil and not P.Combat() then opts.write(opts.selected, value) end
            end)
            if value == nil then Disabled(entry, plan.reasons and plan.reasons[move[1]] or plan.reason) end
        end
    end)
end

------------------------------------------------------------------ MSUF's layer overview
local function Shown(rank)
    return math.max(0, math.min(MAX_LAYER, rank))
end

-- The UI's Auto command is -1. Native plate rows restore their own 0 sentinel.
function Menu.Stored(info, layer)
    if layer < 0 then return info.auto ~= nil and (info.autoValue or AUTO) or nil end
    if info.toggle then return layer > info.base end
    if layer >= 1 and layer <= (info.max or MAX_LAYER) then return layer end
end

-- One layered part as the overview's row (the provider row format): args = { module, scope, label,
-- info (see opts.layer), enabled, write(value) -> false when refused }.
function Menu.Descriptor(args)
    local info = args.info
    local id = "suite." .. args.module .. "." .. info.key
    return {
        id = id, settingKey = id, area = args.area or Menu.AREA[args.module], scope = args.scope, label = args.label,
        rawLabel = info.rawLabel or args.rawLabel,
        value = Shown(info.toggle and Rank(info) or info.value), default = 1,
        automatic = info.auto == true or (info.auto ~= nil and info.value == 0),
        enabled = args.enabled ~= false,
        edit = { kind = "external", module = args.module, key = info.key,
            toggle = info.toggle, on = info.on, allowAuto = info.auto ~= nil, set = function(_, layer)
            local stored = Menu.Stored(info, layer)
            return stored ~= nil and args.write(stored) ~= false
        end },
    }
end

local function Describe(opts, handle, info)
    local label, raw = opts.label(handle)
    raw = raw == true or nil
    return Menu.Descriptor({ module = opts.module, scope = opts.scope(handle),
        label = raw and label or Tr(label), rawLabel = raw, info = info, enabled = handle:IsVisible(),
        write = function(value) return opts.write(handle, value) end })
end

-- The selected part and the layered parts that overlap it.
local function Resolve(opts)
    local selected = opts.selected
    local info = selected and opts.layer(selected)
    if not (info and info.key) then return nil end
    local focus, related = Describe(opts, selected, info), {}
    for _, row in ipairs(Rows(opts, selected)) do
        if not row.selected and row.info and row.info.key then related[#related + 1] = Describe(opts, row.handle, row.info) end
    end
    focus.related = related
    return focus
end

-- The focus of a layer button: the overview asks for it each time it builds, so it always follows the
-- selection and the values (options() -> opts, or nil while nothing has a layer).
function Menu.Focus(options)
    return { resolve = function()
        local opts = options()
        return opts and Resolve(opts) or nil
    end }
end

function Menu.Open(owner, opts)
    if P.Combat() or not opts.selected then return false end
    if HM.ShowLayers then
        HM.ShowLayers(owner, Menu.Focus(function() return opts end))
    else
        OpenMenu(owner, opts)
    end
    return true
end
