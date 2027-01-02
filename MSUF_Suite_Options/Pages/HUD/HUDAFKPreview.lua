local _, P = ...
local Suite, V, Tr = P.Suite, P.HUDPreview, P.Tr
local WHITE, MUTED = { .96, .95, .91 }, { .67, .72, .76 }
local ICON_SIZE = 17
-- The rows the canvas fits at the usual spacing; the tenth row of WoW
-- Forever's character sheet (ranged weapon, ammunition) tightens it.
local ROWS_AT_FULL_SPACING = 9

local function Create(ui)
    local host = CreateFrame("Frame", nil, ui.canvas)
    host:SetAllPoints()
    return { host = host, icons = {}, rules = {} }
end

-- Column (1 left, 2 right) and row of a slot as on the AFK screen: nine rows
-- on the left, then the right column; the ammunition slot is the tenth row of
-- the left one.
local function Cell(index)
    if index == Suite.AFK_AMMO_ROW then return 1, ROWS_AT_FULL_SPACING + 1 end
    if index <= ROWS_AT_FULL_SPACING then return 1, index end
    return 2, index - ROWS_AT_FULL_SPACING
end

local function SlotIcon(afk, index)
    local icon = afk.icons[index]
    if not icon then
        icon = P.Suite.PrepareIconTexture(afk.host:CreateTexture(nil, "ARTWORK"), true)
        icon:SetSize(ICON_SIZE, ICON_SIZE)
        afk.icons[index] = icon
    end
    return icon
end

-- One slot of the client's list: its icon and item name. WoW Forever lists
-- the ammunition slot only while the ranged weapon uses ammunition
-- (UnitUsesAmmo, which only Forever has).
local function PaintSlot(ui, afk, index, spacing)
    if index == Suite.AFK_AMMO_ROW then
        local ammo = UnitUsesAmmo and UnitUsesAmmo("player")
        if Suite.IsSecret(ammo) or ammo ~= true then return end
    end
    local slot = Suite.AFKSlots[index]
    local column, row = Cell(index)
    local icon = SlotIcon(afk, index)
    icon:ClearAllPoints()
    icon:SetPoint("TOPLEFT", column == 1 and 22 or 530, -90 - (row - 1) * spacing)
    icon:SetTexture(GetInventoryItemTexture("player", slot))
    icon:Show()
    local label = V.Label(ui, "", column == 1 and 44 or 552, -94 - (row - 1) * spacing, 155, 10, WHITE)
    local link = GetInventoryItemLink("player", slot)
    if not Suite.IsSecret(link) and type(link) == "string" then
        label:SetText(link:match("%[(.-)%]") or "")
    end
end

-- Reuse the live geometry in an isolated canvas. Only a drag owns an update
-- script. A completed gesture is a single undoable write to this layout.
local function DragHandle(ui, v)
    if not v.hasModel then
        if v.handleButton then v.handleButton:Hide() end
        return
    end
    if not v.handleButton then
        local hit = CreateFrame("Button", nil, v.frame)
        hit:SetFrameLevel(ui.canvas:GetFrameLevel() + 16)
        hit:RegisterForDrag("LeftButton")
        P.HM.SkipHistoryCheckpoint(hit)
        local function Stop()
            hit:SetScript("OnUpdate", nil)
            hit.key = nil
        end
        local function Move()
            if P.Combat() then Stop() return end
            local x, y = GetCursorPosition()
            local scale = v.frame:GetEffectiveScale()
            local w, h = v.model:GetWidth() / 2, v.model:GetHeight() / 2
            hit.x = math.max(w, math.min(2040 - w, hit.originX + (x - hit.startX) / scale))
            hit.y = math.max(h, math.min(1120 - h, hit.originY - (y - hit.startY) / scale))
            v.model:ClearAllPoints()
            v.model:SetPoint("CENTER", v.frame, "TOPLEFT", hit.x, -hit.y)
        end
        hit:SetScript("OnDragStart", function()
            if P.Combat() then return end
            hit.startX, hit.startY = GetCursorPosition()
            hit.originX, hit.originY = v.cx, v.cy
            hit.key = Suite.AFKLayouts[ui.config.layout][1]
            Move()
            hit:SetScript("OnUpdate", Move)
        end)
        hit:SetScript("OnHide", Stop)
        hit:SetScript("OnDragStop", function()
            local key = hit.key
            Stop()
            if key and not P.Combat() and key == Suite.AFKLayouts[ui.config.layout][1] then
                P.SetMany("afkScreen", { [key .. "X"] = math.floor(hit.x), [key .. "Y"] = math.floor(hit.y) })
            end
        end)
        v.handleButton = hit
        hit:SetAllPoints(v.model)
    end
    v.handleButton:Show()
