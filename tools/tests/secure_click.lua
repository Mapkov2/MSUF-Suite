-- What a secure button reads for one click: SecureButton_GetModifiedAttribute in
-- Blizzard_FrameXML/SecureTemplates.lua, the same on Retail and WoW Forever. The held
-- modifier is the prefix and the mouse button the suffix; "*" stands for any of them and
-- the bare name for both. "type1" is therefore the left click with NO modifier only.
local SUFFIX = { LeftButton = "1", RightButton = "2", MiddleButton = "3" }
local Secure = { MODIFIERS = { "", "shift-", "ctrl-", "alt-", "alt-ctrl-shift-" } }

function Secure.Read(attributes, name, mouse, held)
    local prefix, suffix = held or "", SUFFIX[mouse or "LeftButton"]
    for _, key in ipairs({ prefix .. name .. suffix, "*" .. name .. suffix, prefix .. name .. "*", "*" .. name .. "*", name }) do
        if attributes[key] ~= nil then return attributes[key] end
    end
end

return Secure
