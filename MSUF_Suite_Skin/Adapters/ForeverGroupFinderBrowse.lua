local _, NS = ...

-- The native Forever tree still owns result order, selection and actions.
-- Its divider template supplies a separate row for each Suite conversation.
-- Verified against Gethe/wow-ui-source forever 733304dd, Mainline
-- Blizzard_GroupFinder_VanillaStyle and Blizzard_SharedXML/TreeListDataProvider.lua.
local Browse = {}
NS.ForeverGroupFinderBrowse = Browse
if not NS.Client.isForever then
    function Browse.Disable() end
    return
end
Browse.surfaces = setmetatable({}, { __mode = "k" })

local Safety, Kit = NS.Safety, NS.AdapterKit
local FOOTER_INSET, HEADER_HEIGHT, OPEN_HEIGHT = 55, 24, 144
local DUNGEONS, PAGE_SIZE = 2, 6
local PANEL = { role = "navigation", radius = 3, border = 0, opaqueFill = true, motion = false }
local INPUT = { role = "input", radius = 3, inset = 1 }
local BUTTON = { role = "button", radius = 3, inset = 1, useControlShape = false, ownedArt = true }
local PRIMARY = { role = "buttonPrimary", radius = 3, inset = 1, useControlShape = false, ownedArt = true }
local SHORTCUT = { role = "button", activeRole = "buttonPrimary", radius = 3, inset = 1, useControlShape = false, ownedArt = true }

local function ScrollBottom(box, pane)
    local count = Safety.Read(box, "GetNumPoints")
    if type(count) ~= "number" then return end
    for index = 1, count do
        local point, relativeTo, relative, x, y = Safety.Call(box, "GetPoint", index)
        if Safety.Public(point) and point == "BOTTOMRIGHT" and Safety.Public(relativeTo) and relativeTo == pane
            and Safety.Public(relative) and relative == "BOTTOMRIGHT"
            and Safety.Public(x) and type(x) == "number" and Safety.Public(y) and type(y) == "number" then
            return x, y
        end
    end
end

local function FitViewport(state)
    local box = state.box
    if NS.IsCombatLocked() or not Safety.CanControl(box, true)
        or (Safety.HasMethod(box, "IsAnchoringRestricted") and Safety.Read(box, "IsAnchoringRestricted") ~= false) then return end
    local x, y = ScrollBottom(box, state.pane)
    if not y then return end
    local native = x == state.appliedX and y == state.appliedY and state.nativeY or y
    local bottom = state.active and math.max(native, FOOTER_INSET) or native
    state.appliedX, state.appliedY, state.nativeY = x, bottom, native
    if bottom ~= y then box:SetPoint("BOTTOMRIGHT", state.pane, "BOTTOMRIGHT", x, bottom) end
end

local function FitFooter(state)
    local width = Safety.Read(state.pane, "GetWidth")
    if NS.IsCombatLocked() then return end
    local fitted = type(width) == "number" and width >= 248 and math.floor((width - 48) / 2)
    for button, original in pairs(state.footer) do
        if Safety.CanControl(button, true) then
            local current = Safety.Read(button, "GetWidth")
            if state.active and fitted and type(current) == "number" then
                if current ~= original.applied then original.width = current end
                original.applied = fitted
                if fitted ~= current then button:SetWidth(fitted) end
            elseif original.width and current == original.applied then
                button:SetWidth(original.width)
                original.applied = nil
            end
        end
    end
end

local function NodeData(node)
    local data = Safety.Public(node) and Safety.Field(node, "data")
    if Safety.Public(data) and type(data) == "table" then return data end
end

local function ResultID(node)
    local id = Safety.Field(NodeData(node), "resultID")
    if Safety.Public(id) and type(id) == "number" and id > 0 and id % 1 == 0 then return id end
end

local function Recipient(state, id)
    if not id or state.suite.ChatLocked() then return end
    local info = C_LFGList.GetSearchResultInfo(id)
    if not Safety.Public(info) or not info then return end
    local delisted, own = Safety.Field(info, "isDelisted"), Safety.Field(info, "hasSelf")
    if Safety.Public(delisted) and not delisted and Safety.Public(own) and not own then
        return state.suite.PublicText(Safety.Field(info, "leaderName"))
    end
end

local function WhisperKey(suite, name)
    if not name:find("-", 1, true) then
        local realm = suite.PublicText(GetNormalizedRealmName())
        if realm then name = name .. "-" .. realm end
    end
    return name:lower()
end

