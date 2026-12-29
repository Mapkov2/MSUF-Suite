-- Manual rolls and the names of group members on both clients. Retail names are "Name" or "Name-Realm". On WoW Forever
-- every character is "First Surname", unique without a realm: UnitNameUnmodified gives the surname second
-- (Blizzard_FrameXMLUtil/Camelot/NameUtil.lua). What UnitFullName gives there and how the server writes the name in a
-- /roll line is not part of the client's source, so every form of both has to count.
local root = assert(arg[1], "suite root required")
local file = dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_QualityOfLife", "ManualRolls") .. ".lua"
local function Noop() end
local secret = {}

-- units[token] = { UnitFullName's returns, UnitNameUnmodified's returns or nil for the same }.
local function Client(flavor)
    local units, raid, rolls, slash, said, events, window, question = {}, false, nil, nil, {}, {}, nil, nil
    local function Count()
        local count = 0
        for unit in pairs(units) do if not raid or unit ~= "player" then count = count + 1 end end
        return count
    end
    local env = setmetatable({
        issecretvalue = function(value) return value == secret end,
        InCombatLockdown = function() return false end, UnitAffectingCombat = function() return false end,
        C_ChatInfo = { InChatMessagingLockdown = function() return false end },
        strtrim = function(text) return (text:match("^%s*(.-)%s*$")) end,
        RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)",
        Constants = { CharacterNameSeparatorConsts = {
            CHARACTERNAME_SURNAME_SEPARATOR = " ", CHARACTERNAME_REALMNAME_SEPARATOR = "-" } },
        GetNormalizedRealmName = function() return "Home" end,
        GetNumGroupMembers = Count, IsInRaid = function() return raid end,
        UnitFullName = function(unit) if units[unit] then return unpack(units[unit][1], 1, 2) end end,
        UnitNameUnmodified = function(unit) if units[unit] then return unpack(units[unit][2] or units[unit][1], 1, 2) end end,
    }, { __index = _G })
    env._G = setmetatable({ MSUF_NS = { Client = { Flavor = flavor, IsForever = flavor == "Forever" } } }, { __index = _G })
    local NS = {}
    setfenv(assert(loadfile(root .. "/MSUF_Suite/Core/Platform.lua")), env)("MSUF_Suite", NS)
    -- The module controller has the readers Runtime.lua hands it, not the rest of the core.
    local S = { Public = NS.Public, Finite = NS.Finite, PublicText = NS.PublicText, Text = NS.Text,
        Print = function(text) said[#said + 1] = text end, HideQuestion = Noop, UnregisterSlash = Noop,
        RegisterSlash = function(_, handler) slash = handler end, AskText = function(_, data) question = data end,
        ToolListWindow = { Open = function(_, spec) window = spec end, Refresh = Noop, Close = Noop },
        Install = function(_, module)
            rolls, module.active = module, true
            module.context = { After = Noop, Cancel = Noop, Event = function(_, event, handler) events[event] = handler end,
                RemoveEvent = function(_, event) events[event] = nil end }
        end }
    setfenv(assert(loadfile(file)), env)("MSUF_Suite_QualityOfLife", { Suite = S, NS = NS })
    rolls:Enable()
    -- One round: what the window lists and what chat says at its end.
    return function(group, lines, isRaid)
        units, raid = group, isRaid == true
        slash("Thunderfury")
        for _, line in ipairs(lines) do events.CHAT_MSG_SYSTEM(rolls, "CHAT_MSG_SYSTEM", line) end
        local listed = {}
        for _, row in ipairs(window.rows(rolls)) do
            assert(row.search == row.name and row.label == row.name .. " rolled " .. row.value, "a row does not show its player")
            listed[#listed + 1] = row.name .. " " .. row.value
        end
        window.actions[2].run(rolls)
        return table.concat(listed, ", "), said[#said]
    end, function(letters)
        -- "Start roll": the client's input box takes maxLetters or 24 letters (GameDialogDefs.lua GENERIC_INPUT_BOX).
        slash("")
        window.actions[1].run(rolls)
        local text = table.concat(letters, "", 1, math.min(#letters, question.maxLetters or 24))
        question.callback(text)
        window.actions[2].run(rolls)
        return text, said[#said - 1]
    end
end

local failed = 0
local function Expect(what, listed, expected, result, winner)
    local ends = winner and "Highest roll for Thunderfury: " .. winner or "No readable rolls in this round."
    if listed == expected and result == ends then return end
    failed = failed + 1
    print(("FAIL %s: listed %q, chat says %q"):format(what, listed, result))
end
local function Line(name, value) return ("%s rolls %d (1-100)"):format(name, value) end

local Retail, AskRetail = Client("Mainline")
do
    local group = { player = { { "Me", "Home" } }, party1 = { { "Ally", "Home" } }, party2 = { { "Other", "Far" } },
        party3 = { { "Ally", "Far" } } }
    local listed, result = Retail(group, { Line("Me", 12), Line("Ally", 99), Line("Ally-Home", 87), Line("Other-Far", 40),
        Line("|Hplayer:Ally-Far:7|h[Ally]|h", 87), Line("Stranger", 100), Line("Me Home", 100) })
    Expect("Retail", listed, "Ally 87, Ally-Far 87, Other-Far 40, Me 12", result, "Ally, Ally-Far (87)")
end

local Forever, AskForever = Client("Forever")
local MEMBERS = { player = { "Me", "Myself" }, party1 = { "Ally", "Surname" }, party2 = { "Other", "Person" } }
-- What UnitFullName may return for "First Surname".
local UNITS = {
    ["first name and surname"] = function(first, surname) return { first, surname } end,
    ["both names"] = function(first, surname) return { first .. " " .. surname } end,
    ["both names and a realm"] = function(first, surname) return { first .. " " .. surname, "Home" } end,
    ["first name and a realm"] = function(first) return { first, "Home" } end,
}
-- How a roll line may name the same player.
local LINES = {
    ["the full name"] = "%s %s", ["the full name and a realm"] = "%s %s-Home", ["the first name"] = "%s",
    ["both names in brackets"] = "[%s %s]", ["a player link"] = "|Hplayer:%s %s|h[Name]|h",
    ["both names joined for a link"] = "%s-%s",
}
for unitForm, Names in pairs(UNITS) do
    -- UnitNameUnmodified gives the surname apart, as the client reads it, or both names at once.
    for _, Unmodified in ipairs({ UNITS["first name and surname"], UNITS["both names"], UNITS["both names and a realm"] }) do
        local group = {}
        for unit, name in pairs(MEMBERS) do group[unit] = { Names(name[1], name[2]), Unmodified(name[1], name[2]) } end
        for lineForm, format in pairs(LINES) do
            local listed, result = Forever(group, { Line(format:format("Me", "Myself"), 12), Line(format:format("Ally", "Surname"), 87),
                Line(format:format("Other", "Person"), 40), Line(format:format("Ally", "Surname"), 100) })
            Expect("Forever, UnitFullName gives " .. unitForm .. ", the line " .. lineForm, listed,
                "Ally Surname 87, Other Person 40, Me Myself 12", result, "Ally Surname (87)")
        end
    end
end

-- A first name counts only while one member has it, a full name always. A roll counts once, however it is written.
do
    local group = { raid1 = { { "Me", "Myself" } }, raid2 = { { "Ally", "Surname" } }, raid3 = { { "Ally", "Stone" } },
        raid4 = { { secret, secret } }, raid5 = { { "Solo" } }, player = { { "Me", "Myself" } } }
    local listed, result = Forever(group, { Line("Ally", 100), Line("ally stone", 60), Line("Ally Surname", 60),
        Line("Me", 5), Line("Me Myself", 90), Line("Solo", 7) }, true)
    Expect("Forever, one first name twice", listed, "Ally Stone 60, Ally Surname 60, Solo 7, Me Myself 5",
        result, "Ally Stone, Ally Surname (60)")
end
-- Names from outside the group and unreadable ones stay out.
do
    local group = { player = { { "Me", "Myself" } }, party1 = { { "Ally", "Surname" } } }
    local listed, result = Forever(group, { Line("Ally Stranger", 100), Line("Ally Surname Third", 100), Line("Stranger", 100),
        Line("Ally Surname|n", 100), Line("Ally Surname-|n", 100), Line("Ally\nSurname", 100), Line("Ally\tSurname", 100), secret })
    Expect("Forever, names that are nobody's", listed, "", result)
end

-- The question for the item takes the whole name, and never more than a round accepts.
for flavor, Ask in pairs({ Mainline = AskRetail, Forever = AskForever }) do
    local name, letters = "Thunderfury, Blessed Blade of the Windseeker", {}
    for letter in name:gmatch(".") do letters[#letters + 1] = letter end
    local text, started = Ask(letters)
    assert(text == name, flavor .. ": the question cut the item name to " .. text)
    assert(started and started:find(name, 1, true), flavor .. ": the round does not name the item")
    for index = 1, 400 do letters[index] = "\230\156\168" end
    text, started = Ask(letters)
    assert(started and started:find(text, 1, true), flavor .. ": the question took a name the round refuses")
end

assert(failed == 0, failed .. " rounds counted or named players wrong")
print("ok manual rolls count and name group members on both clients")
