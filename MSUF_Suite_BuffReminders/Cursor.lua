local _, P = ...
local NS, S = P.NS, P.Suite
local R = P.BuffReminders

local Public, IsCombatLocked = S.Public, NS.IsCombatLocked

local function Follow(driver)
    local self = driver.owner
    if not self.active or self.listen.suspended or IsCombatLocked() then
        driver:SetScript("OnUpdate", nil)
        return
    end
    local x, y = GetCursorPosition()
    if not Public(x) or not Public(y) then return end
    if driver.rawX == x and driver.rawY == y then return end
    local scale = UIParent:GetEffectiveScale()
    if not Public(scale) or scale <= 0 then return end
    driver.rawX, driver.rawY = x, y
    x, y = x / scale + (self.config.cursorOffsetX or 24), y / scale + (self.config.cursorOffsetY or 24)
    if driver.x == x and driver.y == y then return end
    driver.x, driver.y = x, y
    local host = self.view.host
    host:ClearAllPoints()
    host:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x, y)
    self.cursor.displaced = true
end

local function ScaleChanged(driver)
    driver.rawX, driver.rawY = nil, nil
    Follow(driver)
end

-- Stops following the cursor; the host stays where the cursor left it.
function R.StopCursor(self)
    local cursor = self.cursor
    local driver = cursor.driver
    if not driver then return end
    driver:SetScript("OnUpdate", nil)
    driver:UnregisterAllEvents()
    driver.x, driver.y, driver.rawX, driver.rawY = nil, nil, nil, nil
end

-- Stops following and, out of combat, puts the host back on its anchor.
local function ReturnToAnchor(self)
    local cursor = self.cursor
    if not cursor.driver then return end
    R.StopCursor(self)
    if not cursor.displaced or NS.IsCombatLocked() then return end
    cursor.displaced = nil
    R.PlaceAnchor(self)
end

-- Cursor movement has no event. Only visible, opted-in OOC reminders attach
-- this input reader; it never reads aura/item state or creates Lua tables.
function R.SyncCursor(self)
    local text = self.notices.text
    if not self.config.followCursor or S.editMode or self.listen.suspended or NS.IsCombatLocked()
        or not (self.view.shown > 0 or text and text ~= "" or R.OverviewShown(self)) then
        ReturnToAnchor(self)
        return
    end
    local cursor = self.cursor
    local driver = cursor.driver
    if not driver then
        -- A child of the host reads only while the host is on screen: it pauses
        -- in a fight and under a hidden UI (Alt+Z, a movie) and goes on after.
        driver = S.CreateFrame("Frame", nil, self.view.host)
        driver.owner = self
        driver:SetScript("OnEvent", ScaleChanged)
        cursor.driver = driver
    end
    driver.rawX, driver.rawY = nil, nil
    if driver.RegisterEvent then
        driver:RegisterEvent("UI_SCALE_CHANGED")
        driver:RegisterEvent("DISPLAY_SIZE_CHANGED")
    end
    driver:SetScript("OnUpdate", Follow)
    Follow(driver)
end
