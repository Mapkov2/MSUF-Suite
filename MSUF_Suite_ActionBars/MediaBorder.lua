local _, P = ...
local NS, AB = P.NS, P.ActionBars
AB.ResolveMediaBorder = NS.ResolveActionBarMediaBorder

function AB.StyleMediaBorder(rec)
    local style = AB.style
    NS.PaintActionBarMediaBorder(rec, rec.button, not rec.masqued and style.mediaBorder,
        AB.M.config, style.br, style.bg, style.bb)
end