local function RefreshWhisperMask(state, name)
    name = state.suite.PublicText(name)
    if not name then return end
    name = name:lower()
    if name ~= "streamermode" and name ~= "streamernamemasking" and name ~= "whispermessagemasking" then return end
    local masked = state.maskEnabled("whisperMessageMasking")
    if state.masked == masked then return end
    state.masked = masked
    -- Inline history holds rendered lines only, never a second copy of private messages.
    for _, thread in pairs(state.contacts) do thread.widgets.history:Clear() end
end

-- Forever 2b3f0932 / 3b81db76, Blizzard_LFGVanilla_Browse.lua: Update hides
-- expired results, OnEnter assumes they're live. Moving a retained row skips Init.
local function RefreshMissingRow(row)
    if Safety.IsForbidden(row) then return end
    local id = row.resultID
    if not Safety.Public(id) or type(id) ~= "number" then return end
    local live = C_LFGList.HasSearchResultInfo(id)
    if not Safety.Public(live) or live ~= false or not Safety.Read(row, "IsShown") or not Safety.CanControl(row, true) then return end
    local update = Safety.ReadableMethod(_G, "LFGBrowseSearchEntry_Update") or Safety.GetMethod(row, "Update")
    if update then update(row) end
end

local function CheckResults(state)
    if state.active and state.pane:IsVisible() and not state.suite.ChatLocked() then
        Kit.ForEachRow(state.box, RefreshMissingRow)
    end
end

local function OnWhisper(state, event, body, sender, ...)
    if event == "LFG_LIST_UPDATE_SEARCH_RESULTS" or event == "PLAYER_REGEN_ENABLED" then return CheckResults(state) end
    if event == "CVAR_UPDATE" then return RefreshWhisperMask(state, body) end
    local suite = state.suite
    local lineID, guid = select(9, ...)
    body, sender = suite.PublicText(body), suite.PublicText(sender)
    if not state.active or not body or not sender or not suite.Finite(lineID) or lineID <= 0 or lineID % 1 ~= 0 then return end
    local key = WhisperKey(suite, sender)
    local thread = state.contacts[key]
    if not thread then return end
    CheckResults(state)
    local censored = C_ChatInfo.IsChatLineCensored(lineID)
    if not Safety.Public(censored) or censored ~= false then return end
    local from = sender
    if event == "CHAT_MSG_WHISPER_INFORM" then
        from = YOU or suite.PublicText(UnitName("player"))
    elseif state.maskWhisper then
        -- The native formatter compares both GUIDs when a sender is supplied.
        guid = suite.PublicText(guid)
        if guid and not suite.PublicText(UnitGUID("player")) then guid = nil end
        body = suite.PublicText(state.maskWhisper("WHISPER", body, guid))
        if not body then return end
    end
    local line = from and (from .. ": " .. body) or body
    thread.widgets.history:AddMessage((line:gsub("|", "||")))
end

local function SendWhisper(state, thread)
    if not state.active or not thread or state.expanded ~= thread or not thread.widgets.panel:IsVisible() then return end
    local suite, input = state.suite, thread.widgets.input
    local body = suite.PublicText(input:GetText())
    body = body and body:match("^%s*(.-)%s*$")
    if not body or body == "" or #body > 255 then return end
    if suite.ChatLocked() then
        NS.Print(suite.Text("Chat messages are blocked here right now; your reply was not sent."))
        return
    end
    C_ChatInfo.SendChatMessage(body, "WHISPER", nil, thread.name)
    input:SetText("")
    CheckResults(state)
end

local function CreateButton(parent, text, callback)
    local button = Safety.CreateChildFrame("Button", parent)
    local label = button:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    label:SetPoint("LEFT", 5, 0)
    label:SetPoint("RIGHT", -5, 0)
    label:SetWordWrap(false)
    button:SetFontString(label)
    button:SetNormalFontObject(GameFontHighlightSmall)
    button:SetDisabledFontObject(GameFontDisableSmall)
    button:SetText(text)
    button:SetScript("OnClick", Safety.Isolated(callback))
    return button, label
end

local function HideActivityTooltip(button)
    if Safety.Read(GameTooltip, "IsOwned", button) == true then GameTooltip:Hide() end
end

local function RefreshRail(state)
    local rail = state.rail
    local count = #rail.activities
    rail.previous:SetEnabled(rail.first > 1)
    rail.next:SetEnabled(rail.first + PAGE_SIZE <= count)
    for slot, button in ipairs(rail.buttons) do
        local item = rail.activities[rail.first + slot - 1]
        button.activity = item
        button:SetShown(item ~= nil)
        if item then
            button:SetText(item.shortName)
            NS.Surface.SetActive(button, rail.filters[item.id] == true)
        else
            HideActivityTooltip(button)
        end
    end
    rail.frame:SetShown(count > 0)
