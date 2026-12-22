local _, P = ...
local NS, S = P.NS, P.Suite

-- C_OS.CopyToClipboard is restricted. Keep the last public spell tooltip ID
-- for a user-invoked, selected edit box instead.
local M = {}
local COMMAND = "MSUFSUITECOPYSPELL"

local function ShowCopy(message)
    if not M.active then return end
    local id = M.lastID
    local typed = S.PublicText(message)
    if typed and typed:match("^%s*%d+%s*$") then
        local parsed = tonumber(typed)
        if S.Finite(parsed) and parsed > 0 then id = parsed end
    end
    if not S.Finite(id) or id < 1 then
        S.Print(S.Text("Hover a spell first, then use /msufcopyspell"))
        return
    end
    M.dialog = M.dialog or S.QoLCopyDialog("Copy spell ID", "Press Ctrl+C to copy", 270)
    S.QoLShowCopy(M.dialog, tostring(math.floor(id)))
end

local function Spell(_, data)
    local id = data.id
    if S.Finite(id) and id > 0 then M.lastID = math.floor(id) end
end

-- Fetch the current tooltip only on a user action. No item or unit hover hook.
local function Current()
    local lines = S.TooltipLines
    local tip, data = lines.Open()
    if not data then
        local native = lines.NativeUnitTooltip()
        if native then tip, data = lines.Open(native) end
    end
    if not data then
        local panel = lines.UnitPanel()
        if panel then tip, data = lines.Open(panel) end
    end
    if not data or not S.Finite(data.type) then return end
    local types, id, label = Enum.TooltipDataType
    if data.type == types.Unit then
        local guid = S.PublicText(data.guid)
        if not guid then
            local unit = lines.UnitName(data) or P.TooltipUnitDetails.Token(tip, data)
            if unit then guid = S.PublicText(UnitGUID(unit)) end
        end
        if guid and (guid:match("^Creature%-") or guid:match("^Vehicle%-")) then
            id, label = tonumber((select(6, strsplit("-", guid)))), "Creature ID"
        end
    elseif data.type == types.Item then
        id, label = data.id, "Item ID"
    elseif data.type == types.Spell or data.type == types.UnitAura then
        id, label = data.id, "Spell ID"
    else
        return
    end
    local first = S.PublicField(S.PublicField(data, "lines"), 1)
    local name = S.PublicText(S.PublicField(first, "leftText"))
    if name then name = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    if S.Finite(id) and id > 0 then return tostring(id), name, label end
    return nil, name
end

local function CopyCurrent()
    if not M.active or NS.InCombat() then return end
    local id, name, label = Current()
    if not id and not name then
        S.Print(S.Text("No readable item, spell, aura or unit tooltip."))
        return
    end
    local box = M.chooser
    if not box then
        box = S.QoLCopyDialog("Copy Anything", "Press Ctrl+C to copy", 398, { rows = 2, height = 190 })
        M.chooser = box
    end
    local first, second = box.rows[1], box.rows[2]
    first.message, second.message = id or name, id and name or nil
    first.label:SetText(id and (S.Text(label) .. "  " .. id) or name)
    first:Show()
    second.label:SetText(second.message or "")
    second:SetShown(second.message ~= nil)
    S.QoLShowCopy(box, first.message)
end

local KEYS = { [2] = "CTRL-SHIFT-C", [3] = "ALT-SHIFT-C", [4] = "CTRL-ALT-C" }
function M:Refresh()
    if not NS.Client or NS.Client.isForever then return end
    if NS.InCombat() then S.Queue("tooltipSpellCopy") return end
    local key = self.active and KEYS[self.config.copyKey]
    if self.bound == key then return end
    if self.bound then ClearOverrideBindings(self.binding) self.bound = nil end
    if not key then return end
    local other = GetBindingAction(key, true)
    if not S.Public(other) or other ~= "" then
        S.Print(S.Text("Copy Anything shortcut is already in use."))
        return
    end
    if not self.binding then
        self.binding = S.CreateFrame("Button", "MSUFSuiteCopyTooltip", UIParent)
        self.binding:RegisterForClicks("LeftButtonUp")
        self.binding:SetScript("OnClick", CopyCurrent)
    end
    SetOverrideBindingClick(self.binding, false, key, self.binding:GetName(), "LeftButton")
    self.bound = key
end

function M:Enable()
    S.RegisterSlash(COMMAND, ShowCopy, "/msufcopyspell")
    S.TooltipLines.Add(self, "Spell", Spell)
    if NS.Client and not NS.Client.isForever then
        S.RegisterSlash("MSUFSUITECOPY", CopyCurrent, "/msufcopy")
        self:Refresh()
    end
end

function M:Disable()
    if NS.Client and not NS.Client.isForever then S.UnregisterSlash("MSUFSUITECOPY", CopyCurrent) end
    if self.bound then ClearOverrideBindings(self.binding) self.bound = nil end
    if self.chooser then S.QoLClearCopy(self.chooser) end
    S.UnregisterSlash(COMMAND, ShowCopy)
    self.lastID = nil
    if self.dialog then S.QoLClearCopy(self.dialog) end
end

S.Install("tooltipSpellCopy", M)
