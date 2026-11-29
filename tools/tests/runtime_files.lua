-- The shared runtime (MSUF_Suite_Modules) and the HUD features
-- (MSUF_Suite_HUD, split off on 2026-11-29) load in that order. Tests that
-- load their files by name get each file's path here:
--   dofile(root .. "/tools/tests/runtime_files.lua")(root, "Objectives.lua")
-- The HUD's TOC decides which folder a name belongs to.
local hudFiles = {}
return function(root, name)
    if not hudFiles[root] then
        local set = {}
        local toc = assert(io.open(root .. "/MSUF_Suite_HUD/MSUF_Suite_HUD_Mainline.toc", "rb"))
        for line in toc:read("*a"):gsub("\r", ""):gmatch("[^\n]+") do
            local file = line:match("^%s*([%w_]+)%.lua%s*$")
            if file then set[file] = true end
        end
        toc:close()
        hudFiles[root] = set
    end
    local base = name:gsub("%.lua$", "")
    return root .. "/" .. (hudFiles[root][base] and "MSUF_Suite_HUD" or "MSUF_Suite_Modules") .. "/" .. name
end