end

local function PageRail(state, direction)
    local rail = state.rail
    local first = rail.first + direction * PAGE_SIZE
    if first < 1 or first > #rail.activities then return end
    rail.first = first
    RefreshRail(state)
end

-- The native category responder resets its activity selection and searches
-- in one call. Shortcuts only inspect the resulting tree. Selecting a match
-- scrolls to the original row, where Blizzard still owns all group actions.
local function ClearMatches(rail)
    if not rail then return end
    wipe(rail.filters)
    wipe(rail.matches)
    rail.provider = nil
    if rail.results then rail.results.panel:Hide() end
end

local function Matches(rail, id)
    local info = C_LFGList.GetSearchResultInfo(id)
    if not Safety.Public(info) or not info then return end
    local delisted = Safety.Field(info, "isDelisted")
    if not Safety.Public(delisted) or delisted then return end
    local ids = Safety.Field(info, "activityIDs")
    if not Safety.Public(ids) or type(ids) ~= "table" or not canaccesstable(ids) then return end
    for _, activityID in ipairs(ids) do
        if Safety.Public(activityID) and rail.filters[activityID] then return true end
    end
end

local function CurrentResults(state)
    return Safety.Read(Safety.Read(state.box, "GetView"), "GetDataProvider")
end

local function BrowsingDungeons(state)
    local searching = Safety.Field(state.pane, "searching")
    return Safety.Public(searching) and searching == false
        and Safety.Read(Kit.Path(state.pane, "CategoryDropdown"), "GetValue") == DUNGEONS
end

local function PaintMatches(state, first)
    if not state.active or NS.IsCombatLocked() or state.suite.ChatLocked() then return end
    local rail = state.rail
    local results, count = rail.results, #rail.matches
    if not BrowsingDungeons(state) or rail.provider ~= CurrentResults(state) then
        ClearMatches(rail)
        return RefreshRail(state)
    end
    if first < 1 or (first > 1 and first > count) then return end
    results.first = first
    results.previous:SetEnabled(first > 1)
    results.next:SetEnabled(first + PAGE_SIZE <= count)
    local last = math.min(count, first + PAGE_SIZE - 1)
    results.title:SetText(count == 0 and LFG_LIST_NO_RESULTS_FOUND or first .. " - " .. last .. " / " .. count)
    for i, row in ipairs(results.rows) do
        local id = ResultID(rail.matches[first + i - 1])
        row:SetShown(id ~= nil)
        if id then
            local info = C_LFGList.GetSearchResultInfo(id)
            local name = Safety.Public(info) and state.suite.PublicText(Safety.Field(info, "leaderName"))
            row:SetText(name or UNKNOWN)
        end
    end
    results.panel:SetHeight(36 + math.min(count, PAGE_SIZE) * 25)
    results.panel:Show()
end

local function PickMatch(state, slot)
    local rail = state.rail
    if not state.active or NS.IsCombatLocked() or state.suite.ChatLocked() then return end
    local node = rail.matches[rail.results.first + slot - 1]
    local id = ResultID(node)
    local valid = id and CurrentResults(state) == rail.provider and BrowsingDungeons(state) and Matches(rail, id)
    ClearMatches(rail)
    RefreshRail(state)
    if valid then
        state.box:ScrollToElementData(node, ScrollBoxConstants.AlignCenter, 0, ScrollBoxConstants.NoScrollInterpolation)
    end
end

