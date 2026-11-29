-- An addon file's path by folder and name, as the addon's TOC lists it, for
-- tests that load files by name after the 2026-11-29 subfolder grouping
-- (MSUF_Suite_QualityOfLife/<Domain>/, MSUF_Suite_Options/Pages/<Feature>/):
--   dofile(root .. "/tools/tests/addon_file.lua")(root, "MSUF_Suite_Options/Pages", "Chat")
-- returns root .. "/MSUF_Suite_Options/Pages/Chat/Chat". A name keeps its
-- ".lua" when it has one; a name the TOC does not list stays in the folder.
return function(root, folder, name)
    local addon, dir = folder:match("^([^/]+)/?(.*)$")
    local base = name:gsub("%.lua$", "")
    local within = dir == "" and "" or dir .. "/"
    local handle = assert(io.open(root .. "/" .. addon .. "/" .. addon .. "_Mainline.toc", "rb"))
    local text = handle:read("*a"):gsub("\r", "")
    handle:close()
    for line in text:gmatch("[^\n]+") do
        local path = line:match("^%s*(.-)%s*$"):gsub("\\", "/")
        local rest = path:sub(1, #within) == within and path:sub(#within + 1)
        if rest and path:sub(1, 1) ~= "#" then
            local sub, file = rest:match("^(.-)([^/]+)%.lua$")
            if file == base and not sub:find("/.+/") then
                return root .. "/" .. folder .. "/" .. sub .. name
            end
        end
    end
    return root .. "/" .. folder .. "/" .. name
end
