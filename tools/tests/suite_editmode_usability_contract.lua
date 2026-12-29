local root=assert(arg[1],"repository root required")
local combat,registers,applies,hides=false,0,0,0
local frame={points={},scale=1}
function frame:GetScale() return self.scale end
function frame:ClearAllPoints() self.points={} end
function frame:SetPoint(...) self.points={...} end
UIParent={}
local configs={main={x=5,y=7,width=100,height=20,scale=100},secondary={x=0,y=0,width=100,height=20,scale=100}}
local NS={DB={},Safety={IsForbidden=function() return false end},IsCombatLocked=function() return combat end}
local rules={x={min=-500,max=500,default=0},y={min=-500,max=500,default=0},width={min=50,max=300,default=100},height={min=10,max=60,default=20},scale={min=50,max=200,default=100}}
local S={catalog={main={rules=rules},secondary={rules=rules}},states={main={active=true},secondary={active=true}},instances={}}
S.Finite=function(v) return type(v)=="number" and v==v end
S.Text=function(v) return "translated:"..v end
S.Config=function(id) return configs[id] end
S.SetMany=function(id,values) for k,v in pairs(values) do configs[id][k]=v end;return true end
S.Set=function(id,k,v) return S.SetMany(id,{[k]=v}) end
S.CommitEditPosition=function(id,values) if combat then return false end;return S.SetMany(id,values) end
S.Apply=function() applies=applies+1 end
S.Dispatch=function(fn,...) return pcall(fn,...) end
-- An active module has its instance (Suite.lua ApplyModule); Edit Mode entry asks it for its movers.
S.instances.main,S.instances.secondary={HideEditPreview=function() hides=hides+1 end},{}
local records={}
MSUF_EditModeAPI={RegisterElement=function(owner,element) registers=registers+1;records[owner.."/"..element.id]=element;return true end,
    RegisterSessionListener=function(_,callback) S.session=callback end,IsActive=function() return false end,
    UnregisterOwner=function(owner) for key in pairs(records) do if key:find(owner,1,true)==1 then records[key]=nil end end end,
    UnregisterSessionListener=function() S.session=nil end}
assert(loadfile(root.."/MSUF_Suite_Modules/EditMode.lua"))("test",{NS=NS,Suite=S})
local visible=true
local previewX
assert(S.RegisterOwnedMover("main","main",{label="Main",getFrame=function() return frame end,xKey="x",yKey="y",point="CENTER",
    visible=function() return visible end,sizeKeys={"width","height","scale"},historyKeys={"width"},
    onPreviewMove=function() previewX=frame.points[4] end}))
local element=records["MSUFSuite.main/main"]
-- Sizes are popup fields only: the host's read-only W/H line stays off for every Suite element.
assert(element.sizeSummary==false,"a Suite element keeps the host's W/H readout")
assert(element.isEnabled());visible=false;assert(not element.isEnabled(),"inactive element visibility predicate ignored");visible=true
local controls={};for _,control in ipairs(element.extraControls) do controls[control.id]=control end
assert(controls.width.label=="translated:Width" and controls.height.label=="translated:Height","generic sizing labels not localized")
local before=element.captureState();assert(controls.width.set(140) and controls.height.set(30))
assert(element.restoreState(before) and configs.main.width==100 and configs.main.height==20,"dimension edits lost undo/discard baseline")
assert(element.movePosition({state=before,deltaX=10,deltaY=-2,phase="drag"}) and frame.points[4]==15 and configs.main.x==5,"drag preview wrote saved position")
assert(previewX==15,"dependent surfaces were not updated after placement")
assert(element.movePosition({state=before,deltaX=10,deltaY=-2,phase="commit"}) and configs.main.x==15,"drag commit failed")
combat=true;assert(not element.movePosition({state=before,deltaX=1,deltaY=1,phase="commit"}),"combat mutation accepted")
S.SetEditMode(true);S.SetEditMode(false);assert(hides==1,"combat exit deferred own-preview cleanup")
combat=false
NS.DB={};assert(not element.restoreState(before),"old profile drag state restored into new profile")
assert(S.RegisterOwnedMover("main","main",{getFrame=function() return frame end,xKey="x",yKey="y"}) and registers==1,"cached mover allocated again")
assert(S.RegisterOwnedMover("secondary","child",{label="Child",getFrame=function() return frame end,xKey="x",yKey="y"}))
local child=records["MSUFSuite.secondary/child"]
for _,control in ipairs(child.extraControls) do assert(control.id~="width" and control.id~="height" and control.id~="scale","child mover incorrectly edits parent module size") end
assert(S.RegisterOwnedMover("secondary","native",{label="Native",getFrame=function() return frame end,
    nativePosition={capture=function() return {} end,restore=function() return true end,move=function() return true end}}))
