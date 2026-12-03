-- The menu fonts (MSUF's Expressway, Blizzard's Friz Quadrata and their
-- Win-1252 cousins) have no arrows, triangles, circles, check marks or
-- emoji: such a glyph in a string the options pages show renders as a box.
-- Every string literal in the files MSUF_Suite_Options loads (its TOC) is
-- read with its escapes decoded; one of these glyphs fails the contract.
-- Marks are textures (P.FoldArrow, P.ArrowIcon, P.ResetIcon). Safe and
-- used: "·" (U+00B7), "›" (U+203A), "×", "–", "—", "…" and accented letters.
local root = assert(arg[1], "usage: suite_options_glyphs_contract.lua <suite root>"):gsub("\\", "/")
local Support = dofile(root .. "/tools/tests/suite_test_support.lua")

-- UTF-8 lead bytes of the ranges the fonts lack.
local BOXES = {
    { "\226[\134\135]", "arrows U+2180-21FF" },
    { "\226[\140-\143]", "technical symbols U+2300-23FF" },
    { "\226[\148-\159]", "box drawing, blocks, shapes, symbols, dingbats U+2500-27FF" },
    { "\226[\164-\175]", "arrows and shapes U+2900-2BFF" },
    { "\239\184[\128-\143]", "variation selectors U+FE00-FE0F" },
    { "\240\159", "emoji U+1F000-1FFFF" },
}

local function Files()
    local list = {}
    for _, addon in ipairs({ "MSUF_Suite_Options", "MSUF_Suite_EditorContent" }) do
        for _, name in ipairs(Support.TocFiles(root, addon)) do
            if name:match("%.lua$") then list[#list + 1] = addon .. "/" .. name end
        end
    end
    return list
end

-- The string literals of one line: quoted strings outside comments, escapes
-- decoded (decimal escapes are how the sources write these glyphs).
local function Literals(line, found)
    local index = 1
    while index <= #line do
        local char = line:sub(index, index)
        if char == "-" and line:sub(index, index + 1) == "--" then return end
        if char == '"' or char == "'" then
            local buffer, stop = {}, index + 1
            while stop <= #line and line:sub(stop, stop) ~= char do
                local piece = line:sub(stop, stop)
                if piece == "\\" then
                    local digits = line:match("^%d%d?%d?", stop + 1)
                    if digits then
                        piece, stop = string.char(tonumber(digits) % 256), stop + #digits
                    else
                        piece, stop = line:sub(stop + 1, stop + 1), stop + 1
                    end
                end
                buffer[#buffer + 1] = piece
                stop = stop + 1
            end
            found[#found + 1] = table.concat(buffer)
            index = stop
        end
        index = index + 1
    end
end

local failures, scanned = {}, 0
for _, path in ipairs(Files()) do
    local file = assert(io.open(root .. "/" .. path, "rb"))
    local number = 0
    for line in (file:read("*a") .. "\n"):gmatch("([^\n]*)\n") do
        number = number + 1
        local found = {}
        Literals(line, found)
        for _, text in ipairs(found) do
            scanned = scanned + 1
            for _, box in ipairs(BOXES) do
                if text:find(box[1]) then
                    failures[#failures + 1] = ("%s:%d %s in %q"):format(path, number, box[2], text)
                end
            end
        end
    end
    file:close()
end
assert(scanned > 10000, "the scan read too few strings: " .. scanned)
-- The scanner sees an escaped glyph and ignores one in a comment.
do
    local found = {}
    Literals([[local a = "x \226\150\184" -- "\226\134\186"]], found)
    assert(#found == 1 and found[1]:find(BOXES[3][1]), "the scanner missed an escaped triangle")
end
if #failures > 0 then
    error("glyphs the menu fonts lack (use a texture):\n  " .. table.concat(failures, "\n  "))
end
print(("ok Options glyphs (%d strings)"):format(scanned))