end

function V.ReleaseAFK(ui)
    ui.afkSample = nil
    if ui.afkView then Suite.AFKView.Hide(ui.afkView) end
    if ui.afk and ui.afk.loaded then
        ui.afk.model:ClearModel()
        ui.afk.loaded = nil
    end
end

-- A tab owns its event list. Rebind only when the visible data sources
-- change. Character models also depend on equipment when the rails are off.
function V.WatchAFK(ui, config)
    local def = Suite.AFKLayouts[config.layout or 1]
    local mask = config[def[1] .. "Fields"] or def.mask
    local actor, gear, zone = Suite.AFKFieldOn(mask, 1), Suite.AFKFieldOn(mask, 5), Suite.AFKFieldOn(mask, 6)
    local flags = (actor and 1 or 0) + (gear and 2 or 0) + (zone and 4 or 0)
    if ui.afkWatch == flags then return end
    ui.afkWatch = flags
    local host = ui.host
    host:UnregisterAllEvents()
    host:RegisterEvent("PLAYER_REGEN_DISABLED")
    if actor then host:RegisterEvent("UNIT_MODEL_CHANGED") end
    if gear or actor then host:RegisterEvent("PLAYER_EQUIPMENT_CHANGED") end
    if zone then host:RegisterEvent("ZONE_CHANGED_NEW_AREA") end
end

local function PaintSurface(ui, A)
    if not ui.afkView then
        local panel = CreateFrame("Frame", nil, ui.canvas)
        panel:SetPoint("TOPLEFT")
        panel:SetSize(2040, 1120)
        panel:SetScale(720 / 2040)
        ui.afkView = A.Create(panel)
    end
    A.Paint(ui.afkView, ui.config, nil, true)
    if ui.host then DragHandle(ui, ui.afkView) end
end

local function ClassicModel(afk, config, mask, inset)
    if not Suite.AFKFieldOn(mask, 1) then
        if afk.loaded then afk.model:ClearModel() end
        if afk.model then afk.model:Hide() end
        afk.loaded = nil
        return
    end
    if not afk.model then
        afk.model = CreateFrame("PlayerModel", nil, afk.host)
        afk.model:EnableMouse(false)
    end
    local scale = (config.classicScale or 100) / 100
    afk.model:ClearAllPoints()
    afk.model:SetPoint("CENTER", afk.host, "CENTER", 0, -inset * .176)
    afk.model:SetSize(276 * scale, (340 - inset * .353) * scale)
    afk.model:Show()
    if not afk.loaded then
        afk.model:SetUnit("player")
        afk.model:SetPortraitZoom(0)
        afk.model:SetRotation(0)
        afk.loaded = true
    end
    if config.classicCamera == false then afk.model:SetRotation(0) end
end

local function Classic(ui)
    local config, def = ui.config, Suite.AFKLayouts[1]
    local mask = config.classicFields or def.mask
    local inset = Suite.AFKClassicInset(mask)
    local afk = ui.afk or Create(ui)
    ui.afk = afk
    afk.host:Show()
    ClassicModel(afk, config, mask, inset)
    if inset > 0 then
        local A = P.AFKEditor.Runtime()
        if A then PaintSurface(ui, A) end
    elseif ui.afkView then Suite.AFKView.Hide(ui.afkView) end
    local accent = { Suite.RGB(config.classicAccent or def[4]) }
    for i = 1, 2 do
        local x = (i - 1) * 512
        V.ShapePanel(V.Fill(ui, x, 0, 208, 396, { .004, .008, .014 }, .95), .004, .008, .014, .95)
        afk.rules[i] = V.Fill(ui, x + 14, -78, 180, 1, accent, .72)
    end
    local primary, muted = { Suite.AFKTextRGB(config.textColor, WHITE) }, { Suite.AFKTextRGB(config.mutedColor, MUTED) }
    if Suite.AFKFieldOn(mask, 2) then V.Label(ui, UnitName("player"), 18, -18, 180, 22, primary) end
    afk.class = nil
    if Suite.AFKFieldOn(mask, 3) then
        local level = UnitLevel("player")
        local class = Suite.PublicText((UnitClass("player"))) or ""
        if Suite.Number(level) and level > 0 then class = Tr("LEVEL %d"):format(level) .. "  " .. class end
        afk.class = V.Label(ui, class, 18, -51, 180, 11, accent)
    end
    V.Label(ui, Tr("AFK"), 532, -8, 170, 30, primary)
    afk.subtitle = V.Label(ui, Tr("AWAY FROM KEYBOARD"), 532, -38, 176, 9, accent)
    if Suite.AFKFieldOn(mask, 6) then V.Label(ui, GetZoneText(), 532, -56, 170, 12, muted) end
    for _, icon in ipairs(afk.icons) do icon:Hide() end
    if not Suite.AFKFieldOn(mask, 5) then return end
    local count = Suite.AFKSlotCount()
    local spacing = count >= Suite.AFK_RANGED_ROW and 29 or 32
    for index = 1, count do PaintSlot(ui, afk, index, spacing) end
