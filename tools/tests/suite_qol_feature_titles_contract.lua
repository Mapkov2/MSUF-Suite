-- Quality of Life titles name their client in brackets for the code alone
-- ("Auto-uprank (Forever)"). V.FeatureTitle, which every row, section, reset
-- and search result shows, drops that part in every language, also where the
-- translation writes full-width brackets without a space (zhCN, zhTW).
local root = assert(arg[1], "repository root required")
local checks = 0
local function Check(value, message)
    assert(value, message)
    checks = checks + 1
end
local function Read(path)
    local file = assert(io.open(path, "rb"))
    local text = file:read("*a")
    file:close()
    return text
end

local titles = {}
for _, name in ipairs({ "QualityOfLifeCatalog", "QualityOfLifeComfort" }) do
    local source = Read(root .. "/MSUF_Suite_Options/Pages/QualityOfLife/" .. name .. ".lua")
    for title in source:gmatch('title = [^\n]-"([^"]- %(%u%l+[^"]*%))"') do
        if title:match(" %(Retail.-%)$") or title:match(" %(Forever%)$") then titles[#titles + 1] = title end
    end
end
Check(#titles > 40, "the catalogs' client titles were not found")

local function Titles(locale)
    local L = {}
    MSUF_NS = { LOCALE = locale, RegisterLocale = function() return L end }
    if locale ~= "enUS" then assert(loadfile(root .. "/MSUF_Suite/Locales/" .. locale .. ".lua"))("MSUF_Suite_Locales", {}) end
    local function Tr(text) return L[text] or text end
    local P = { QoLView = {}, EditorTargets = {}, Tr = Tr, Suite = { LootRollElements = {} },
        catalog = { lootWindow = { layers = {} } } }
    assert(loadfile(root .. "/MSUF_Suite_Options/Pages/QualityOfLife/QualityOfLifeAccordions.lua"))("MSUF_Suite_Options", P)
    return P.QoLView.FeatureTitle, Tr
end

local OPEN, CLOSE = "\239\188\136", "\239\188\137" -- full-width brackets
for _, locale in ipairs({ "enUS", "deDE", "esES", "esMX", "frFR", "itIT", "koKR", "ptBR", "ruRU", "zhCN", "zhTW" }) do
    local FeatureTitle, Tr = Titles(locale)
    for _, title in ipairs(titles) do
        local shown, full = FeatureTitle({ title = title }), Tr(title)
        local dropped = full:sub(#shown + 1)
        Check(shown ~= "" and full:sub(1, #shown) == shown and not shown:match("%s$")
            and (dropped:match("^ ?%([^()]+%)$") or dropped:sub(1, 3) == OPEN and dropped:sub(-3) == CLOSE
                and not dropped:find(OPEN, 4, true)), locale .. ": '" .. shown .. "' still names the client")
    end
    -- Only the client part goes; a title without one stays whole, brackets included.
    Check(FeatureTitle({ title = "Bags (reagents)" }) == "Bags (reagents)", locale .. ": a title without a client was cut")
end
print("Suite Quality of Life feature titles: " .. checks .. " checks passed")
