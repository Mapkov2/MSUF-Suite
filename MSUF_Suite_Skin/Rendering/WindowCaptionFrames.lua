local _, NS = ...
local Chrome, Safety = NS.WindowControlChrome, NS.Safety
local PlaceMinimize = Chrome.PlaceMinimize

function Chrome.CreateMinimize(state, close, level, click)
    local button = Safety.CreateChildFrame("Button", Chrome.Parent(state))
    Chrome.Control(button, "minimize", level)
    PlaceMinimize(button, state, close)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", click)
    return button
end

local function OnRestoreDragStart(bar)
    local taskbar = NS.SuiteCore().MinimizedWindows
    if not NS.IsCombatLocked() and not (taskbar and taskbar.IsDocked(bar)) then bar:StartMoving() end
end

local function OnRestoreDragStop(bar)
    bar:StopMovingOrSizing()
end

function Chrome.CreateRestore(state, click)
    local bar = CreateFrame("Button", nil, UIParent)
    bar:SetSize(154, 26)
    bar:SetFrameStrata("DIALOG")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:RegisterForDrag("LeftButton")
    bar:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    bar:SetScript("OnDragStart", OnRestoreDragStart)
    bar:SetScript("OnDragStop", OnRestoreDragStop)
    Chrome.PaintControl(bar, "popup")
    local label = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", 10, 0)
    label:SetPoint("RIGHT", -10, 0)
    label:SetJustifyH("LEFT")
    state.restoreLabel = label
    bar:SetScript("OnClick", click)
    bar:Hide()
    local taskbar = NS.SuiteCore().MinimizedWindows
    if taskbar then taskbar.Track(bar) end
    return bar
end

function Chrome.CreateCaption(state, level, click)
    if state.maximize or state.inventory and state.name ~= "BankFrame" then return end
    if not NS.WindowControlPolicy.CanFit(state) then state.closeOnly = true return end
    local parent = Chrome.Parent(state)
    local button = Safety.CreateChildFrame("Button", parent)
    state.maximize = button
    Chrome.Control(button, "maximize", level)
    button:RegisterForClicks("LeftButtonUp")
    button:SetScript("OnClick", click)
    return button
end