local function CreateMatches(state)
    local rail = state.rail
    local panel = Safety.CreateChildFrame("Frame", rail.frame)
    panel:SetPoint("TOPLEFT", rail.frame, "BOTTOMLEFT", 0, -3)
    panel:SetPoint("TOPRIGHT", rail.frame, "BOTTOMRIGHT", 0, -3)
    panel:SetFrameLevel((Safety.Read(state.box, "GetFrameLevel") or 0) + 30)
    panel:EnableMouse(true)
    Kit.Ensure(Browse, panel, PANEL)
    local results = { panel = panel, rows = {} }
    local function Control(text, x, callback)
        local button = CreateButton(panel, text, callback)
        button:SetPoint("TOPRIGHT", x, -5)
        button:SetSize(22, 22)
        NS.ControlSkin.ApplyButton(button, Browse.owner, BUTTON)
        return button
    end
    results.close = Control("X", -5, function()
        ClearMatches(rail)
        if not NS.IsCombatLocked() then RefreshRail(state) end
    end)
    results.next = Control(">", -31, function() PaintMatches(state, results.first + PAGE_SIZE) end)
    results.previous = Control("<", -57, function() PaintMatches(state, results.first - PAGE_SIZE) end)
    results.title = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    results.title:SetPoint("RIGHT", results.previous, "LEFT", -5, 0)
    results.title:SetPoint("LEFT", panel, "TOPLEFT", 8, -16)
    for slot = 1, PAGE_SIZE do
        local row = CreateButton(panel, "", function() PickMatch(state, slot) end)
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 5, -31 - (slot - 1) * 25)
        row:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -5, -31 - (slot - 1) * 25)
        row:SetHeight(23)
        NS.ControlSkin.ApplyButton(row, Browse.owner, BUTTON)
        results.rows[slot] = row
    end
    return results
end

local function ToggleActivity(state, button)
    if not state.active or not button.activity or NS.IsCombatLocked() or state.suite.ChatLocked()
        or not BrowsingDungeons(state) then return end
    local rail, id = state.rail, button.activity.id
    local provider = CurrentResults(state)
    if provider ~= rail.provider then ClearMatches(rail) end
    rail.filters[id] = not rail.filters[id] or nil
    RefreshRail(state)
    if not next(rail.filters) then return ClearMatches(rail) end
    rail.provider = provider
    wipe(rail.matches)
    if Safety.HasMethod(provider, "EnumerateEntireRange") then
        for _, node in provider:EnumerateEntireRange() do
            local result = ResultID(node)
            if result and Matches(rail, result) then table.insert(rail.matches, node) end
        end
    end
    rail.results = rail.results or CreateMatches(state)
    PaintMatches(state, 1)
end

local function PaintRail(rail)
    if rail.results then
        local results = rail.results
        Kit.Ensure(Browse, results.panel, PANEL)
        for _, button in ipairs({ results.previous, results.next, results.close }) do NS.ControlSkin.ApplyButton(button, Browse.owner, BUTTON) end
        for _, row in ipairs(results.rows) do NS.ControlSkin.ApplyButton(row, Browse.owner, BUTTON) end
    end
    NS.ControlSkin.ApplyButton(rail.previous, Browse.owner, BUTTON)
    NS.ControlSkin.ApplyButton(rail.next, Browse.owner, BUTTON)
    for _, button in ipairs(rail.buttons) do NS.ControlSkin.ApplyButton(button, Browse.owner, SHORTCUT) end
end

local function CreateRail(state)
    local frame = Safety.CreateChildFrame("Frame", state.pane)
    frame:SetPoint("TOPLEFT", 12, -79)
    frame:SetPoint("TOPRIGHT", -12, -79)
    frame:SetHeight(24)
    local rail = { frame = frame, first = 1, activities = {}, buttons = {}, filters = {}, matches = {} }
    local previous = CreateButton(frame, "<", function() PageRail(state, -1) end)
    local nextPage = CreateButton(frame, ">", function() PageRail(state, 1) end)
    previous:SetSize(22, 24)
    nextPage:SetSize(22, 24)
    previous:SetPoint("LEFT")
    nextPage:SetPoint("RIGHT")
    rail.previous, rail.next = previous, nextPage
    local lane = Safety.CreateChildFrame("Frame", frame)
    lane:SetPoint("TOPLEFT", previous, "TOPRIGHT", 4, 0)
    lane:SetPoint("BOTTOMRIGHT", nextPage, "BOTTOMLEFT", -4, 0)
    for slot = 1, PAGE_SIZE do
        local button, label = CreateButton(lane, "", function(self) ToggleActivity(state, self) end)
        label:SetJustifyH("LEFT")
        button:SetHeight(24)
        button:SetPoint("LEFT", rail.buttons[slot - 1] or lane, slot == 1 and "LEFT" or "RIGHT", slot == 1 and 0 or 3, 0)
        button:SetScript("OnEnter", function(self)
            if self.activity then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(self.activity.name)
                GameTooltip:Show()
            end
        end)
        button:SetScript("OnLeave", HideActivityTooltip)
        button:SetScript("OnHide", HideActivityTooltip)
        rail.buttons[slot] = button
    end
    local function FitSlots()
        local width = math.max(1, (lane:GetWidth() - (PAGE_SIZE - 1) * 3) / PAGE_SIZE)
        for _, button in ipairs(rail.buttons) do button:SetWidth(width) end
    end
    lane:SetScript("OnSizeChanged", FitSlots)
    FitSlots()
    PaintRail(rail)
    return rail
