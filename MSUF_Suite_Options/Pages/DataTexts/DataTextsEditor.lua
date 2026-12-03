local _, P = ...
local ID = "dataTexts"
-- What stays of the old bar editor: the bar reset the Whole data bar part's
-- reset runs (the page itself is DataTextsShell.lua on the editor shell).
local Editor = {}
P.DataTextEditor = Editor

-- Resets the bar's settings to their defaults but keeps it shown or hidden:
-- Show bar is the bar's own switch, and its default is off for every bar
-- but the first.
function Editor.ResetBar(bar)
    local shown = "bar" .. bar .. "Enabled"
    return P.ResetRules(ID, P.Suite.DataTextBarControls(P.S.Config(ID), bar), function(key)
        return key ~= shown and key or nil
    end)
end
