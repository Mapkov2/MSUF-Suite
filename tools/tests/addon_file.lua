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
    local function Find(tocAddon, prefix)
        local file = root .. "/" .. tocAddon .. "/" .. tocAddon .. "_Mainline.toc"
        local handle = assert(io.open(file, "rb"))
        local text = handle:read("*a"):gsub("\r", "")
        handle:close()
        for line in text:gmatch("[^\n]+") do
            local path = line:match("^%s*(.-)%s*$"):gsub("\\", "/")
            local rest = path:sub(1, #prefix) == prefix and path:sub(#prefix + 1)
            if rest and path:sub(1, 1) ~= "#" then
                local sub, fileName = rest:match("^(.-)([^/]+)%.lua$")
                if fileName == base and not sub:find("/.+/") then return root .. "/" .. folder .. "/" .. sub .. name end
            end
        end
    end
    local path = Find(addon, within)
    -- Cold options content lives in its original folder and is loaded by the companion TOC.
    if not path and addon == "MSUF_Suite_Options" then path = Find("MSUF_Suite_EditorContent", "../" .. addon .. "/" .. within) end
    if path then return path end
    return root .. "/" .. folder .. "/" .. name
end
