local _, NS = ...

-- Minimize and the restore tab click Blizzard's own buttons from secure code.
--
-- ShowUIPanel, HideUIPanel and UpdateUIPanelPositions hand a window to the
-- panel manager through SetAttribute on its FramePositionDelegate
-- (Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua, live and
-- forever), and that attribute handler runs inside the call. From the skin's
-- click the manager's pass and the window's OnShow and OnHide ran under the
-- skin's taint, and the next native open read what they wrote (its panel
-- slots; QuestMapFrame_OnHide's DetailsFrame.questID, which the map's quest
-- pins read). WoW Forever's world map then called the protected
-- SetPassThroughButtons for each quest pin from tainted code
-- (MapCanvasMixin:AcquirePin -> CheckMouseButtonPassthrough): an
-- ADDON_ACTION_BLOCKED naming MSUF_Suite_Skin on the next M.
--
-- As the Suite's bag caption does (MSUF_Suite_Bags/BagCaption.lua), one
-- SecureActionButtonTemplate parented to UIParent covers the minimize cell or
-- the restore tab while the pointer rests on it out of combat. Its hardware
-- click makes SecureActionButton_OnClick click the window's X (minimize) or
-- the Blizzard button that opens the window (restore, Policy.Opener).
-- The cell and the tab keep their handlers for clicks the delegate does not
-- take. Windows without a reversible native click use their own geometry
-- path where available.
local Delegate = {}
NS.WindowControlDelegate = Delegate

local Safety, Policy = NS.Safety, NS.WindowControlPolicy
local RELEASE_KEY = "windowControls:releaseDelegate"
-- Our minimize cell or restore tab -> { state, role, prepare, finish }.
local bound = setmetatable({}, { __mode = "k" })
local secure

local function Forward(owner, script, ...)
    local handler = owner and owner:GetScript(script)
    if handler then handler(owner, ...) end
end

-- In combat only the bookkeeping waits: the state driver has hidden it. A
-- drag of the plain tab ends with it, whichever of the drag and click ends first.
local function Release()
    local owner = secure and secure.owner
    if not owner then return end
    if secure.dragging then
        secure.dragging = nil
        Forward(owner, "OnDragStop")
    end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(RELEASE_KEY, Release)
        return
    end
    secure.owner = nil
    secure:Hide()
    secure:ClearAllPoints()
    secure:SetAttribute("type1", nil)
    secure:SetAttribute("clickbutton1", nil)
    Forward(owner, "OnLeave")
end

local function OnLeave(button)
    if not button.dragging and not button.clicking then Release() end
end

local function Target(record)
    if record.role == "minimize" then
        if Policy.CanNativeMinimize(record.state) then return record.state.close end
    elseif record.state.minimized and not record.state.park
        and Safety.Read(record.state.frame, "IsShown") == false then
        return Policy.Opener(record.state)
    end
end

-- Place the restore tab before the native close changes the layout.
-- A window that may not go now gets no click.
-- While Blizzard's click runs the delegate stays: PostClick lets it go.
local function PreClick(button, mouseButton)
    button.clicking = true
    local record = bound[button.owner]
    if not record or mouseButton ~= "LeftButton" or InCombatLockdown() then return end
    -- The window can relayout while the proxy is shown. An old hit rectangle
    -- must never invoke the native button or prepare a minimize.
    if NS.IsCombatLocked() or Safety.Read(button.owner, "IsMouseOver") ~= true
        or Target(record) ~= button:GetAttribute("clickbutton1")
        or record.role == "minimize" and not record.prepare(record.state) then
        button:SetAttribute("type1", nil)
    end
end

-- Blizzard's X kept the window open: no tab. A right click on the tab is the
-- tab's own (it lets the window go).
local function PostClick(button, mouseButton)
    button.clicking = nil
    local owner = button.owner
    local record = bound[owner]
    if record and record.role == "minimize" and record.state.minimized then
        record.finish(record.state)
    elseif record and mouseButton == "RightButton" and Safety.Read(owner, "IsMouseOver") == true then
        Forward(owner, "OnClick", mouseButton)
    end
    Release()
end

-- A cell or tab that hid under the pointer (controls off, the window closed).
local function OwnerHidden(owner)
    if secure and secure.owner == owner and not secure.clicking then Release() end
