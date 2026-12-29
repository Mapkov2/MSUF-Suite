local _, P = ...
local NS, S = P.NS, P.Suite
local M = {}
local COMMAND = "MSUFSUITEMANUALROLLS"
local IN_COMBAT = { inCombat = true }
local FOREVER = NS.Client.isForever
local MAX_ITEM_BYTES = 350

-- The localized system format can reorder the player, roll and range.
local function RollPattern(format)
    if not S.PublicText(format) then return end
    local parts, order, cursor = { "^" }, {}, 1
    for first, index, kind, last in format:gmatch("()%%(%d*%$?)([sd])()") do
        parts[#parts + 1] = format:sub(cursor, first - 1):gsub("(%p)", "%%%1")
        parts[#parts + 1] = kind == "s" and "(.+)" or "(%d+)"
        order[#order + 1] = tonumber(index:match("%d+")) or #order + 1
        cursor = last
    end
    if #order ~= 4 then return end
    parts[#parts + 1] = format:sub(cursor):gsub("(%p)", "%%%1")
    return table.concat(parts) .. "$", order
end

local function PlayerKey(name)
    name = S.PublicText(name)
    if not name then return end
    name = (name:match("|Hplayer:([^:|]+)") or name):gsub("^%[", ""):gsub("%]$", "")
    if name == "" or name:find(FOREVER and "[%c|]" or "[%s|]") then return end
    -- WoW Forever: "First Surname" is unique without the realm that can follow it, and links can join both names with a hyphen.
    if FOREVER then name = (name:match("^[^-]+ [^-]+") or name):gsub(" ", "-") end
    return name:lower()
end

-- WoW Forever returns the surname where Retail returns the realm, or both names at once.
local function ForeverName(unit)
    local name, surname = UnitNameUnmodified(unit)
    name, surname = S.PublicText(name), S.PublicText(surname)
    local separator = Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
    if name and surname and not name:find(separator, 1, true) then name = name .. separator .. surname end
    return name
end

local function Roster()
    local roster, aliases = {}, {}
    local home = S.PublicText(GetNormalizedRealmName())
    local function Add(unit)
        local name, realm = UnitFullName(unit)
        if FOREVER then name, realm = ForeverName(unit) or name end
        local short = PlayerKey(name)
        if not short then return end
        realm = S.PublicText(realm) or home
        local key = realm and PlayerKey(name .. "-" .. realm) or short
        if not key then return end
        roster[key] = realm and realm ~= home and name .. "-" .. realm or name
        if FOREVER then short = short:match("^[^-]+") end
        if aliases[short] == nil then
            aliases[short] = key
        elseif aliases[short] ~= key then
            aliases[short] = false
        end
    end
    Add("player")
    local count, raid = GetNumGroupMembers(), IsInRaid()
    if S.Finite(count) and S.Public(raid) and type(raid) == "boolean" then
        for i = 1, math.min(40, raid and count or count - 1) do Add((raid and "raid" or "party") .. i) end
    end
    return roster, aliases
end

local function Rows(self)
    local rows = {}
    for _, roll in pairs(self.results or {}) do rows[#rows + 1] = roll end
    table.sort(rows, function(a, b)
        if a.value == b.value then return a.name < b.name end
        return a.value > b.value
    end)
    local highest = rows[1] and rows[1].value
    for _, row in ipairs(rows) do row.checked = row.value == highest and true or nil end
    return rows
end

local function Receive(self, _, message)
    message = S.PublicText(message)
    if not self.running or not message or #message > 512 or NS.ChatLocked() then return end
    local a, b, c, d = message:match(self.pattern)
    if not d then return end
    local order = self.order
    local result = { [order[1]] = a, [order[2]] = b, [order[3]] = c, [order[4]] = d }
    local value, low, high = tonumber(result[2]), tonumber(result[3]), tonumber(result[4])
    if low ~= 1 or high ~= 100 or not value or value < low or value > high then return end
    local key = PlayerKey(result[1])
    if not key then return end
    if not key:find("-", 1, true) then key = self.aliases[key] end
    local name = key and self.roster[key]
    if not name or self.results[key] then return end
    self.results[key] = { name = name, key = key, value = value,
        label = S.Text("%s rolled %d", true):format(name, value), detail = self.item, search = name }
    S.ToolListWindow.Refresh(self)
end

local function Finish(self)
    if not self.running then return end
    self.running = nil
    self.context:RemoveEvent("CHAT_MSG_SYSTEM")
    self.context:Cancel(Finish)
    S.ToolListWindow.Refresh(self)
    local results = Rows(self)
    if not results[1] then return S.Print(S.Text("No readable rolls in this round.")) end
    local winners = {}
    for _, roll in ipairs(results) do
        if roll.value ~= results[1].value then break end
        winners[#winners + 1] = roll.name
    end
    S.Print(S.Text("Highest roll for %s: %s (%d)", true):format(self.item, table.concat(winners, ", "), results[1].value))
end

local function Begin(self, text)
    local item = S.PublicText(text)
    if not self.active or NS.InCombat() or self.running or not item then return end
    item = strtrim(item)
    if item == "" or #item > MAX_ITEM_BYTES then return end
    if NS.ChatLocked() then
        S.Print(S.Text("A roll round cannot start while system chat is restricted here."))
        return
    end
    self.item, self.running, self.results = item, true, {}
    self.roster, self.aliases = Roster()
    self.context:Event("CHAT_MSG_SYSTEM", Receive, IN_COMBAT)
    self.context:After(30, Finish)
    S.Print(S.Text("Roll now for %s. The round closes in 30 seconds.", true):format(item))
    self:Open()
end

local function Ask(self)
    S.AskText("suite-manual-rolls", {
        text = S.Text("Which item are you rolling for?"),
        maxLetters = math.floor(MAX_ITEM_BYTES / 3), -- Chinese and Korean letters take three bytes.
        callback = function(value) Begin(self, value) end,
    })
end

function M:Open()
    if not self.active or not self.pattern or NS.InCombat() then return end
    S.ToolListWindow.Open(self, {
        title = "Manual rolls", help = "Accepts one standard /roll per group member for 30 seconds.",
        empty = "No readable rolls yet. Some game areas restrict system chat.",
        rows = Rows, actions = {
            { label = "Start roll", enabled = function(self) return not self.running end, run = Ask },
            { label = "End roll", enabled = function(self) return self.running == true end, run = Finish },
        },
    })
end

-- One handler: unregistering releases only the aliases it still owns.
local function Command(text)
    local item = S.PublicText(text)
    if item and strtrim(item) ~= "" then Begin(M, item) else M:Open() end
end

function M:Enable()
    self.pattern, self.order = RollPattern(RANDOM_ROLL_RESULT)
    if not self.pattern then return end
    S.RegisterSlash(COMMAND, Command, "/msufrolls")
end

function M:Disable()
    S.HideQuestion("suite-manual-rolls")
    S.UnregisterSlash(COMMAND, Command)
    S.ToolListWindow.Close(self)
    self.running, self.results, self.roster, self.aliases = nil, nil, nil, nil
end

S.Install("manualRolls", M)