assert(records["MSUFSuite.secondary/native"].sizeSummary==false,"a native-position element keeps the host's W/H readout")
-- The host refuses an element with a control label over 40 bytes: a long translation is cut at a character boundary.
assert(S.RegisterOwnedMover("secondary","long",{label="Long",getFrame=function() return frame end,xKey="x",yKey="y",quickPosition=false,
    extraControls={{id="w",label="a"..("\209\143"):rep(20),kind="number",min=1,max=2,get=function() return 1 end,set=function() return true end}}}))
assert(records["MSUFSuite.secondary/long"].extraControls[1].label=="a"..("\209\143"):rep(19),"a long control label was not cut at a character boundary")
-- A saved attachment must survive a host without the optional frame-anchor service.
do
    local id = "legacy"
    configs[id] = { x = 7, y = 8, frameAnchor = "target" }
    S.catalog[id] = { rules = { x = rules.x, y = rules.y, frameAnchor = { default = "" } } }
    S.states[id], S.instances[id] = { active = true }, {}
    local wasActive = MSUF_EditModeAPI.IsActive
    MSUF_EditModeAPI.IsActive = function() return true end
    MSUF_EditModeAPI.GetCapabilities = function() return { choiceControls = true, positionFields = true } end
    local previousHost = MSUF_NS
    local function CheckFallback(host)
        MSUF_NS = host
        assert(S.RegisterOwnedMover(id, "bar", { label = "Bar", xKey = "x", yKey = "y",
            getFrame = function() return frame end, point = "CENTER" }))
        assert(S.editMode, "registration while editing lost the active session")
        S.session(false)
        assert(not S.editMode, "legacy session did not end")
        local bar = records["MSUFSuite.legacy/bar"]
        assert(#bar.extraControls == 2 and bar.extraControls[1].positionAxis == "x"
            and bar.extraControls[2].positionAxis == "y", "missing service replaced owner offsets")
        assert(S.MoverParent(frame, configs[id].frameAnchor, "CENTER") == UIParent, "missing service lost screen fallback")
        S.RefreshMoverAnchors(id)
        S.UnregisterEditElements(id)
        assert(not records["MSUFSuite.legacy/bar"] and configs[id].frameAnchor == "target", "lost selection or stale mover")
    end

    -- A minimal Edit Mode host can register before Suite bridge services are available.
    for _, bridge in ipairs({ false, {}, { FrameAnchors = function() return nil end } }) do
        NS.HostBridge = bridge or nil
        CheckFallback(nil)
    end
    -- Action bars and CDM can load the base bridge without its optional anchor extension.
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridge.lua"))("MSUF_Suite", NS)
    CheckFallback(nil)
    assert(loadfile(root .. "/MSUF_Suite/Core/HostBridgeAnchors.lua"))("MSUF_Suite", NS)
    local function Partial(missing)
        local function Unexpected() error("incomplete host took the anchor without " .. missing) end
        local registry = { AnchorParent = Unexpected, IsAnchorTarget = Unexpected,
            HasAnchors = Unexpected, RefreshAnchor = Unexpected }
        registry[missing] = nil
        return { MSUF_EM2 = { Registry = registry } }
    end
    for _, host in ipairs({ false, {}, { MSUF_EM2 = { Registry = {} } },
        Partial("AnchorParent"), Partial("IsAnchorTarget"), Partial("HasAnchors"), Partial("RefreshAnchor") }) do
        CheckFallback(host or nil)
    end
    -- A missing provider at first use must not disable later attachments.
    local marker = {}
    MSUF_NS = { MSUF_EM2 = { Registry = {
        AnchorParent = function(_, key) return key == "target" and marker or UIParent end,
        IsAnchorTarget = function(key) return key == "target" end,
        HasAnchors = function() return frame.suiteAnchorParent ~= nil end,
        RefreshAnchor = function() end,
    } } }
    assert(S.RegisterOwnedMover(id, "bar", { label = "Bar", xKey = "x", yKey = "y",
        getFrame = function() return frame end, point = "CENTER" }))
    local bar = records["MSUFSuite.legacy/bar"]
    local choice = bar.extraControls[3]
    assert(choice and choice.id == "frameAnchor" and choice.get() == "target", "late service lost the saved picker")
    assert(S.MoverParent(frame, configs[id].frameAnchor, "CENTER") == marker, "late anchor service ignored")
    assert(S.MoverParent(frame) == UIParent and not frame.suiteAnchorParent, "late anchor was not released")
    S.session(false)
    S.UnregisterEditElements(id)
    MSUF_NS, MSUF_EditModeAPI.GetCapabilities = previousHost, nil
    MSUF_EditModeAPI.IsActive = wasActive
    S.states[id], S.instances[id], S.catalog[id], configs[id] = nil, nil, nil, nil
