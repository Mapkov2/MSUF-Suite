local _, P = ...
local M, Tr = P.M, P.Tr
-- Cold menu choices; runtime painters resolve selected media only on a style change.
function P.FontValues(selected, defaultLabel)
    -- The host draws a choice in its own face from fontKey/fontPath (its Menu2 Dropdowns).
    local values = { { value = "", text = Tr(defaultLabel or "MSUF global font (default)"),
        fontPath = P.Suite.GlobalFontPath() } }
    local seen = { [""] = true }
    local source = M.GlobalPage and M.GlobalPage.FontValues and M.GlobalPage.FontValues(false) or {}
    for _, entry in ipairs(source) do
        if entry.value ~= nil and not seen[entry.value] then
            values[#values + 1] = entry
            seen[entry.value] = true
        end
    end
    if type(selected) == "string" and selected ~= "" and not seen[selected] then
        -- Older profiles store keys and SharedMedia names. Select the corresponding
        -- entry without changing the saved key or offering the same face twice.
        local core = M.GlobalFontsParts and M.GlobalFontsParts.Core
        local path = core and core.MSUF_ResolveFontKeyPath and core.MSUF_ResolveFontKeyPath(selected)
        if path then
            for i = 2, #values do
                local entry = values[i]
                if entry.fontPath == path then
                    values[i] = { value = selected, text = entry.text, fontPath = path, fontKey = entry.fontKey }
                    return values
                end
            end
        end
        values[#values + 1] = { value = selected, fontPath = path,
            text = path and selected or Tr("Unavailable font: %s"):format(selected) }
    end
    return values
end

function P.TextureSelection(selected, label)
    if type(selected) == "string" and selected:find("Interface\\", 1, true) == 1 then
        return { value = selected, text = selected:match("[^\\]+$") or selected, translate = false,
            tooltip = selected, previewKind = "statusbar", texturePreview = selected }
    end
    return { value = selected, text = Tr("Unavailable texture: %s"):format(label or selected) }
end

function P.TextureValues(selected)
    local items = M.StatusBarTextureItems and M.StatusBarTextureItems(Tr("Module default")) or {}
    local values, seen = {}, {}
    if not (items[1] and items[1].value == "") then
        values[1] = { value = "", text = Tr("Module default"), texturePath = "texture" }
        seen[""] = true
    end
    for _, entry in ipairs(items) do
        if entry.value ~= nil and not seen[entry.value] then
            values[#values + 1] = entry
            seen[entry.value] = true
        end
    end
    if type(selected) == "string" and selected ~= "" and not seen[selected] then
        values[#values + 1] = P.TextureSelection(selected)
    end
    return values
end

-- MSUF's border styles; inherit: the label of "" for a setting that can follow another one.
local function BorderStyleValues(selected, inherit)
    local styles = P.Suite.HostBridge.BorderStyles()
    local values = { inherit and { value = "", text = Tr(inherit) } or nil }
    for _, item in ipairs(styles and styles.List() or { { value = "SOLID", text = Tr("Solid") } }) do values[#values + 1] = item end
    for _, item in ipairs(values) do
        if item.value == selected then return values end
    end
    values[#values + 1] = P.TextureSelection(selected)
    return values
end

local function BorderValues(selected)
    local values = { { value = "", text = Tr("Module default"), texturePath = "edge" } }
    local media = P.Suite.SharedMedia()
    local names = media and media:List("border") or {}
    local found = selected == ""
    for _, name in ipairs(names) do
        values[#values + 1] = { value = name, text = name }
        found = found or name == selected
    end
    if selected ~= "" and not found then
        values[#values + 1] = type(selected) == "string" and selected:find("Interface\\", 1, true) == 1
            and P.TextureSelection(selected) or { value = selected, text = selected }
    end
    return values
end

-- The list of a font, texture or border rule: fn(selected, rule.defaultLabel).
function P.MediaList(rule)
    if rule.font then return P.FontValues end
    if rule.border then return rule.border == "style" and BorderStyleValues or BorderValues end
    return P.TextureValues
end