end

local function UpdateActivities(state)
    local category = Safety.Read(Kit.Path(state.pane, "CategoryDropdown"), "GetValue")
    if category ~= DUNGEONS or not state.activities then
        ClearMatches(state.rail)
        if state.rail then state.rail.frame:Hide() end
        state.activityCategory = nil
        return
    end
    if not state.rail then state.rail = CreateRail(state) end
    local rail = state.rail
    if rail.results and rail.results.panel:IsShown() then
        if rail.provider ~= CurrentResults(state) or not BrowsingDungeons(state) then ClearMatches(rail) end
    end
    if state.activityCategory ~= category or state.refreshActivities then
        ClearMatches(rail)
        state.activityCategory, state.refreshActivities = category, false
        local activityIDs = state.activities(category)
        wipe(rail.activities)
        if Safety.Public(activityIDs) and type(activityIDs) == "table" then
            for _, id in ipairs(activityIDs) do
                local info = Safety.Public(id) and type(id) == "number" and C_LFGList.GetActivityInfoTable(id)
                if Safety.Public(info) and type(info) == "table" then
                    local title = state.suite.PublicText(Safety.Field(info, "fullName"))
                    local short = state.suite.PublicText(Safety.Field(info, "shortName"))
                    if title then table.insert(rail.activities, { id = id, name = title, shortName = short or title }) end
                end
            end
        end
        local last = math.max(1, math.floor((#rail.activities - 1) / PAGE_SIZE) * PAGE_SIZE + 1)
        rail.first = math.min(rail.first, last)
    end
    RefreshRail(state)
end

local function RefreshWidgets(state, thread)
    local widgets = thread.widgets
    local expanded = state.expanded == thread
    local marker = expanded and "-   " or "+   "
    widgets.header:SetText(marker .. state.suite.Text("Whisper") .. " - " .. thread.name)
    widgets.body:SetShown(expanded)
    if not expanded then widgets.input:ClearFocus() end
end

local function CreateThreadWidgets(state)
    local widgets = {}
    local panel = Safety.CreateChildFrame("Frame", state.pane)
    panel:Hide()
    panel:EnableMouse(true)
    local header, headerText = CreateButton(panel, "", function() state.toggle(widgets.thread) end)
    headerText:SetJustifyH("LEFT")
    header:SetPoint("TOPLEFT", 2, -1)
    header:SetPoint("TOPRIGHT", -25, -1)
    header:SetHeight(22)
    local close = CreateButton(panel, "X", function() state.close(widgets.thread) end)
    close:SetPoint("TOPRIGHT", -2, -1)
    close:SetSize(22, 22)
    local body = Safety.CreateChildFrame("Frame", panel)
    body:SetPoint("TOPLEFT", 0, -HEADER_HEIGHT)
    body:SetPoint("BOTTOMRIGHT")
    local history = Safety.CreateChildFrame("ScrollingMessageFrame", body)
    history:SetPoint("TOPLEFT", 8, -4)
    history:SetPoint("BOTTOMRIGHT", -8, 34)
    history:SetFontObject(GameFontHighlightSmall)
    history:SetJustifyH("LEFT")
    history:SetFading(false)
    history:SetMaxLines(20)
    history:EnableMouseWheel(true)
    history:SetScript("OnMouseWheel", function(frame, delta)
        if not state.suite.Finite(delta) or delta == 0 then return end
        if delta > 0 and not frame:AtTop() then return frame:ScrollUp() end
        if delta < 0 and not frame:AtBottom() then return frame:ScrollDown() end
        state.box:OnMouseWheel(delta)
    end)
    local submit = function() SendWhisper(state, widgets.thread) end
    local send = CreateButton(body, SEND_LABEL or SEND_MESSAGE, submit)
    send:SetPoint("BOTTOMRIGHT", -6, 5)
    send:SetSize(94, 24)
    local input = Safety.CreateChildFrame("EditBox", body)
    input:SetPoint("BOTTOMLEFT", 6, 5)
    input:SetPoint("TOPRIGHT", send, "TOPLEFT", -5, 0)
    input:EnableMouse(true)
    input:SetAutoFocus(false)
    input:SetFontObject(GameFontHighlightSmall)
    input:SetJustifyH("LEFT")
    input:SetTextInsets(6, 6, 0, 0)
    input:SetMaxBytes(255)
    input:SetScript("OnEnterPressed", Safety.Isolated(submit))
    input:SetScript("OnEscapePressed", input.ClearFocus)
    widgets.panel, widgets.header, widgets.close, widgets.body = panel, header, close, body
    widgets.input, widgets.send, widgets.history = input, send, history
    return widgets
end

local function PaintWidgets(widgets)
    Kit.Ensure(Browse, widgets.panel, PANEL)
    NS.ControlSkin.ApplyButton(widgets.header, Browse.owner, BUTTON)
    NS.ControlSkin.ApplyButton(widgets.close, Browse.owner, BUTTON)
    NS.ControlSkin.ApplyButton(widgets.send, Browse.owner, PRIMARY)
    NS.ControlSkin.ApplySearchBox(widgets.input, Browse.owner, INPUT)
end

local function ParkThread(state, thread)
    local widgets = thread.widgets
    widgets.panel:Hide()
    widgets.input:ClearFocus()
    widgets.panel:ClearAllPoints()
    widgets.panel:SetParent(state.pane)
end

local function PlaceThread(state, row, node)
    local thread = state.markers[NodeData(node)]
    if not thread or not state.active then return end
    local widgets = thread.widgets
    widgets.panel:SetParent(row)
    widgets.panel:ClearAllPoints()
    widgets.panel:SetAllPoints(row)
    local level = Safety.Read(row, "GetFrameLevel")
    if type(level) == "number" then widgets.panel:SetFrameLevel(level + 1) end
    RefreshWidgets(state, thread)
    widgets.panel:Show()
end

local function ReleaseThread(state, row, node)
    local thread = state.markers[NodeData(node)]
    if thread and thread.widgets.panel:GetParent() == row then ParkThread(state, thread) end
end

local function ListenForWhispers(state, listen)
    if listen then
        -- ScrollBox signals after layout and initialization, including a scroll within the same rows.
        state.box:RegisterCallback(ScrollBoxListMixin.Event.OnUpdate, Safety.Isolated(CheckResults), state)
        state.listener:RegisterEvent("LFG_LIST_UPDATE_SEARCH_RESULTS")
        state.listener:RegisterEvent("PLAYER_REGEN_ENABLED")
        state.listener:RegisterEvent("CHAT_MSG_WHISPER")
        state.listener:RegisterEvent("CHAT_MSG_WHISPER_INFORM")
        if not state.maskWhisper and ChatFrameUtil.GetMaskedMessageDisplayText then
            state.maskWhisper = ChatFrameUtil.GetMaskedMessageDisplayText
            if ChatFrameUtil.IsMaskingEnabled then
                state.maskEnabled = ChatFrameUtil.IsMaskingEnabled
                state.masked = state.maskEnabled("whisperMessageMasking")
                state.listener:RegisterEvent("CVAR_UPDATE")
            end
        end
    else
        state.box:UnregisterCallback(ScrollBoxListMixin.Event.OnUpdate, state)
        state.maskWhisper, state.maskEnabled, state.masked = nil, nil, nil
        state.listener:UnregisterAllEvents()
    end
end

local function RemoveSpacer(thread)
    local node, parent = thread.node, thread.parent
    if not node then return end
    thread.node, thread.parent = nil, nil
    parent:Remove(node, TreeDataProviderConstants.SkipInvalidation)
end

local function RestoreExtent(state)
    local view = state.view
    if view and view:GetElementExtentCalculator() == state.extent then
        view:SetElementExtentCalculator(state.nativeExtent)
    end
    state.view, state.nativeExtent, state.extent = nil, nil, nil
end

local function UseInlineExtents(state, view)
    if state.view == view and view:GetElementExtentCalculator() == state.extent then return end
    RestoreExtent(state)
    local native = view:GetElementExtentCalculator()
    state.extent = function(index, node)
        local thread = state.markers[NodeData(node)]
        if thread then return state.expanded == thread and OPEN_HEIGHT or HEADER_HEIGHT end
        if native then return native(index, node) end
        return view:GetTemplateExtentFromElementData(node)
    end
    state.view, state.nativeExtent = view, native
    view:SetElementExtentCalculator(state.extent)
end

local function AddSpacer(thread, parent)
    if not parent then return end
    thread.parent = parent
    thread.node = parent:Insert(thread.marker)
end

local function ChangeExpanded(state, thread, expand)
    local previous = state.expanded
    local other = previous ~= thread and previous or nil
    local parent, otherParent = thread.parent, other and other.parent
    state.expanded = expand and thread or nil
    RemoveSpacer(thread)
    if other then RemoveSpacer(other) end
    -- Acquiring a fresh spacer applies its new height while preserving native rows.
    if otherParent then AddSpacer(other, otherParent) end
    AddSpacer(thread, parent)
    if expand and thread.node then
        state.box:ScrollToElementData(thread.node, ScrollBoxConstants.AlignNearest, 0, ScrollBoxConstants.NoScrollInterpolation)
    end
end

local function RemoveConversation(state, thread)
    local provider = state.provider
    if state.expanded == thread then state.expanded = nil end
    RemoveSpacer(thread)
    ParkThread(state, thread)
    state.contacts[thread.key], state.markers[thread.marker] = nil, nil
    local widgets = thread.widgets
    widgets.thread = nil
    widgets.input:SetText("")
    widgets.history:Clear()
    table.insert(state.recycled, widgets)
    local last = not next(state.contacts)
    if last then RestoreExtent(state) end
    if provider then provider:Invalidate() end
    if last then ListenForWhispers(state, false) end
end

local function UpdateProvider(state)
    local view = Safety.Read(state.box, "GetView")
    local provider = Safety.Read(view, "GetDataProvider")
    if provider and provider == state.provider then return provider, view end
    if state.provider then
        for _, thread in pairs(state.contacts) do RemoveSpacer(thread) end
        state.provider, state.selection = nil, nil
    end
    -- The native list removes its provider both while searching and on zero results.
    local searching = Safety.Field(state.pane, "searching")
    if not Safety.Public(searching) or searching ~= false then return end
    if not provider then
        local failed, count = Safety.Field(state.pane, "searchFailed"), Safety.Field(state.pane, "totalResults")
        if not Safety.Public(failed) or failed or not Safety.Public(count) or count ~= 0 then return end
    end
    if next(state.contacts) then
        if provider then
            local wanted = state.wanted
            for _, thread in pairs(state.contacts) do wanted[thread.id] = thread end
            for _, node in provider:EnumerateEntireRange() do
                local thread = wanted[ResultID(node)]
                if thread then thread.parent = node end
            end
            wipe(wanted)
            UseInlineExtents(state, view)
        end
        -- Insert only after enumeration. No stale spacer belongs to the new provider.
        for _, thread in pairs(state.contacts) do
            if thread.parent and Recipient(state, thread.id) == thread.name then
                AddSpacer(thread, thread.parent)
            else
                RemoveConversation(state, thread)
            end
        end
    end
    state.provider = provider
    return provider, view
end

local function ShowConversation(state, view, node, id, name)
    local key = WhisperKey(state.suite, name)
    local thread = state.contacts[key]
    if thread and thread.id ~= id then
        RemoveConversation(state, thread)
        thread = nil
    end
    if not thread then
        local widgets = table.remove(state.recycled) or CreateThreadWidgets(state)
        local marker = { dividerType = state.dividerType }
        thread = { id = id, key = key, name = name, marker = marker, parent = node, widgets = widgets }
        widgets.thread = thread
        if not next(state.contacts) then ListenForWhispers(state, true) end
        state.contacts[key], state.markers[marker] = thread, thread
        PaintWidgets(widgets)
    elseif not thread.node then
        thread.parent = node
    end
    UseInlineExtents(state, view)
    if state.expanded ~= thread or not thread.node then ChangeExpanded(state, thread, true) end
end

local function RefreshSelection(state)
    state.pending = false
    if not state.active or not state.pane:IsVisible() then return end
    if NS.IsCombatLocked() then
        NS.CombatGate.RunOrDefer(Browse.owner .. ":inline", state.refresh)
        return
    end
    FitViewport(state)
    FitFooter(state)
    if state.suite.ChatLocked() then return end
    UpdateActivities(state)
    local provider, view = UpdateProvider(state)
    if not provider then return end
    local selection = Safety.Read(Kit.Path(state.pane, "selectionBehavior"), "GetSelectedElementData")
    local node = Safety.Public(selection) and Safety.Field(selection, 1)
    if not Safety.Public(node) then return end
    local id = ResultID(node)
    if node == state.selection then return end
    state.selection = node
    local name = Recipient(state, id)
    if name then ShowConversation(state, view, node, id, name) end
end

local function ClearConversations(state)
    ClearMatches(state.rail)
    if NS.IsCombatLocked() then
        ListenForWhispers(state, false)
        for _, thread in pairs(state.contacts) do ParkThread(state, thread) end
        NS.CombatGate.RunOrDefer(Browse.owner .. ":inlineClear", state.clear)
        return
    end
    -- Release every thread before invalidating the shared list once.
    local provider = state.provider
    state.selection, state.provider = nil, nil
    for _, thread in pairs(state.contacts) do RemoveConversation(state, thread) end
    if provider then provider:Invalidate() end
    FitViewport(state)
    FitFooter(state)
end

local function NativeFunction(name)
    local method = Safety.Field(_G, name)
    if Safety.Public(method) and type(method) == "function" then return method end
end

local function CreateState(pane, box, dividerType)
    local state = { pane = pane, box = box, suite = NS.SuiteCore(), contacts = {}, markers = {}, recycled = {}, footer = {} }
    state.dividerType, state.wanted = dividerType, {}
    state.activities = NativeFunction("LFGUtil_GetFilteredActivities")
    for _, key in ipairs({ "SendMessageButton", "GroupInviteButton" }) do
        local button = Kit.Path(pane, key)
        if button then state.footer[button] = {} end
    end
    state.refresh = Safety.Isolated(function() RefreshSelection(state) end)
    state.clear = function() ClearConversations(state) end
    local function QueueRefresh()
        if not state.active or state.pending then return end
        state.pending = true
        C_Timer.After(0, state.refresh)
    end
    state.queue = Safety.Isolated(QueueRefresh)
    state.place = Safety.Isolated(PlaceThread)
    state.release = Safety.Isolated(ReleaseThread)
    state.toggle = function(thread)
        if state.active and thread and thread.node and not NS.IsCombatLocked() then
            ChangeExpanded(state, thread, state.expanded ~= thread)
        end
    end
    state.close = function(thread)
        if state.active and thread and not NS.IsCombatLocked() then RemoveConversation(state, thread) end
    end
    state.listener = Safety.CreateChildFrame("Frame", pane)
    state.listener:SetScript("OnEvent", Safety.Isolated(function(_, ...) OnWhisper(state, ...) end))
    Safety.HookScript(box, "OnSizeChanged", state.queue)
    -- Blizzard may offer other activities now. The level filter's change only
    -- resets the dropdowns.
    local reread = Safety.Isolated(function()
        state.refreshActivities = true
        state.queue()
    end)
    Safety.HookScript(pane, "OnShow", reread)
    Safety.HookScript(pane, "OnHide", Safety.Isolated(function()
        if state.active then state.clear() end
    end))
    Kit.HookFunction(pane, "UpdateButtonState", state.queue)
    Kit.HookFunction(pane, "RefreshDropdowns", reread)
    Kit.HookFunction(pane, "ResetDropdowns", reread)
    return state
end

function Browse.IsInlineElement(row)
    local state = Browse.state
    local node = state and Safety.Read(row, "GetElementData")
    return node ~= nil and state.markers[NodeData(node)] ~= nil
end

function Browse.Apply(pane, owner)
    local box = Kit.Path(pane, "ScrollBox")
    local view = Safety.Read(box, "GetView")
    if not Safety.HasMethod(view, "SetElementExtentCalculator") or not Safety.HasMethod(box, "GetNumPoints") then return end
    Browse.owner = owner
    local state = Browse.state
    if not state then
        local dividerType = Kit.Path(_G, "LFGVanillaBrowseDividerType", "CategorySolo")
        if not Safety.Public(dividerType) or type(dividerType) ~= "number" then return end
        state = CreateState(pane, box, dividerType)
        Browse.state = state
    end
    if not state.active then
        state.active = true
        if state.rail then PaintRail(state.rail) end
        local events = ScrollBoxListMixin.Event
        box:RegisterCallback(events.OnInitializedFrame, state.place, state)
        box:RegisterCallback(events.OnReleasedFrame, state.release, state)
        box:RegisterCallback(events.OnDataProviderReassigned, state.queue, state)
    end
    state.queue()
end

function Browse.Disable()
    local state = Browse.state
    if not state or not state.active then return end
    state.active = false
    state.activityCategory = nil
    if state.rail then state.rail.frame:Hide() end
    local events, box = ScrollBoxListMixin.Event, state.box
    box:UnregisterCallback(events.OnInitializedFrame, state)
    box:UnregisterCallback(events.OnReleasedFrame, state)
    box:UnregisterCallback(events.OnDataProviderReassigned, state)
    NS.CombatGate.Cancel(Browse.owner .. ":inline")
    ClearConversations(state)
    for frame in pairs(Browse.surfaces) do NS.Surface.SetVisible(frame, false) end
end

return Browse