end
S.UnregisterEditElements("main");assert(not records["MSUFSuite.main/main"],"removed owner record survived")
-- Action bars and the Minimap can both be anchored to a screen edge with
-- local X = 0. Use the host's screen coordinate row when it supports one.
MSUF_EditModeAPI.GetCapabilities = function() return { positionFields = true } end
assert(S.RegisterOwnedMover("secondary", "oldEdge", {
    label = "Old host", getFrame = function() return frame end, xKey = "x", yKey = "y", point = "TOPRIGHT",
}))
local oldEdge = records["MSUFSuite.secondary/oldEdge"]
assert(#oldEdge.extraControls == 2 and oldEdge.extraControls[1].positionAxis == "x",
    "an older host lost its working owner offset controls")
MSUF_EditModeAPI.GetCapabilities = function() return { positionFields = true, relativePositionSteps = true } end
for _, edge in ipairs({ "LEFT", "TOPRIGHT" }) do
    local id = edge:lower()
    frame.scale = edge == "LEFT" and 0.8 or 2
    configs.secondary.x, configs.secondary.y = 0, -12
    assert(S.RegisterOwnedMover("secondary", id, {
        label = edge, getFrame = function() return frame end, xKey = "x", yKey = "y",
        point = edge, sizeKeys = { "width" },
    }))
    local registered = records["MSUFSuite.secondary/" .. id]
    assert(#registered.extraControls == 1 and registered.extraControls[1].id == "width",
        edge .. " mover still uses local X/Y and hides the host's screen position")
    assert(configs.secondary.x == 0 and configs.secondary.y == -12, "registration moved a saved edge layout")
    local state = registered.captureState()
    local dx = edge == "LEFT" and 1 or -1
    local delta = dx * math.max(1, frame.scale)
    local nextX = edge == "LEFT" and 1.3 or -1
    assert(registered.movePosition({ state = state, deltaX = delta, deltaY = 0, phase = "commit" }))
    assert(configs.secondary.x == nextX and configs.secondary.y == -12, "scaled screen step lost the original anchor offsets")
    assert(registered.restoreState(state) and configs.secondary.x == 0, "edge position undo failed")
end
frame.scale = 1

local relative = { { id = "relativeX", positionAxis = "x" }, { id = "relativeY", positionAxis = "y" } }
assert(S.RegisterOwnedMover("secondary", "relative", {
    label = "Relative", getFrame = function() return frame end, xKey = "x", yKey = "y",
    quickPosition = false, extraControls = relative,
}))
assert(records["MSUFSuite.secondary/relative"].extraControls == relative, "explicit relative controls were replaced")

do
    local config = { x = -28, y = -346, width = 290, height = 370, scale = 150,
        dockBelowMinimap = true, minimapDockGap = 10 }
    configs.objectives = config
    S.catalog.objectives = { rules = { x = rules.x, y = rules.y, dockBelowMinimap = { default = false } } }
    S.states.objectives = { active = true }
    S.Install = function(id, module) S.instances[id] = module end
    local dock = {}
    S.MinimapDock = { Anchor = function() return dock end }
    local tracker = { config = config, host = frame }
    function frame:GetScaledRect() return 850, 190, 290, 270 end
    function frame:GetEffectiveScale() return .75 end
    function UIParent:GetScaledRect() return 0, 0, 1200, 700 end
    function UIParent:GetEffectiveScale() return .5 end
    frame.scale = 1.5
    NS.Client = {}
    local private = { NS = NS, Suite = S, Objectives = { M = tracker, CONTENT_EVENTS = {}, COLLECTED_EVENTS = {} } }
    for _, file in ipairs({ "ObjectivesTracker", "Objectives" }) do
        assert(loadfile(dofile(root .. "/tools/tests/runtime_files.lua")(root, file) .. ".lua"))("test", private)
    end
    tracker:RegisterMovers()
    local mover = records["MSUFSuite.objectives/tracker"]
    assert(mover.isEnabled(), "the Wayfarer minimap dock hid the Objective Tracker mover")

    local before = mover.captureState()
    assert(before.values.dockBelowMinimap and before.values.x == -28 and before.values.y == -346)
    assert(before.origin.x == -80 and before.origin.y == -320, "first drag used the stale free position")
    assert(mover.movePosition({ state = before, deltaX = 15, deltaY = -30, phase = "preview" }))
    assert(frame.points[2] == UIParent and frame.points[4] == -70 and frame.points[5] == -340)
    assert(config.dockBelowMinimap and config.x == -28, "drag preview changed the profile")
    assert(mover.movePosition({ state = before, deltaX = .5, deltaY = 0, phase = "preview" }))
    assert(frame.points[2] == dock and frame.points[5] == -10,
        "returning to the starting position lost the live dock before a no-op release")
    assert(mover.movePosition({ state = before, deltaX = 15, deltaY = -30, phase = "commit" }))
    assert(not config.dockBelowMinimap and config.x == -70 and config.y == -340)
    assert(mover.restoreState(before) and config.dockBelowMinimap and config.x == -28 and config.y == -346,
        "undo did not restore the Wayfarer dock and saved offsets")

    assert(mover.movePosition({ state = mover.captureState(), deltaX = 1.5, deltaY = 0, phase = "commit" }))
    assert(not config.dockBelowMinimap and config.x == -79 and config.y == -320, "a one-pixel nudge used the old offsets")
    assert(mover.restoreState(before))
    dock = nil
    local free = mover.captureState()
    assert(mover.isEnabled() and free.origin.x == -28 and free.origin.y == -346,
        "the requested dock overrode the fallback position with no minimap")
    assert(mover.resetPosition() and config.dockBelowMinimap == false, "reset kept the active dock")
