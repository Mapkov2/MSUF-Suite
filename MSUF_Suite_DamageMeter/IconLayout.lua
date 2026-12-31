local _, P = ...
local D, S = P.DamageMeter, P.Suite
local M = D.M

local function Holder(row)
    local frame = S.CreateFrame("Frame", nil, row)
    frame:SetAllPoints(row)
    frame:EnableMouse(false)
    return frame
end

function D.CreateRowSurfaces(row)
    if row.kind ~= "list" then return end
    row.iconHost, row.nameHost, row.valueHost = Holder(row), Holder(row), Holder(row)
end

-- Shared 1..30 slots, on Suite-owned frames only. Blizzard's live/forever
-- DamageMeterEntry.xml likewise owns an Icon frame beside its StatusBar.
-- Preview levels use one constant bias; their ordering stays identical.
local function Level(row, frame, layer, automatic, detail)
    local level = S.OwnedElementLevel(layer, detail)
    if level and row.win.menuPreview then
        level = level - S.LayerOrigin() + row:GetFrameLevel()
    end
    level = level or automatic
    if frame:GetFrameLevel() ~= level then frame:SetFrameLevel(level) end
end

function D.StyleRowSurfaces(row)
    D.ShapeRow(row)
    if row.kind ~= "list" then return end
    local c = row.menuConfig or M.config
    local automatic = row:GetFrameLevel() + 1
    if row.win.menuPreview and (not c.barsLayer or c.barsLayer <= 0) then
        -- The preview window lives on the menu's level. Preserve the live
        -- window's rank for the bar and the text and icons following it.
        local base = S.OwnedElementLevel(c["w" .. row.win.index .. "Layer"], 0)
        if base then automatic = automatic + base - S.LayerOrigin() end
    end
    Level(row, row.bar, c.barsLayer, automatic, 0)
    Level(row, row.nameHost, c.nameLayer, row.bar:GetFrameLevel() + 4, 8)
    Level(row, row.valueHost, c.valueLayer, row.bar:GetFrameLevel() + 4, 8)
    Level(row, row.iconHost, c.iconLayer, row.bar:GetFrameLevel() + 2, 0)
end

local function SkinShown(row, shown)
    if row.iconSkinShown == shown then return end
    row.iconSkinShown = shown
    row.iconSkinHost:SetShown(shown)
end

-- Material changes run with row style, never with a meter data update.
-- size comes from StyleRow: a secret spec texture makes icon:GetWidth() secret.
function D.StyleIconSkin(row, hasIcon, size)
    local look, host = (row.menuStyle or M.style).iconSkin, row.iconSkinHost
    if not look and not host then return end
    if not host then
        host = S.CreateFrame("Frame", nil, row.iconHost or row)
        host:EnableMouse(false)
        host:SetAllPoints(row.icon)
        row.iconSkinHost = host
    end
    host:SetFrameLevel((row.iconHost or row):GetFrameLevel() + 1)
    local w, h = size, size
    if row.iconSkinLook ~= look or row.iconSkinW ~= w or row.iconSkinH ~= h then
        row.iconSkinLook, row.iconSkinW, row.iconSkinH = look, w, h
        row.iconSkinApplied = P.NS.HostBridge.PaintIconSkin(host, look, w, h, row.icon) == true
    end
    SkinShown(row, hasIcon and row.iconShown and row.iconSkinApplied == true)
end

function D.SetIconShown(row, shown)
    if row.iconShown == shown then return end
    row.iconShown = shown
    row.icon:SetShown(shown)
    if row.activeIconBorder then
        row.activeIconBorder:SetShown(shown)
    elseif row.iconSkinHost then
        SkinShown(row, shown and row.iconSkinApplied == true)
    end
end