end

-- The tab still moves: the drag is the tab's own and never clicks its opener.
local function DragStart(button)
    local record = bound[button.owner]
    if not record or record.role ~= "restore" or InCombatLockdown() then return end
    if Safety.Read(button.owner, "IsMouseOver") ~= true then return Release() end
    button:SetAttribute("type1", nil)
    button.dragging = true
    Forward(button.owner, "OnDragStart")
end

local function DragStop()
    Release()
end

local function Secure()
    if secure then return secure end
    secure = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    secure:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    secure:RegisterForDrag("LeftButton")
    secure:SetAttribute("useOnKeyDown", false)
    secure:SetScript("OnEnter", function(button) Forward(button.owner, "OnEnter") end)
    secure:SetScript("OnLeave", OnLeave)
    secure:SetScript("OnHide", Release)
    secure:SetScript("OnMouseDown", function(button) Forward(button.owner, "OnMouseDown") end)
    secure:SetScript("OnMouseUp", function(button) Forward(button.owner, "OnMouseUp") end)
    secure:SetScript("PreClick", PreClick)
    secure:SetScript("PostClick", PostClick)
    secure:SetScript("OnDragStart", DragStart)
    secure:SetScript("OnDragStop", DragStop)
    secure:Hide()
    RegisterStateDriver(secure, "visibility", "[combat] hide")
    return secure
end

local function Attach(owner)
    local record = bound[owner]
    if not record or NS.IsCombatLocked() or NS.Client.IsGamepadUI()
        or secure and (secure.clicking or secure.dragging) then return end
    local target = Target(record)
    if not target or Safety.IsForbidden(target) then return end
    local left, top = Safety.Read(owner, "GetLeft"), Safety.Read(owner, "GetTop")
    local width, height = Safety.Read(owner, "GetWidth"), Safety.Read(owner, "GetHeight")
    local scale, uiScale = Safety.Read(owner, "GetEffectiveScale"), UIParent:GetEffectiveScale()
    if not left or not top or not width or not height or width <= 0 or height <= 0
        or not scale or scale <= 0 or not Safety.Public(uiScale) or uiScale <= 0 then return end
    local ratio = scale / uiScale
    local button = Secure()
    -- Anchoring a secure button to the cell implicitly protects its window.
    -- Copy the hit rectangle in UIParent units and update its single anchor in place.
    button:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left * ratio, top * ratio)
    button:SetSize(width * ratio, height * ratio)
    button:SetFrameStrata(owner:GetFrameStrata())
    button:SetFrameLevel(owner:GetFrameLevel() + 5)
    button:SetAttribute("type1", "click")
    button:SetAttribute("clickbutton1", target)
    button.owner = owner
    NS.CombatGate.Cancel(RELEASE_KEY)
    button:Show()
    return true
end

-- The detached hit area must follow a caption or restore tab under a stationary cursor.
function Delegate.Refresh(owner)
    if not secure or secure.owner ~= owner or secure.clicking or secure.dragging or NS.IsCombatLocked() then return end
    if Safety.Read(owner, "IsVisible") ~= true or Safety.Read(owner, "IsMouseOver") ~= true or not Attach(owner) then
        Release()
    end
end

local function Bind(owner, state, role, prepare, finish)
    if not owner or bound[owner] then return end
    bound[owner] = { state = state, role = role, prepare = prepare, finish = finish }
    owner:HookScript("OnEnter", Attach)
    owner:HookScript("OnHide", OwnerHidden)
    if role == "restore" then hooksecurefunc(owner, "SetPoint", Delegate.Refresh) end
end

-- prepare(state): minimize's bookkeeping, false when the window may not go now.
-- finish(state): after Blizzard's X ran, the tab or nothing.
function Delegate.Bind(state, prepare, finish)
    Bind(state.minimize, state, "minimize", prepare, finish)
    Bind(state.restore, state, "restore")
end

-- Another Suite module's minimize cell over a window these controls own. It
-- binds on its first hover, so that hover attaches at once.
function Delegate.BindMinimize(owner, state, prepare, finish)
    if not owner or bound[owner] then return end
    Bind(owner, state, "minimize", prepare, finish)
    if Safety.Read(owner, "IsMouseOver") == true then Attach(owner) end
end

return Delegate
