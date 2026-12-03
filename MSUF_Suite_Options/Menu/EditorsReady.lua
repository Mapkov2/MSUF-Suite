local _, P = ...
setmetatable(P, { __index = function(t, key)
    if P.LoadEditors() then return rawget(t, key) end
end })