end

-- Compare values, not just the profile table. Settings are written in place.
-- Keep this local to a visible preview. Events, hide and combat discard it.
local function Remember(ui, config, def)
    local p = def[1]
    local sample = ui.afkSample or {}
    ui.afkSample = sample
    sample.source, sample.def = config, def
    Suite.AFKTextChanged(sample, config)
    sample.shape = Suite.Shape.Revision()
    sample.mask, sample.variant = config[p .. "Fields"] or def.mask, config[p .. "Variant"]
    sample.message, sample.accent = config[p .. "Message"], config[p .. "Accent"]
    sample.scale, sample.dim = config[p .. "Scale"], config[p .. "Dim"]
    sample.x, sample.y, sample.camera = config[p .. "X"], config[p .. "Y"], config[p .. "Camera"]
end

-- The picker streams values while dragging. Only change the regions painted
-- with the active accent, keeping the opacity of each rule or progress bar.
local function Recolor(ui, hex)
    local r, g, b = Suite.RGB(hex)
    local afk = ui.afk
    if afk and afk.host:IsShown() then
        for _, line in ipairs(afk.rules) do line:SetColorTexture(r, g, b, .72) end
        if afk.class then afk.class:SetTextColor(r, g, b) end
        afk.subtitle:SetTextColor(r, g, b)
    end
    local view = ui.afkView
    if not view or not view.frame:IsShown() then return end
    for region, alpha in pairs(view.tint) do
        if alpha == true then region:SetTextColor(r, g, b)
        else region:SetColorTexture(r, g, b, alpha) end
    end
end

function V.SyncAFK(ui)
    local c, prev = ui.config, ui.afkSample
    if not prev or prev.source ~= c or prev.def ~= Suite.AFKLayouts[c.layout or 1] then return false end
    local def = prev.def
    local p = def[1]
    if Suite.AFKTextChanged(prev, c) or prev.shape ~= Suite.Shape.Revision()
        or prev.mask ~= (c[p .. "Fields"] or def.mask) or prev.variant ~= c[p .. "Variant"]
        or prev.message ~= c[p .. "Message"] then return false end
    if prev.accent ~= c[p .. "Accent"] then
        prev.accent = c[p .. "Accent"]
        Recolor(ui, prev.accent or def[4])
    end
    local dim, scale, camera = c[p .. "Dim"], c[p .. "Scale"], c[p .. "Camera"]
    if prev.dim ~= dim then
        ui.fills[1]:SetColorTexture(.012, .022, .035, .35 + .0065 * (dim or def[3]))
        prev.dim = dim
    end
    local view = ui.afkView
    if view and view.clock then Suite.AFKView.RefreshClock(view) end
    local x, y = c[p .. "X"], c[p .. "Y"]
    if prev.scale ~= scale or prev.x ~= x or prev.y ~= y or prev.camera ~= camera then
        if def == Suite.AFKLayouts[1] then
            ClassicModel(ui.afk, c, prev.mask, Suite.AFKClassicInset(prev.mask))
        elseif view and (view.hasModel or view.portrait) then
            Suite.AFKView.PositionActor(view, (scale or 100) / 100, x or -1, y or -1)
        end
        prev.scale, prev.x, prev.y, prev.camera = scale, x, y, camera
    end
    return true
end

-- Only fullscreen test and real AFK borrow the world camera.
V.Render.afkScreen = function(ui)
    local layout = ui.config.layout or 1
    local def = Suite.AFKLayouts[layout]
    local dim = (ui.config[def[1] .. "Dim"] or def[3]) / 100
    V.Tag(ui, "afk")
    V.Fill(ui, 0, 0, 720, 396, { .012, .022, .035 }, .35 + .65 * dim)
    if layout == 1 then
        Classic(ui)
    else
        if ui.afk then
            if ui.afk.loaded then V.ReleaseAFK(ui) end
            ui.afk.host:Hide()
        end
        local A = P.AFKEditor.Runtime()
        if not A then return 720, 396 end
        PaintSurface(ui, A)
    end
    if ui.host then Remember(ui, ui.config, def) end
    return 720, 396
end