end

-- A module that starts without a mover still hears Edit Mode entry, which registers the one it added outside it.
do
    S.UnregisterEditElements("secondary")
    S.UnregisterEditElements("objectives")
    assert(not S.session, "the session listener outlived the last mover")
    local added = false
    configs.later, S.catalog.later, S.states.later = { x = 0, y = 0 }, { rules = rules }, { active = true }
    S.instances.later = { RegisterMovers = function()
        if added then S.RegisterOwnedMover("later", "bar", { label = "Bar", getFrame = function() return frame end, xKey = "x", yKey = "y" }) end
    end }
    S.RefreshEditMover("later")
    assert(S.session and not records["MSUFSuite.later/bar"], "a module that started without a mover hears no Edit Mode entry")
    added = true
    local oldEM, record, refreshed = MSUF_EM2, {}, 0
    S.SuppressHostElement("later", "Blizzard.Minimap", true)
    MSUF_EM2 = { ExternalElements = { GetRecord = function(key)
        assert(key == "Blizzard.Minimap")
        refreshed = refreshed + 1
        return record
    end } }
    -- The entry callback registers a new mover while the host already reports active.
    local wasActive = MSUF_EditModeAPI.IsActive
    MSUF_EditModeAPI.IsActive = function() return true end
    S.session(true)
    MSUF_EditModeAPI.IsActive = wasActive
    assert(refreshed == 1 and not record.isEnabled(), "host suppression must refresh once on entry")
    assert(records["MSUFSuite.later/bar"], "Edit Mode entry did not register the mover added outside it")
    S.session(false)
    assert(refreshed == 1, "Edit Mode exit refreshed host suppression")
    record = {}
    S.session(true)
    assert(refreshed == 2 and not record.isEnabled(), "recreated host element escaped suppression on re-entry")
    S.session(false)
    S.SuppressHostElement("later", "Blizzard.Minimap", false)
    assert(record.isEnabled(), "the released host element stayed suppressed")
    MSUF_EM2 = oldEM
end

-- The host seam: the settings caption names the module's page; a locked element names where its
-- position is set, handed only to a host that announces positionLockReason.
do
    local locked = true
    configs.dataTexts, S.states.dataTexts = { x = 0, y = 0 }, { active = true }
    S.catalog.dataTexts = { rules = rules, page = "suite_dataTexts" }
    local function Bar(elementID, extra)
        local spec = { label = "Data bar 1", getFrame = function() return frame end, xKey = "x", yKey = "y",
            isPositionLocked = function() return locked end }
        for key, value in pairs(extra or {}) do spec[key] = value end
        assert(S.RegisterOwnedMover("dataTexts", elementID, spec))
        return records["MSUFSuite.dataTexts/" .. elementID]
    end
    MSUF_EditModeAPI.GetCapabilities = function() return { positionLock = true } end
    local old = Bar("old")
    assert(old.settingsLabel == ("translated:Open %s settings"):format("translated:Data Bars"),
        "the settings caption does not name the Data Bars page: " .. tostring(old.settingsLabel))
    assert(old.isPositionLocked and old.positionLockReason == nil, "a host without positionLockReason was handed the field")
    MSUF_EditModeAPI.GetCapabilities = function() return { positionLock = true, positionLockReason = true } end
    local new = Bar("new")
    assert(new.positionLockReason == ("translated:Set in %s ›"):format("translated:Data Bars"),
        "the locked data bar does not say where its position is set: " .. tostring(new.positionLockReason))
    local none = Bar("none", { openSettings = false })
    assert(none.settingsLabel == nil and none.positionLockReason == nil, "a mover without settings named a page")
    local text = S.Text
    S.Text = function(v) return v == "Open %s settings" and ("\209\143"):rep(60) .. " %s" or text(v) end
    assert(Bar("long").settingsLabel == nil, "a caption over the host's 120 bytes was handed over")
    S.Text = text
end

print("PASS shared owned mover visibility, explicit sizing, localization, save/discard/profile/combat lifecycle")
