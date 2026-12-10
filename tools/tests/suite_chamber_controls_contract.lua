local root = assert(arg[1])
local function Load(path, private)
    assert(loadfile(root .. "/" .. path))("MSUF_Suite", private)
end

local id, inside, combat, secret = "chamberControls", false, false, {}
local NS = { Client = { SupportsEvent = function() return true end }, Suite = { instances = {}, states = {} },
    Public = function(v) return v ~= secret end, Number = function(v) return type(v) == "number" end,
    PublicFunction = function(v) return type(v) == "function" and v end,
    PublicText = function(v) return type(v) == "string" and v ~= "" and v end,
    Finite = function(v) return type(v) == "number" end, Text = function(v) return v end,
    IsCombatLocked = function() return combat end, Safety = { IsForbidden = function(f) return f.forbidden end } }
MSUFSuite = NS
local S, private = NS.Suite, {}
Load("MSUF_Suite/Core/SuiteCatalog.lua", NS)
Load("MSUF_Suite/Core/Catalog/HUD.lua", NS)
assert(not NS.SuiteCatalog[id], "older clients must omit chamber controls")
Load("MSUF_Suite_Modules/Runtime.lua", private)
S.catalog = NS.SuiteCatalog
Load("MSUF_Suite_HUD/ChamberControls.lua", private)
assert(not S.instances[id])

C_TrainingRoom = { IsInTrainingRoom = function() return inside end }
Load("MSUF_Suite/Core/SuiteCatalog.lua", NS)
Load("MSUF_Suite/Core/Catalog/HUD.lua", NS)
assert(not NS.SuiteCatalog[id], "a partial client API must not register an untitled chamber module")

TRAINING_ROOM_ENCOUNTER_PANEL_TITLE = "localized chamber title"
C_TrainingRoom.IsInTrainingRoom = {}
Load("MSUF_Suite/Core/SuiteCatalog.lua", NS)
Load("MSUF_Suite/Core/Catalog/HUD.lua", NS)
assert(not NS.SuiteCatalog[id], "chamber controls require a callable room query")

C_TrainingRoom.IsInTrainingRoom = function() return inside end
Load("MSUF_Suite/Core/SuiteCatalog.lua", NS)
Load("MSUF_Suite/Core/Catalog/HUD.lua", NS)
S.catalog = NS.SuiteCatalog
local rules = assert(S.catalog[id], "missing Chamber Controls module").rules
assert(rules.enabled.default and not rules.moved.default)
local config = { moved = false, x = 0, y = 0 }
function S.Config() return config end
function S.CommitEditPosition(moduleID, values)
    assert(moduleID == id)
    for k, v in pairs(values) do config[k] = v end
    S.instances[id]:Refresh()
    return true
end
S.SetMany = S.CommitEditPosition

local element, refreshes, hooks = nil, 0, 0
MSUF_EditModeAPI = {
    RegisterElement = function(_, def) element = def return true end,
    RefreshOwner = function() refreshes = refreshes + 1 end,
}
Load("MSUF_Suite_Modules/EditMode.lua", private)
Load("MSUF_Suite_HUD/ChamberControls.lua", private)
local m = assert(S.instances[id])
m.active, m.config, m.context = true, config, S.NewContext(id)
S.states[id] = { active = true }
S.CreateFrame = function()
    return { SetScript = function(f, _, fn) f.event = fn end,
        RegisterEvent = function() end, UnregisterEvent = function() end }
end
local nativeParent, anchor, shown, scripts = {}, nil, false, {}
local frame = {
    IsVisible = function() return shown end, IsProtected = function() return false end,
    GetNumPoints = function() return anchor and 1 or 0 end,
    GetPoint = function() if anchor then return unpack(anchor) end end,
    ClearAllPoints = function() anchor = nil end,
    SetPoint = function(_, p, relative, edge, x, y) anchor = { p, relative, edge, x, y } end,
    GetCenter = function() return 1000, 550 end, GetEffectiveScale = function() return 1 end,
    GetScale = function() return 1.25 end, HookScript = function(_, key, fn) scripts[key] = fn end,
}
UIParent = { GetCenter = function() return 960, 540 end, GetEffectiveScale = function() return .8 end }
function hooksecurefunc(object, key, hook)
    assert(object == frame and key == "SetPoint")
    local original = object[key]
    object[key] = function(...) original(...) hook(...) end
    hooks = hooks + 1
end

m:Enable()
m:RegisterMovers()
assert(element.label == TRAINING_ROOM_ENCOUNTER_PANEL_TITLE and not element.openSettings and not element.isEnabled())
TrainingRoomEncounterPanel = frame
local router = m.context.frame
router:event("ADDON_LOADED", "Unrelated")
assert(not next(scripts))
router:event("ADDON_LOADED", "Blizzard_TrainingRoom")
inside, shown, S.editMode = true, true, true
frame:SetPoint("TOPRIGHT", nativeParent, "TOPRIGHT", 0, -70)
scripts.OnShow(frame)
assert(refreshes == 1 and element.isEnabled() and element.getFrame() == frame and hooks == 0)
local start = element.captureState()
assert(start.origin.x == 232 and start.origin.y == 118)
local request = { state = start, phase = "preview", deltaX = 25, deltaY = -50 }
assert(element.movePosition(request) and not config.moved)
assert(anchor[2] == UIParent and anchor[4] == 252 and anchor[5] == 78)
frame:SetPoint("TOPRIGHT", nativeParent, "TOPRIGHT", -2, -92)
assert(anchor[4] == 252 and anchor[5] == 78, "native layout interrupted drag")
assert(element.restoreState(start) and anchor[2] == nativeParent and anchor[5] == -92)
request.phase = "commit"
assert(element.movePosition(request) and config.moved and config.x == 252 and config.y == 78)
combat = true
frame:SetPoint("TOPRIGHT", nativeParent, "TOPRIGHT", -2, -104)
assert(anchor[2] == UIParent and anchor[4] == 252 and anchor[5] == 78)
assert(not element.movePosition(request))
combat = false
inside, shown = false, false
frame:ClearAllPoints()
scripts.OnHide(frame)
assert(not element.isEnabled() and not element.getFrame() and not anchor)
shown, inside = true, secret
assert(not element.isEnabled(), "room membership must be public")
inside = true
frame:SetPoint("TOPRIGHT", nativeParent, "TOPRIGHT", 0, -110)
scripts.OnShow(frame)
assert(element.isEnabled() and anchor[2] == UIParent and anchor[4] == 252 and hooks == 1)
assert(element.resetPosition() and not config.moved and anchor[2] == nativeParent and anchor[5] == -110)
assert(element.movePosition(request))
m.active = false
m:Disable()
assert(anchor[2] == nativeParent and anchor[5] == -110)
frame:SetPoint("TOPRIGHT", nativeParent, "TOPRIGHT", 0, -128)
assert(anchor[5] == -128, "disabled hook took back the native anchor")
print("chamber controls: late load, visibility, scaled drag, discard, commit, native layout, re-entry and reset passed")
