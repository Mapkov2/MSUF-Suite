local _, P = ...
local NS, S = P.NS, P.Suite
local ID = "chamberControls"
local spec = S.catalog[ID]
if not spec then return end

local M = { addons = { Blizzard_TrainingRoom = true } }
local panel, x, y, placing

local function VisiblePanel()
    if not panel or NS.Safety.IsForbidden(panel) then return end
    local inside = spec.isInTrainingRoom()
    if not NS.Public(inside) or not inside then return end
    local visible = panel:IsVisible()
    if NS.Public(visible) and visible then return panel end
end

-- PTR2 74ed16a8, Blizzard_TrainingRoom/TrainingRoomEncounterPanel.xml:
-- the right column lays out this panel with a single SetPoint. Let Blizzard
-- lay out the column, then retain only this panel's new anchor for Reset.
local function Pin(frame, nativeLayout)
    if not x or placing or not VisiblePanel() then return end
    placing = true
    if nativeLayout then M.context:RestorePoints(frame) end
    M.context:UnprotectedAnchor(frame, "CENTER", UIParent, "CENTER", x, y)
    placing = false
end

local function NativePoint(frame)
    Pin(frame, true)
end

local function Place(newX, newY)
    if not VisiblePanel() then return false end
    if not M.pointHooked then
        hooksecurefunc(panel, "SetPoint", NativePoint)
        M.pointHooked = true
    end
    x, y = newX, newY
    Pin(panel)
    return true
end

local function Capture(origin)
    local frame = VisiblePanel()
    if not frame or M.config.moved then return end
    local cx, cy = frame:GetCenter()
    local rx, ry = UIParent:GetCenter()
    local scale, rootScale = frame:GetEffectiveScale(), UIParent:GetEffectiveScale()
    if S.Finite(cx) and S.Finite(cy) and S.Finite(rx) and S.Finite(ry)
        and S.Finite(scale) and scale > 0 and S.Finite(rootScale) then
        origin.x, origin.y = cx - rx * rootScale / scale, cy - ry * rootScale / scale
    end
end

function M:RegisterMovers()
    S.RegisterOwnedMover(ID, "controls", {
        label = TRAINING_ROOM_ENCOUNTER_PANEL_TITLE, getFrame = VisiblePanel, order = 628,
        xKey = "x", yKey = "y", capture = Capture, place = Place, openSettings = false,
        moveValues = { moved = true }, historyKeys = { "moved" }, resetKeys = { "moved" },
    })
end

local function Release(self)
    x, y = nil, nil
    if panel then self.context:RestorePoints(panel) end
end

M.Disable = Release

function M:Refresh()
    if self.config.moved and VisiblePanel() then
        Place(self.config.x, self.config.y)
    else
        Release(self)
    end
end

local function VisibilityChanged()
    if not M.active then return end
    M:Refresh()
    if S.editMode then S.RefreshOwnedMovers(ID) end
end

local function Attach(self)
    local frame = _G.TrainingRoomEncounterPanel
    if not frame or NS.Safety.IsForbidden(frame) then return end
    if not panel then
        panel = frame
        panel:HookScript("OnShow", VisibilityChanged)
        panel:HookScript("OnHide", VisibilityChanged)
    end
    self.context:RemoveEvent("ADDON_LOADED")
    VisibilityChanged()
end

function M:Enable()
    if _G.TrainingRoomEncounterPanel then Attach(self) else self.context:Event("ADDON_LOADED", Attach) end
end

S.Install(ID, M)
